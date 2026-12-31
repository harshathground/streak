import 'package:streak/core/extensions/date_extensions.dart';

class JournalEntry {
  const JournalEntry({
    required this.id,
    this.schemaVersion = currentSchemaVersion,
    required this.date,
    this.title = '',
    this.body = '',
    required this.mood,
    this.tags = const [],
    this.photos = const [],
    required this.createdAt,
    DateTime? updatedAt,
  }) : _updatedAt = updatedAt;

  static const int currentSchemaVersion = 1;
  static const int minMood = 1;
  static const int maxMood = 5;

  static const List<String> presetTags = [
    'tired',
    'focused',
    'anxious',
    'grateful',
    'calm',
    'energized',
  ];

  final String id;
  final int schemaVersion;
  final String date;
  final String title;
  final String body;
  final int mood;
  final List<String> tags;
  final List<String> photos;
  final DateTime createdAt;
  final DateTime? _updatedAt;

  DateTime get updatedAt => _updatedAt ?? createdAt;

  String get preview {
    final trimmedBody = body.trim();
    if (trimmedBody.isNotEmpty) return trimmedBody;
    return title.trim();
  }

  static int clampMood(int value) => value.clamp(minMood, maxMood);

  static List<String> normalizeTags(Iterable<String> raw) {
    final seen = <String>{};
    final out = <String>[];
    for (final tag in raw) {
      final clean = tag.trim();
      if (clean.isEmpty) continue;
      final key = clean.toLowerCase();
      if (seen.add(key)) out.add(clean);
    }
    return out;
  }

  JournalEntry copyWith({
    int? schemaVersion,
    String? date,
    String? title,
    String? body,
    int? mood,
    List<String>? tags,
    List<String>? photos,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) =>
      JournalEntry(
        id: id,
        schemaVersion: schemaVersion ?? this.schemaVersion,
        date: date ?? this.date,
        title: title ?? this.title,
        body: body ?? this.body,
        mood: mood == null ? this.mood : clampMood(mood),
        tags: tags == null ? this.tags : normalizeTags(tags),
        photos: photos ?? this.photos,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? _updatedAt,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'schemaVersion': schemaVersion,
        'date': date,
        'title': title,
        'body': body,
        'mood': clampMood(mood),
        'tags': normalizeTags(tags),
        'photos': photos,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory JournalEntry.fromMap(Map<String, dynamic> map) {
    final rawVersion = (map['schemaVersion'] as num?)?.toInt() ?? 1;
    final version = rawVersion < 1 ? 1 : rawVersion;

    // Future schema migrations can branch on `version` here.
    final createdAt =
        DateTime.tryParse((map['createdAt'] ?? '') as String) ?? DateTime.now();
    final updatedAt =
        DateTime.tryParse((map['updatedAt'] ?? '') as String) ?? createdAt;
    final rawDate = (map['date'] ?? '') as String;
    final date = rawDate.trim().isEmpty ? createdAt.dayKey : rawDate.trim();
    final rawMood = (map['mood'] as num?)?.round() ?? 3;
    final rawTags = (map['tags'] as List?)
            ?.whereType<String>()
            .toList() ??
        const <String>[];
    final rawPhotos = (map['photos'] as List?)
            ?.whereType<String>()
            .where((p) => p.isNotEmpty)
            .toList() ??
        const <String>[];

    return JournalEntry(
      id: map['id'] as String,
      schemaVersion: version,
      date: date,
      title: ((map['title'] ?? '') as String).trim(),
      body: ((map['body'] ?? '') as String).trim(),
      mood: clampMood(rawMood),
      tags: normalizeTags(rawTags),
      photos: rawPhotos,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }
}

class JournalStats {
  const JournalStats({
    required this.start,
    required this.days,
    required this.dailyMoods,
    required this.countsByMood,
    required this.totalEntries,
  });

  final DateTime start;
  final int days;

  /// Rounded average mood (1..5) for each day in `[start .. start + days - 1]`,
  /// or `0` when no entry was recorded on that day.
  final List<int> dailyMoods;

  /// Exact count of entries per mood level (`1..5`). Index `0` is mood 1.
  final List<int> countsByMood;

  final int totalEntries;

  int countForMood(int level) {
    if (level < JournalEntry.minMood || level > JournalEntry.maxMood) return 0;
    return countsByMood[level - 1];
  }

  static int? roundedAverageMood(Iterable<JournalEntry> entries) {
    var sum = 0;
    var count = 0;
    for (final entry in entries) {
      sum += JournalEntry.clampMood(entry.mood);
      count++;
    }
    if (count == 0) return null;
    return JournalEntry.clampMood((sum / count).round());
  }

  factory JournalStats.compute(
    Iterable<JournalEntry> entries, {
    DateTime? today,
    int days = 30,
  }) {
    final anchor = (today ?? AppClock.today()).atMidnight;
    final safeDays = days < 1 ? 1 : days;
    final start = anchor.addDays(-(safeDays - 1));
    final byDay = <String, List<JournalEntry>>{};
    final counts = List<int>.filled(JournalEntry.maxMood, 0);
    var total = 0;

    for (final entry in entries) {
      final level = JournalEntry.clampMood(entry.mood);
      counts[level - 1]++;
      total++;
      byDay.putIfAbsent(entry.date, () => []).add(entry);
    }

    final series = <int>[
      for (var i = 0; i < safeDays; i++)
        roundedAverageMood(byDay[start.addDays(i).dayKey] ?? const []) ?? 0,
    ];

    return JournalStats(
      start: start,
      days: safeDays,
      dailyMoods: series,
      countsByMood: counts,
      totalEntries: total,
    );
  }
}
