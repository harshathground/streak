import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/routing/app_navigator.dart';
import 'package:streak/core/utils/responsive.dart';
import 'package:streak/features/ai/data/ai_models.dart';
import 'package:streak/features/ai/state/ai_controller.dart';
import 'package:streak/features/habits/state/habits_controller.dart';
import 'package:streak/features/journal/state/journal_controller.dart';
import 'package:streak/features/settings/pages/ai_settings_page.dart';
import 'package:streak/features/settings/state/settings_controller.dart';
import 'package:streak/features/todos/state/todos_controller.dart';
import 'package:url_launcher/url_launcher.dart';

Future<void> showAiChatSheet(BuildContext context) async {
  final navContext = Navigator.maybeOf(context) != null
      ? context
      : AppNavigator.key.currentState?.overlay?.context;
  if (navContext == null) return;
  final ai = navContext.read<AiController>();
  ai.setChatOpen(true);
  try {
    await showModalBottomSheet<void>(
      context: navContext,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: BoxConstraints(
        maxWidth: phoneWidth,
        maxHeight: MediaQuery.sizeOf(navContext).height * 0.88,
      ),
      builder: (_) => const _AiChatSheet(),
    );
  } finally {
    ai.setChatOpen(false);
  }
}

class _AiChatSheet extends StatefulWidget {
  const _AiChatSheet();

  @override
  State<_AiChatSheet> createState() => _AiChatSheetState();
}

class _AiChatSheetState extends State<_AiChatSheet> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _input.text).trim();
    if (text.isEmpty) return;
    if (preset == null) _input.clear();
    final ai = context.read<AiController>();
    final settings = context.read<SettingsController>();
    final habits = context.read<HabitsController>();
    final todos = context.read<TodosController>();
    final journal = context.read<JournalController>();
    _scrollToBottom();
    await ai.send(
      prompt: text,
      settings: settings,
      habits: habits,
      todos: todos,
      journal: journal,
    );
    _scrollToBottom();
  }

  @override
  Widget build(BuildContext context) {
    final ai = context.watch<AiController>();
    final settings = context.watch<SettingsController>();
    final scheme = context.colors;
    final muted = context.tokens.muted;
    final hasKey = settings.aiApiKey.trim().isNotEmpty;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 8, 8),
              child: Row(
                children: [
                  Icon(LucideIcons.sparkles, size: 20, color: scheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.l10n.ai_assistant,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  if (ai.messages.isNotEmpty)
                    IconButton(
                      tooltip: context.l10n.ai_clear_chat,
                      icon: Icon(LucideIcons.trash2, size: 19, color: muted),
                      onPressed: ai.clearChat,
                    ),
                  IconButton(
                    tooltip: context.l10n.settings,
                    icon: Icon(LucideIcons.settings, size: 20, color: muted),
                    onPressed: () {
                      Navigator.of(context).pop();
                      AppNavigator.push(const AiSettingsPage());
                    },
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _StatusPill(
                      icon: LucideIcons.bookOpen,
                      label: context.l10n.journal,
                      on: settings.aiAllowJournal,
                    ),
                    const SizedBox(width: 6),
                    _StatusPill(
                      icon: LucideIcons.flame,
                      label: context.l10n.stats,
                      on: settings.aiAllowHabits,
                    ),
                    const SizedBox(width: 6),
                    _StatusPill(
                      icon: LucideIcons.globe,
                      label: context.l10n.ai_web_short,
                      on: settings.aiAllowWeb,
                    ),
                    const SizedBox(width: 6),
                    _StatusPill(
                      icon: LucideIcons.wandSparkles,
                      label: context.l10n.ai_actions_short,
                      on: settings.aiAllowActions,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Divider(height: 1, color: scheme.outlineVariant.withValues(alpha: 0.35)),
            Expanded(
              child: !hasKey
                  ? _SetupCard(
                      onOpenSettings: () {
                        Navigator.of(context).pop();
                        AppNavigator.push(const AiSettingsPage());
                      },
                    )
                  : ai.messages.isEmpty
                      ? _EmptySuggestions(onPick: _send)
                      : ListView.builder(
                          controller: _scroll,
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                          itemCount: ai.messages.length + (ai.isBusy ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (index == ai.messages.length) {
                              return const _TypingBubble();
                            }
                            final msg = ai.messages[index];
                            return _MessageTile(
                              message: msg,
                              onConfirm: (actionId) => ai.confirmPendingAction(
                                messageId: msg.id,
                                actionId: actionId,
                                habits: context.read<HabitsController>(),
                                todos: context.read<TodosController>(),
                                journal: context.read<JournalController>(),
                              ),
                              onCancel: (actionId) => ai.cancelPendingAction(
                                messageId: msg.id,
                                actionId: actionId,
                              ),
                            );
                          },
                        ),
            ),
            if (hasKey)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        minLines: 1,
                        maxLines: 4,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        style: TextStyle(fontSize: 15, color: scheme.onSurface),
                        decoration: InputDecoration(
                          hintText: context.l10n.ai_input_hint,
                          hintStyle: TextStyle(color: muted, fontSize: 15),
                          filled: true,
                          fillColor: scheme.surfaceContainerHighest,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 48,
                      height: 48,
                      child: IconButton.filled(
                        tooltip: context.l10n.ai_send,
                        onPressed: ai.isBusy ? null : () => _send(),
                        icon: const Icon(LucideIcons.arrowUp, size: 20),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.icon,
    required this.label,
    required this.on,
  });

  final IconData icon;
  final String label;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final tint = on ? scheme.primary : context.tokens.muted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: on
            ? scheme.primary.withValues(alpha: 0.14)
            : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: tint),
          const SizedBox(width: 5),
          Text(
            '$label: ${on ? context.l10n.on : context.l10n.off}',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: tint,
            ),
          ),
        ],
      ),
    );
  }
}

