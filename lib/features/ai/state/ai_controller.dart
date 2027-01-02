import 'package:flutter/foundation.dart';
import 'package:streak/app/app_lock.dart';
import 'package:streak/features/ai/data/ai_models.dart';
import 'package:streak/features/ai/services/ai_tools.dart';
import 'package:streak/features/ai/services/gemini_client.dart';
import 'package:streak/features/habits/state/habits_controller.dart';
import 'package:streak/features/journal/state/journal_controller.dart';
import 'package:streak/features/settings/state/settings_controller.dart';
import 'package:streak/features/todos/state/todos_controller.dart';
import 'package:uuid/uuid.dart';

class AiController extends ChangeNotifier {
  AiController({GeminiClient? client}) : _client = client ?? GeminiClient() {
    AppLockGate.locked.addListener(_onLockChanged);
  }

  final GeminiClient _client;
  final _uuid = const Uuid();
  final List<AiMessage> _messages = [];
  final List<Map<String, dynamic>> _apiHistory = [];
  bool _busy = false;
  bool _chatOpen = false;

  static const _maxToolRounds = 5;

  List<AiMessage> get messages => List.unmodifiable(_messages);
  bool get isBusy => _busy;
  bool get isChatOpen => _chatOpen;

  void setChatOpen(bool open) {
    if (_chatOpen == open) return;
    _chatOpen = open;
    notifyListeners();
  }

  void _onLockChanged() {
    if (AppLockGate.locked.value) clearChat();
  }

  /// Chat history is intentionally kept in memory only (never written to disk).
  void clearChat() {
    _messages.clear();
    _apiHistory.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    AppLockGate.locked.removeListener(_onLockChanged);
    super.dispose();
  }

  Future<void> send({
    required String prompt,
    required SettingsController settings,
    required HabitsController habits,
    required TodosController todos,
    required JournalController journal,
  }) async {
    final text = prompt.trim();
    if (text.isEmpty || _busy) return;

    _messages.add(
      AiMessage(
        id: _uuid.v4(),
        role: AiRole.user,
        text: text,
        timestamp: DateTime.now(),
      ),
    );
    _apiHistory.add({
      'role': 'user',
      'parts': [
        {'text': text},
      ],
    });
    _busy = true;
    notifyListeners();

    final actions = <AiActionResult>[];
    final pending = <AiPendingAction>[];
    final sources = <AiSource>[];
    final seenUrls = <String>{};

    final historyStart = _apiHistory.length - 1;
    try {
      final declarations = AiTools.declarations(
        allowJournal: settings.aiAllowJournal,
        allowHabits: settings.aiAllowHabits,
        allowActions: settings.aiAllowActions,
      );
      final systemInstruction = AiTools.buildSystemInstruction(
        allowJournal: settings.aiAllowJournal,
        allowHabits: settings.aiAllowHabits,
        allowWeb: settings.aiAllowWeb,
        allowActions: settings.aiAllowActions,
      );

      var finalReply = '';
      for (var round = 0; round < _maxToolRounds; round++) {
        final res = await _client.generate(
          apiKey: settings.aiApiKey,
          model: settings.aiModel,
          systemInstruction: systemInstruction,
          contents: _apiHistory,
          functionDeclarations: declarations,
          allowWebSearch: settings.aiAllowWeb,
        );

        for (final s in res.sources) {
          if (seenUrls.add(s.url)) sources.add(s);
        }

        if (res.rawParts.isNotEmpty) {
          _apiHistory.add({'role': 'model', 'parts': res.rawParts});
        }

        if (res.functionCalls.isEmpty) {
          finalReply = res.text;
          break;
        }

        final responseParts = <Map<String, dynamic>>[];
        for (final call in res.functionCalls) {
          final outcome = await AiTools.execute(
            name: call.name,
            args: call.args,
            allowJournal: settings.aiAllowJournal,
            allowHabits: settings.aiAllowHabits,
            allowActions: settings.aiAllowActions,
            habits: habits,
            todos: todos,
            journal: journal,
          );
          if (outcome.action != null) actions.add(outcome.action!);
          if (outcome.pending != null) pending.add(outcome.pending!);
          responseParts.add({
            'functionResponse': {
              'name': call.name,
              'response': outcome.response,
            },
          });
        }
        _apiHistory.add({'role': 'user', 'parts': responseParts});
        if (res.text.isNotEmpty) finalReply = res.text;
      }

      if (finalReply.isEmpty) {
        finalReply = pending.isNotEmpty
            ? 'Please confirm the action below.'
            : actions.isNotEmpty
                ? 'Done!'
                : 'I finished checking, let me know if you need anything else.';
      }

      _messages.add(
        AiMessage(
          id: _uuid.v4(),
          role: AiRole.assistant,
          text: finalReply,
          actions: actions,
          pendingActions: pending,
          sources: sources,
          timestamp: DateTime.now(),
        ),
      );
    } on GeminiException catch (e) {
      if (_apiHistory.length > historyStart) {
        _apiHistory.removeRange(historyStart, _apiHistory.length);
      }
      _messages.add(
        AiMessage(
          id: _uuid.v4(),
          role: AiRole.assistant,
          text: e.message,
          actions: actions,
          pendingActions: pending,
          isError: true,
          timestamp: DateTime.now(),
        ),
      );
    } catch (_) {
      if (_apiHistory.length > historyStart) {
        _apiHistory.removeRange(historyStart, _apiHistory.length);
      }
      _messages.add(
        AiMessage(
          id: _uuid.v4(),
          role: AiRole.assistant,
          text: 'Something went wrong talking to Gemini. Please try again.',
          actions: actions,
          pendingActions: pending,
          isError: true,
          timestamp: DateTime.now(),
        ),
      );
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> confirmPendingAction({
    required String messageId,
    required String actionId,
    required HabitsController habits,
    required TodosController todos,
    required JournalController journal,
  }) async {
    final msgIndex = _messages.indexWhere((m) => m.id == messageId);
    if (msgIndex < 0) return;
    final msg = _messages[msgIndex];
    final target = msg.pendingActions.where((p) => p.id == actionId).firstOrNull;
    if (target == null) return;

    final result = await AiTools.executeConfirmed(
      pending: target,
      habits: habits,
      todos: todos,
      journal: journal,
    );

    _messages[msgIndex] = msg.copyWith(
      pendingActions:
          msg.pendingActions.where((p) => p.id != actionId).toList(),
      actions: [...msg.actions, result],
    );
    notifyListeners();
  }

  void cancelPendingAction({
    required String messageId,
    required String actionId,
  }) {
    final msgIndex = _messages.indexWhere((m) => m.id == messageId);
    if (msgIndex < 0) return;
    final msg = _messages[msgIndex];
    final target = msg.pendingActions.where((p) => p.id == actionId).firstOrNull;
    if (target == null) return;

    _messages[msgIndex] = msg.copyWith(
      pendingActions:
          msg.pendingActions.where((p) => p.id != actionId).toList(),
      actions: [
        ...msg.actions,
        AiActionResult(
          toolName: target.toolName,
          summary: 'Cancelled',
          success: false,
        ),
      ],
    );
    notifyListeners();
  }
}
