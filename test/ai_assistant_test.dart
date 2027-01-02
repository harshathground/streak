import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/app_lock.dart';
import 'package:streak/app/theme/app_theme.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/routing/app_navigator.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:streak/features/ai/services/ai_tools.dart';
import 'package:streak/features/ai/services/gemini_client.dart';
import 'package:streak/features/ai/state/ai_controller.dart';
import 'package:streak/features/ai/widgets/ai_bubble.dart';
import 'package:streak/features/habits/state/habits_controller.dart';
import 'package:streak/features/journal/state/journal_controller.dart';
import 'package:streak/features/settings/state/settings_controller.dart';
import 'package:streak/features/todos/state/todos_controller.dart';
import 'package:streak/services/backup_archive.dart';

import 'support/app_harness.dart';

void main() {
  useEmptyStore();

  test('aiApiKey is never included in backupSettingKeys', () {
    expect(backupSettingKeys.contains('aiApiKey'), isFalse);
  });

  test('AI privacy toggles default to OFF', () {
    final settings = SettingsController();
    expect(settings.aiAllowJournal, isFalse);
    expect(settings.aiAllowHabits, isFalse);
    expect(settings.aiAllowWeb, isFalse);
  });

  test('GeminiClient parses text, function calls, and web grounding sources',
      () async {
    late Uri capturedUri;
    late Map<String, String> capturedHeaders;
    late Map<String, dynamic> capturedBody;

    final client = GeminiClient(
      post: (uri, headers, body) async {
        capturedUri = uri;
        capturedHeaders = headers;
        capturedBody = Map<String, dynamic>.from(jsonDecode(body) as Map);
        return (
          statusCode: 200,
          body: jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': 'Sure, saving your reflection.'},
                    {
                      'functionCall': {
                        'name': 'create_journal_entry',
                        'args': {'title': 'Good day', 'body': 'Went well', 'mood': 4},
                      },
                    },
                  ],
                },
                'groundingMetadata': {
                  'groundingChunks': [
                    {
                      'web': {
                        'uri': 'https://example.com/habits',
                        'title': 'Habit Guide',
                      },
                    },
                  ],
                },
              },
            ],
          }),
        );
      },
    );

    final res = await client.generate(
      apiKey: 'secret-test-key',
      model: GeminiClient.defaultModel,
      systemInstruction: 'sys',
      contents: [
        {
          'role': 'user',
          'parts': [
            {'text': 'hi'},
          ],
        },
      ],
      allowWebSearch: true,
    );

    expect(capturedUri.path, contains('gemini-helium:generateContent'));
    expect(capturedUri.toString(), isNot(contains('secret-test-key')));
    expect(capturedHeaders['x-goog-api-key'], 'secret-test-key');
    expect(capturedBody.containsKey('generationConfig'), isFalse);
    expect(res.text, 'Sure, saving your reflection.');
    expect(res.functionCalls, hasLength(1));
    expect(res.functionCalls.single.name, 'create_journal_entry');
    expect(res.sources.single.title, 'Habit Guide');
  });

  test('deprecated Gemini 2.x model IDs automatically migrate to active models',
      () async {
    expect(GeminiClient.normalizeModel('gemini-2.5-flash'), 'gemini-3.5-flash-lite');
    expect(GeminiClient.normalizeModel('models/gemini-2.5-pro'), 'gemini-helium');
    expect(GeminiClient.normalizeModel('gemini-2.0-flash'), 'gemini-3.5-flash-lite');
    expect(GeminiClient.normalizeModel('gemini-helium'), 'gemini-helium');
    expect(GeminiClient.normalizeModel('gemini-4-hydrogen'), 'gemini-4-hydrogen');
    expect(GeminiClient.normalizeModel('bad model/id'), GeminiClient.defaultModel);

    await LocalStore.writeSetting('aiModel', 'gemini-2.5-flash');
    final settings = SettingsController();
    expect(settings.aiModel, 'gemini-3.5-flash-lite');
  });

  test('AiTools refuses journal and habit reads when privacy toggles are OFF',
      () async {
    final habits = HabitsController();
    final todos = TodosController();
    final journal = JournalController();

    final jOut = await AiTools.execute(
      name: 'get_journal_entries',
      args: const {},
      allowJournal: false,
      allowHabits: false,
      allowActions: true,
      habits: habits,
      todos: todos,
      journal: journal,
    );
    expect(jOut.response['error'], isNotNull);

    final hOut = await AiTools.execute(
      name: 'get_habits_and_stats',
      args: const {},
      allowJournal: false,
      allowHabits: false,
      allowActions: true,
      habits: habits,
      todos: todos,
      journal: journal,
    );
    expect(hOut.response['error'], isNotNull);
  });

  test('safe actions run automatically and destructive actions require confirmation',
      () async {
    final settings = SettingsController();
    await settings.setAiApiKey('fake-key');
    await settings.setAiAllowJournal(true);
    await settings.setAiAllowActions(true);

    final habits = HabitsController();
    final todos = TodosController();
    final journal = JournalController();

    var step = 0;
    final ai = AiController(
      client: GeminiClient(
        post: (_, __, ___) async {
          step++;
          if (step == 1) {
            return (
              statusCode: 200,
              body: jsonEncode({
                'candidates': [
                  {
                    'content': {
                      'parts': [
                        {
                          'functionCall': {
                            'name': 'create_journal_entry',
                            'args': {
                              'title': 'Refined day',
                              'body': 'Had a calm productive day.',
                              'mood': 4,
                              'tags': ['calm'],
                            },
                          },
                        },
                      ],
                    },
                  },
                ],
              }),
            );
          }
          if (step == 2) {
            return (
              statusCode: 200,
              body: jsonEncode({
                'candidates': [
                  {
                    'content': {
                      'parts': [
                        {'text': 'Saved your refined journal entry!'},
                      ],
                    },
                  },
                ],
              }),
            );
          }
          if (step == 3) {
            return (
              statusCode: 200,
              body: jsonEncode({
                'candidates': [
                  {
                    'content': {
                      'parts': [
                        {
                          'functionCall': {
                            'name': 'delete_journal_entry',
                            'args': {'id': journal.all.single.id},
                          },
                        },
                      ],
                    },
                  },
                ],
              }),
            );
          }
          return (
            statusCode: 200,
            body: jsonEncode({
              'candidates': [
                {
                  'content': {
                    'parts': [
                      {'text': 'Please confirm deletion.'},
                    ],
                  },
                },
              ],
            }),
          );
        },
      ),
    );

    await ai.send(
      prompt: 'Today was calm and productive, save it',
      settings: settings,
      habits: habits,
      todos: todos,
      journal: journal,
    );
    expect(journal.all, hasLength(1));
    expect(journal.all.single.title, 'Refined day');

    await ai.send(
      prompt: 'Actually delete that entry',
      settings: settings,
      habits: habits,
      todos: todos,
      journal: journal,
    );
    // Must still exist until confirmed!
    expect(journal.all, hasLength(1));
    final assistantMsg = ai.messages.last;
    expect(assistantMsg.pendingActions, hasLength(1));

    await ai.confirmPendingAction(
      messageId: assistantMsg.id,
      actionId: assistantMsg.pendingActions.single.id,
      habits: habits,
      todos: todos,
      journal: journal,
    );
    expect(journal.all, isEmpty);

    // Locking the app wipes in-memory chat history.
    AppLockGate.locked.value = true;
    expect(ai.messages, isEmpty);
    AppLockGate.locked.value = false;
  });

  test('AiTools creates and toggles a habit and respects date keys', () async {
    final habits = HabitsController();
    final todos = TodosController();
    final journal = JournalController();

    final created = await AiTools.execute(
      name: 'create_habit',
      args: const {'name': 'Stretch', 'interval': 'daily'},
      allowJournal: false,
      allowHabits: true,
      allowActions: true,
      habits: habits,
      todos: todos,
      journal: journal,
    );
    expect(created.action?.success, isTrue);
    expect(habits.habits.single.name, 'Stretch');

    final toggled = await AiTools.execute(
      name: 'toggle_habit_done',
      args: const {'matchName': 'stretch'},
      allowJournal: false,
      allowHabits: true,
      allowActions: true,
      habits: habits,
      todos: todos,
      journal: journal,
    );
    expect(toggled.response['done'], isTrue);
    expect(habits.habits.single.isCompletedOn(AppClock.today()), isTrue);
  });

  testWidgets(
      'AiBubbleHost renders above Navigator without error, passes taps through, and opens chat sheet',
      (tester) async {
    AppLockGate.locked.value = false;
    AiBubbleSuppressor.count.value = 0;
    await tester.runAsync(() async {
      await LocalStore.writeSetting('onboardingDone', true);
      await LocalStore.writeSetting('aiEnabled', true);
    });

    var tappedBehind = false;
    final settings = SettingsController();
    final ai = AiController();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: ai),
          ChangeNotifierProvider(create: (_) => HabitsController()),
          ChangeNotifierProvider(create: (_) => TodosController()),
          ChangeNotifierProvider(create: (_) => JournalController()),
        ],
        child: MaterialApp(
          navigatorKey: AppNavigator.key,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: ThemeMode.dark,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => AiBubbleHost(
            child: child ?? const SizedBox.shrink(),
          ),
          home: Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => tappedBehind = true,
                child: const Text('Add habit'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.bySemanticsLabel('AI Assistant'), findsOneWidget);

    await tester.tap(find.text('Add habit'));
    await tester.pump();
    expect(tappedBehind, isTrue);

    final dotIcon = find.byIcon(LucideIcons.bot);
    expect(dotIcon, findsOneWidget);
    await tester.tap(dotIcon);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(ai.isChatOpen, isTrue);
    expect(find.byType(BottomSheet), findsOneWidget);
  });
}
