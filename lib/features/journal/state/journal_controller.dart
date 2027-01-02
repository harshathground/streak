import 'package:flutter/foundation.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/utils/cover_storage.dart';
import 'package:streak/features/journal/data/journal_entry.dart';
import 'package:uuid/uuid.dart';

class JournalController extends ChangeNotifier {
  JournalController() {
    _load();
  }

  static const customTagsSettingKey = 'journalCustomTags';

  late List<JournalEntry> _entries;
  late List<String> _customTags;
  Map<String, List<JournalEntry>>? _days;

  List<JournalEntry> get all => List.unmodifiable(_entries);

  List<String> get customTags => List.unmodifiable(_customTags);

  /// All available tags: built-in presets, saved custom tags, and any tags
  /// appearing on existing entries (deduplicated case-insensitively).
  List<String> get availableTags => JournalEntry.normalizeTags([
        ...JournalEntry.presetTags,
        ..._customTags,
        for (final entry in _entries) ...entry.tags,
      ]);

  Map<String, List<JournalEntry>> get _byDay => _days ??= _groupByDay();

  Map<String, List<JournalEntry>> _groupByDay() {
    final map = <String, List<JournalEntry>>{};
    for (final entry in _entries) {
      map.putIfAbsent(entry.date, () => []).add(entry);
    }
    return map;
  }

  void _load() {
    _entries = LocalStore.readJournalEntries();
    _customTags = JournalEntry.normalizeTags(
      List<String>.from(
        LocalStore.setting(customTagsSettingKey, const <String>[]),
      ),
    );
    _days = null;
  }

  void _changed() {
    _days = null;
    notifyListeners();
  }

  void reload() {
    _load();
    notifyListeners();
  }

  static int _newestFirst(JournalEntry a, JournalEntry b) {
    final byDate = parseDayKey(b.date).compareTo(parseDayKey(a.date));
    if (byDate != 0) return byDate;
    return b.createdAt.compareTo(a.createdAt);
  }

  List<JournalEntry> sorted() => [..._entries]..sort(_newestFirst);

  List<JournalEntry> filtered({
    int? mood,
    String? tag,
    String query = '',
  }) {
    final trimmedQuery = query.trim().toLowerCase();
    final trimmedTag = tag?.trim().toLowerCase() ?? '';
    return [
      for (final entry in _entries)
        if (_matches(entry, mood: mood, tagKey: trimmedTag, query: trimmedQuery))
          entry,
    ]..sort(_newestFirst);
  }

  bool _matches(
    JournalEntry entry, {
    int? mood,
    required String tagKey,
    required String query,
  }) {
    if (mood != null && entry.mood != mood) return false;
    if (tagKey.isNotEmpty &&
        !entry.tags.any((t) => t.toLowerCase() == tagKey)) {
      return false;
    }
    if (query.isEmpty) return true;
    return entry.title.toLowerCase().contains(query) ||
        entry.body.toLowerCase().contains(query) ||
        entry.tags.any((t) => t.toLowerCase().contains(query));
  }

  List<JournalEntry> forDay(String dayKey) =>
      [...?_byDay[dayKey]]..sort(_newestFirst);

  /// Rounded average mood (1..5) for [dayKey], or `null` if no entries exist.
  int? moodForDay(String dayKey) =>
      JournalStats.roundedAverageMood(_byDay[dayKey] ?? const []);

  JournalStats stats({DateTime? today, int days = 30}) =>
      JournalStats.compute(_entries, today: today, days: days);

  Future<void> addCustomTag(String raw) async {
    final clean = raw.trim();
    if (clean.isEmpty) return;
    final key = clean.toLowerCase();
    if (JournalEntry.presetTags.any((t) => t.toLowerCase() == key) ||
        _customTags.any((t) => t.toLowerCase() == key)) {
      return;
    }
    _customTags = [..._customTags, clean];
    await LocalStore.writeSetting(customTagsSettingKey, _customTags);
    notifyListeners();
  }

  Future<JournalEntry> create({
    required String date,
    String title = '',
    String body = '',
    required int mood,
    List<String> tags = const [],
    List<String> photos = const [],
    List<String> audioPaths = const [],
  }) async {
    final now = DateTime.now();
    final normalizedTags = JournalEntry.normalizeTags(tags);
    final entry = JournalEntry(
      id: const Uuid().v4(),
      date: date,
      title: title.trim(),
      body: body.trim(),
      mood: JournalEntry.clampMood(mood),
      tags: normalizedTags,
      photos: [...photos],
      audioPaths: [...audioPaths],
      createdAt: now,
      updatedAt: now,
    );
    _entries.add(entry);
    await LocalStore.writeJournalEntry(entry);
    await _rememberCustomTags(normalizedTags);
    _changed();
    return entry;
  }

  Future<void> update(JournalEntry entry) async {
    final index = _entries.indexWhere((e) => e.id == entry.id);
    if (index == -1) return;
    final dropped = [
      ..._entries[index].photos.where((p) => !entry.photos.contains(p)),
      ..._entries[index].audioPaths.where((p) => !entry.audioPaths.contains(p)),
    ];
    final normalizedTags = JournalEntry.normalizeTags(entry.tags);
    final updated = entry.copyWith(
      title: entry.title.trim(),
      body: entry.body.trim(),
      tags: normalizedTags,
      updatedAt: DateTime.now(),
    );
    _entries[index] = updated;
    await LocalStore.writeJournalEntry(updated);
    await _rememberCustomTags(normalizedTags);
    _changed();
    await CoverStorage.forgetAll(dropped);
  }

  Future<void> remove(String id) async {
    final media = [
      for (final entry in _entries.where((e) => e.id == id)) ...[
        ...entry.photos,
        ...entry.audioPaths,
      ],
    ];
    _entries.removeWhere((e) => e.id == id);
    await LocalStore.removeJournalEntry(id);
    _changed();
    await CoverStorage.forgetAll(media);
  }

  Future<void> _rememberCustomTags(Iterable<String> tags) async {
    var added = false;
    final next = [..._customTags];
    for (final tag in tags) {
      final key = tag.toLowerCase();
      if (JournalEntry.presetTags.any((t) => t.toLowerCase() == key) ||
          next.any((t) => t.toLowerCase() == key)) {
        continue;
      }
      next.add(tag);
      added = true;
    }
    if (!added) return;
    _customTags = next;
    await LocalStore.writeSetting(customTagsSettingKey, _customTags);
  }
}
