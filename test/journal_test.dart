import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/features/journal/data/journal_entry.dart';
import 'package:streak/services/backup_service.dart';
import 'package:streak/services/image_cleanup_service.dart';
import 'package:streak/services/vault_writer.dart';

import 'support/app_harness.dart';

JournalEntry _entry({
  required String id,
  required DateTime day,
  String title = '',
  String body = 'Felt good today.',
  int mood = 4,
  List<String> tags = const ['focused'],
  List<String> photos = const [],
}) =>
    JournalEntry(
      id: id,
      date: day.dayKey,
      title: title,
      body: body,
      mood: mood,
      tags: tags,
      photos: photos,
      createdAt: day,
      updatedAt: day,
    );

void main() {
  useEmptyStore();

  group('JournalEntry model', () {
    test('serializes and restores with versioned schema', () {
      final now = DateTime(2026, 12, 31, 9, 30);
      final original = JournalEntry(
        id: 'j1',
        date: '2026-12-31',
        title: 'Morning check-in',
        body: 'Ready for a calm day.',
        mood: 5,
        tags: const ['calm', 'Calm', '  grateful  ', ''],
        photos: const ['/tmp/journal/1.jpg'],
        audioPaths: const ['/tmp/journal_audio/note.m4a'],
        createdAt: now,
        updatedAt: now.add(const Duration(minutes: 5)),
      );

      final map = original.toMap();
      expect(map['schemaVersion'], JournalEntry.currentSchemaVersion);
      expect(map['tags'], ['calm', 'grateful']);
      expect(map['audioPaths'], ['/tmp/journal_audio/note.m4a']);

      final restored = JournalEntry.fromMap(map);
      expect(restored.id, original.id);
      expect(restored.schemaVersion, 2);
      expect(restored.date, '2026-12-31');
      expect(restored.title, 'Morning check-in');
      expect(restored.body, 'Ready for a calm day.');
      expect(restored.mood, 5);
      expect(restored.tags, ['calm', 'grateful']);
      expect(restored.photos, ['/tmp/journal/1.jpg']);
      expect(restored.audioPaths, ['/tmp/journal_audio/note.m4a']);
      expect(restored.updatedAt, now.add(const Duration(minutes: 5)));
    });

    test('clamps mood and handles legacy map missing schemaVersion', () {
      final low = JournalEntry.fromMap({
        'id': 'low',
        'date': '2026-12-01',
        'body': 'Rough',
        'mood': -2,
        'createdAt': '2026-12-01T08:00:00.000',
      });
      final high = JournalEntry.fromMap({
        'id': 'high',
        'date': '2026-12-02',
        'body': 'Amazing',
        'mood': 99,
        'createdAt': '2026-12-02T08:00:00.000',
      });

      expect(low.schemaVersion, 1);
      expect(low.audioPaths, isEmpty);
      expect(low.mood, 1);
      expect(high.mood, 5);
    });
  });

  group('LocalStore journal persistence', () {
    test('reads, writes, updates, and deletes journal entries', () async {
      final day = DateTime(2026, 12, 30, 12);
      final entry = _entry(id: 'j1', day: day, title: 'Day 1', mood: 3);

      await LocalStore.writeJournalEntry(entry);
      expect(LocalStore.readJournalEntries(), hasLength(1));
      expect(LocalStore.journalEntry('j1')?.title, 'Day 1');

      await LocalStore.writeJournalEntry(entry.copyWith(title: 'Updated', mood: 5));
      expect(LocalStore.journalEntry('j1')?.title, 'Updated');
      expect(LocalStore.journalEntry('j1')?.mood, 5);

      await LocalStore.removeJournalEntry('j1');
      expect(LocalStore.readJournalEntries(), isEmpty);
      expect(LocalStore.journalEntry('j1'), isNull);
    });

    test('clearProgress keeps journal entries while wipeContent clears them',
        () async {
      final day = AppClock.today();
      await LocalStore.writeJournalEntry(
        _entry(id: 'keep', day: day, body: 'Private thought'),
      );

      await LocalStore.clearProgress();
      expect(LocalStore.readJournalEntries(), hasLength(1));

      await LocalStore.wipeContent();
      expect(LocalStore.readJournalEntries(), isEmpty);
    });

    test('ImageCleanupService protects journal photos and audio', () async {
      await LocalStore.writeJournalEntry(
        _entry(
          id: 'p1',
          day: AppClock.today(),
          photos: const ['/data/journal/photo1.jpg'],
        ).copyWith(audioPaths: const ['/data/journal_audio/clip.m4a']),
      );
      final used = ImageCleanupService.inUse();
      expect(used, contains('/data/journal/photo1.jpg'));
      expect(used, contains('/data/journal_audio/clip.m4a'));
    });
  });

  group('JournalStats', () {
    test('computes 30-day rounded averages and exact entry counts by mood', () {
      final today = DateTime(2026, 12, 31);
      final stats = JournalStats.compute(
        [
          _entry(id: '1', day: today, mood: 2),
          _entry(id: '2', day: today, mood: 4), // avg = 3
          _entry(id: '3', day: today.subtract(const Duration(days: 5)), mood: 5),
          _entry(id: '4', day: today.subtract(const Duration(days: 29)), mood: 1),
          _entry(id: '5', day: today.subtract(const Duration(days: 40)), mood: 5),
        ],
        today: today,
        days: 30,
      );

      expect(stats.dailyMoods, hasLength(30));
      expect(stats.dailyMoods.last, 3); // today avg of 2 and 4
      expect(stats.dailyMoods[24], 5); // 5 days ago
      expect(stats.dailyMoods.first, 1); // 29 days ago
      expect(stats.totalEntries, 5);
      expect(stats.countForMood(1), 1);
      expect(stats.countForMood(2), 1);
      expect(stats.countForMood(3), 0);
      expect(stats.countForMood(4), 1);
      expect(stats.countForMood(5), 2);
    });
  });

  group('Backup & Markdown vault', () {
    test('backup JSON round-trip preserves journal entries', () {
      final now = DateTime(2026, 12, 31, 10, 0);
      final entry = _entry(
        id: 'jb1',
        day: now,
        title: 'Year end',
        body: 'Reflected on the year.',
        mood: 5,
        tags: const ['grateful', 'calm'],
        photos: const ['/app/journal/pic.jpg'],
      );
      final raw = jsonEncode({
        'app': 'streak',
        'version': 3,
        'exportedAt': now.toUtc().toIso8601String(),
        'habits': const [],
        'journal': [entry.toMap()],
      });

      final parsed = BackupService.parse(raw);
      expect(parsed.isEmpty, isFalse);
      expect(parsed.skipped, 0);
      expect(parsed.journal, hasLength(1));
      final restored = parsed.journal.single;
      expect(restored.id, 'jb1');
      expect(restored.title, 'Year end');
      expect(restored.body, 'Reflected on the year.');
      expect(restored.mood, 5);
      expect(restored.tags, ['grateful', 'calm']);
      expect(restored.photos, ['/app/journal/pic.jpg']);
    });

    test('older backups without journal key parse cleanly', () {
      final raw = jsonEncode({
        'app': 'streak',
        'version': 2,
        'habits': [testHabit(id: 'h1', name: 'Read').toMap()],
      });

      final parsed = BackupService.parse(raw);
      expect(parsed.journal, isEmpty);
      expect(parsed.habits, hasLength(1));
    });

    test('VaultWriter writes journal entries under journal/ separate from notes.md',
        () async {
      final dir = await Directory.systemTemp.createTemp('streak_journal_vault');
      addTearDown(() => dir.deleteSync(recursive: true));

      final day = DateTime(2026, 12, 31, 8, 0);
      await VaultWriter.write(
        dir,
        habits: const [],
        categories: const [],
        notes: const [],
        todos: const [],
        focus: const [],
        journal: [
          _entry(
            id: 'j1',
            day: day,
            title: 'Quiet Morning',
            body: 'Drank coffee and read.',
            mood: 4,
            tags: const ['calm', 'grateful'],
            photos: const ['/tmp/journal/coffee.jpg'],
          ).copyWith(audioPaths: const ['/tmp/journal_audio/voice.m4a']),
          _entry(
            id: 'j2',
            day: day,
            title: 'Quiet Morning',
            body: 'Second reflection.',
            mood: 5,
            tags: const ['energized'],
          ),
        ],
      );

      final journalDir = Directory('${dir.path}/journal');
      expect(journalDir.existsSync(), isTrue);
      final files = journalDir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.md'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
      expect(files, hasLength(2));

      final contents = [for (final f in files) f.readAsStringSync()];
      final content = contents.firstWhere((c) => c.contains('id: "j1"'));
      expect(content, contains(VaultWriter.marker));
      expect(content, contains('schemaVersion: 2'));
      expect(content, contains('date: 2026-12-31'));
      expect(content, contains('mood: 4'));
      expect(content, contains('# Quiet Morning'));
      expect(content, contains('coffee.jpg'));
      expect(content, contains('## Audio'));
      expect(content, contains('voice.m4a'));

      final readme = File('${dir.path}/README.md').readAsStringSync();
      expect(readme, contains('| Journal entries | 2 |'));
      expect(readme, contains('`journal/`'));
    });
  });
}