class _SetupCard extends StatelessWidget {
  const _SetupCard({required this.onOpenSettings});

  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final muted = context.tokens.muted;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(LucideIcons.sparkles, size: 30, color: scheme.primary),
          ),
          const SizedBox(height: 16),
          Text(
            context.l10n.ai_setup_title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            context.l10n.ai_setup_body,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, height: 1.45, color: muted),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: onOpenSettings,
            icon: const Icon(LucideIcons.keyRound, size: 18),
            label: Text(context.l10n.ai_open_settings),
          ),
        ],
      ),
    );
  }
}

class _EmptySuggestions extends StatelessWidget {
  const _EmptySuggestions({required this.onPick});

  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final suggestions = [
      context.l10n.ai_prompt_journal,
      context.l10n.ai_prompt_streak,
      context.l10n.ai_prompt_todo,
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.l10n.ai_empty_title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: context.colors.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            context.l10n.ai_empty_sub,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.5, color: context.tokens.muted),
          ),
          const SizedBox(height: 18),
          for (final s in suggestions)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OutlinedButton(
                onPressed: () => onPick(s),
                style: OutlinedButton.styleFrom(
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                ),
                child: Text(s),
              ),
            ),
        ],
      ),
    );
  }
}

class _MessageTile extends StatelessWidget {
  const _MessageTile({
    required this.message,
    required this.onConfirm,
    required this.onCancel,
  });

  final AiMessage message;
  final ValueChanged<String> onConfirm;
  final ValueChanged<String> onCancel;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final isUser = message.role == AiRole.user;
    final bubbleColor = isUser
        ? scheme.primary
        : message.isError
            ? context.tokens.danger.withValues(alpha: 0.14)
            : scheme.surfaceContainerHighest;
    final textColor = isUser
        ? scheme.onPrimary
        : message.isError
            ? context.tokens.danger
            : scheme.onSurface;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment:
            isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * 0.82,
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: bubbleColor,
                borderRadius: BorderRadius.circular(18),
              ),
              child: SelectableText(
                message.text,
                style: TextStyle(fontSize: 14.5, height: 1.4, color: textColor),
              ),
            ),
          ),
          if (message.actions.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final action in message.actions)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: (action.success
                              ? context.tokens.success
                              : context.tokens.muted)
                          .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          action.success
                              ? LucideIcons.circleCheck
                              : LucideIcons.info,
                          size: 13,
                          color: action.success
                              ? context.tokens.success
                              : context.tokens.muted,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          action.summary,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: action.success
                                ? context.tokens.success
                                : context.tokens.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
          for (final pending in message.pendingActions) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: scheme.surfaceContainer,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: context.tokens.danger.withValues(alpha: 0.4),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    pending.title,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    pending.detail,
                    style: TextStyle(fontSize: 13.5, color: context.tokens.muted),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => onCancel(pending.id),
                        child: Text(context.l10n.cancel),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () => onConfirm(pending.id),
                        style: FilledButton.styleFrom(
                          backgroundColor: context.tokens.danger,
                          foregroundColor: Colors.white,
                        ),
                        child: Text(context.l10n.ai_confirm),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          if (message.sources.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final source in message.sources)
                  ActionChip(
                    avatar: const Icon(LucideIcons.externalLink, size: 13),
                    label: Text(
                      source.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onPressed: () {
                      final uri = Uri.tryParse(source.url);
                      if (uri != null) {
                        launchUrl(uri, mode: LaunchMode.externalApplication);
                      }
                    },
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _TypingBubble extends StatelessWidget {
  const _TypingBubble();

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: context.colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: context.colors.primary,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                context.l10n.ai_thinking,
                style: TextStyle(fontSize: 13.5, color: context.tokens.muted),
              ),
            ],
          ),
        ),
      );
}
