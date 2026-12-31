import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:streak/app/home_shell.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/features/habits/widgets/habit_heatmap.dart';
import 'package:streak/features/journal/data/journal_entry.dart';
import 'package:streak/features/journal/pages/journal_page.dart';
import 'package:streak/features/journal/widgets/journal_widgets.dart';

import 'support/app_harness.dart';

Future<void> _seedJournal(
  WidgetTester tester,
  List<JournalEntry> entries,
) =>
    tester.runAsync(() async {
      for (final entry in entries) {
        await LocalStore.writeJournalEntry(entry);
      }
    });

void main() {
  useEmptyStore();

  testWidgets('creating a journal entry saves it and shows it in the list',
      (tester) async {
    await pumpScreen(tester, const JournalPage());

    expect(find.text('No entries yet'), findsOneWidget);

    await tester.tap(find.byTooltip('New entry'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Title (optional)'),
      'Sunny walk',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Write about your day...'),
      'Walked through the park and cleared my head.',
    );
    await tester.tap(find.text('Very good'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Save entry'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Save entry'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(find.text('Sunny walk'), findsOneWidget);
    expect(
      find.text('Walked through the park and cleared my head.'),
      findsOneWidget,
    );
    final saved = LocalStore.readJournalEntries();
    expect(saved, hasLength(1));
    expect(saved.single.title, 'Sunny walk');
    expect(saved.single.mood, 5);
  });

  testWidgets('filtering by mood shows only matching entries', (tester) async {
    final today = AppClock.today();
    await _seedJournal(tester, [
      JournalEntry(
        id: 'bad',
        date: today.dayKey,
        title: 'Tough morning',
        body: 'Overslept and rushed.',
        mood: 2,
        tags: const ['tired'],
        createdAt: today.add(const Duration(hours: 8)),
      ),
      JournalEntry(
        id: 'great',
        date: today.dayKey,
        title: 'Productive evening',
        body: 'Finished the project.',
        mood: 5,
        tags: const ['focused'],
        createdAt: today.add(const Duration(hours: 20)),
      ),
    ]);

    await pumpScreen(tester, const JournalPage());

    expect(find.text('Tough morning'), findsOneWidget);
    expect(find.text('Productive evening'), findsOneWidget);

    await tester.tap(find.text('Bad'));
    await tester.pumpAndSettle();

    expect(find.text('Tough morning'), findsOneWidget);
    expect(find.text('Productive evening'), findsNothing);

    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();

    expect(find.text('Tough morning'), findsOneWidget);
    expect(find.text('Productive evening'), findsOneWidget);
  });

  testWidgets('deleting an entry requires confirmation', (tester) async {
    final today = AppClock.today();
    await _seedJournal(tester, [
      JournalEntry(
        id: 'del',
        date: today.dayKey,
        title: 'Keep or delete',
        body: 'Testing confirmation.',
        mood: 3,
        createdAt: today,
      ),
    ]);

    await pumpScreen(tester, const JournalPage());

    await tester.tap(find.text('Keep or delete'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Delete entry?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(LocalStore.readJournalEntries(), hasLength(1));

    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(LocalStore.readJournalEntries(), isEmpty);
    expect(find.text('Keep or delete'), findsNothing);
  });

  testWidgets('HomeShell exposes Journal as its own tab when enabled',
      (tester) async {
    await seedHabits(tester, [testHabit(id: 'a', name: 'Read')]);
    await pumpScreen(tester, const HomeShell());

    await tester.tap(find.byIcon(LucideIcons.bookOpen));
    await tester.pumpAndSettle();
    expect(find.byType(JournalPage), findsOneWidget);
  });

  testWidgets('habit calendar mood dot is off by default', (tester) async {
    final today = AppClock.today();
    final habit = testHabit(id: 'a', name: 'Read', done: [today]);
    await _seedJournal(tester, [
      JournalEntry(
        id: 'm1',
        date: today.dayKey,
        title: 'Great',
        body: 'Good day',
        mood: 5,
        createdAt: today,
      ),
    ]);

    await pumpScreen(
      tester,
      Scaffold(body: HabitHeatmap(habit: habit, mode: HeatmapMode.week)),
    );
    expect(find.byType(JournalMoodDot), findsNothing);
  });

  testWidgets('habit calendar mood dot renders when enabled', (tester) async {
    final today = AppClock.today();
    final habit = testHabit(id: 'a', name: 'Read', done: [today]);
    await _seedJournal(tester, [
      JournalEntry(
        id: 'm1',
        date: today.dayKey,
        title: 'Great',
        body: 'Good day',
        mood: 5,
        createdAt: today,
      ),
    ]);

    await pumpScreen(
      tester,
      Scaffold(body: HabitHeatmap(habit: habit, mode: HeatmapMode.week)),
      settings: {'journalMoodDots': true},
    );
    expect(find.byType(JournalMoodDot), findsOneWidget);
  });
}
