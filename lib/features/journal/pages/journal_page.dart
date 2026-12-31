import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/express/express_button.dart';
import 'package:streak/core/express/express_surface.dart';
import 'package:streak/core/express/express_type.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/extensions/inset_extensions.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/minimal/minimal_kit.dart';
import 'package:streak/core/routing/app_navigator.dart';
import 'package:streak/core/widgets/app_empty_state.dart';
import 'package:streak/core/widgets/app_text_field.dart';
import 'package:streak/features/habits/widgets/scale_faces.dart';
import 'package:streak/features/journal/data/journal_entry.dart';
import 'package:streak/features/journal/pages/journal_editor_page.dart';
import 'package:streak/features/journal/state/journal_controller.dart';
import 'package:streak/features/journal/widgets/journal_mood_chart.dart';
import 'package:streak/features/journal/widgets/journal_widgets.dart';
import 'package:streak/features/settings/state/settings_controller.dart';

class JournalPage extends StatefulWidget {
  const JournalPage({super.key});

  @override
  State<JournalPage> createState() => _JournalPageState();
}

class _JournalPageState extends State<JournalPage> {
  final _search = TextEditingController();
  String _query = '';
  int? _moodFilter;
  String? _tagFilter;

  bool get _hasFilters =>
      _moodFilter != null || _tagFilter != null || _query.trim().isNotEmpty;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _openEditor([JournalEntry? entry]) {
    AppNavigator.push(
      JournalEditorPage(entry: entry),
      fullscreenDialog: entry == null,
    );
  }

  void _clearFilters() {
    _search.clear();
    setState(() {
      _query = '';
      _moodFilter = null;
      _tagFilter = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final journal = context.watch<JournalController>();
    final express = settings.isExpressStyle;
    final minimal = settings.isMinimalStyle;
    final scheme = context.colors;
    final muted = context.tokens.muted;

    final all = journal.all;
    final entries = journal.filtered(
      mood: _moodFilter,
      tag: _tagFilter,
      query: _query,
    );
    final stats = journal.stats();
    final tags = journal.availableTags;
    final canPop = Navigator.of(context).canPop();

    final items = <Object>[];
    var currentDay = '';
    for (final entry in entries) {
      if (entry.date != currentDay) {
        currentDay = entry.date;
        items.add(parseDayKey(entry.date));
      }
      items.add(entry);
    }

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: express ? 60 : (minimal ? 52 : null),
        leadingWidth: express && canPop ? 68 : null,
        automaticallyImplyLeading: !express,
        leading: canPop
            ? (express
                ? Padding(
                    padding: const EdgeInsets.only(left: 16),
                    child: Center(
                      child: ExpressIconButton(
                        icon: LucideIcons.arrowLeft,
                        onPressed: () => AppNavigator.pop(),
                      ),
                    ),
                  )
                : minimal
                    ? IconButton(
                        icon: const Icon(LucideIcons.chevronLeft),
                        onPressed: () => AppNavigator.pop(),
                      )
                    : null)
            : null,
        title: express || minimal ? null : Text(context.l10n.journal),
        actions: [
          if (all.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Center(
                child: Text(
                  context.l10n.journal_entries_count(entries.length),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: muted,
                  ),
                ),
              ),
            ),
          IconButton(
            tooltip: context.l10n.journal_new_entry,
            icon: Icon(LucideIcons.plus, color: scheme.primary),
            onPressed: () => _openEditor(),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: context.pagePadding(
                minimal ? 20 : 16,
                minimal ? 0 : 4,
                minimal ? 20 : 16,
                0,
              ),
              sliver: SliverList.list(
                children: [
                  if (express) ...[
                    ExpressHeadline(title: context.l10n.journal),
                    const SizedBox(height: 16),
                  ],
                  if (minimal) MinimalTitle(title: context.l10n.journal),
                  JournalMoodChartCard(stats: stats),
                  const SizedBox(height: 14),
                  if (all.isNotEmpty || _hasFilters) ...[
                    AppTextField(
                      hint: context.l10n.journal_search_hint,
                      controller: _search,
                      onChanged: (value) => setState(() => _query = value),
                    ),
                    const SizedBox(height: 12),
                    Semantics(
                      label: context.l10n.journal_filter_by_mood,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _MoodFilterChip(
                              label: context.l10n.all,
                              selected: _moodFilter == null,
                              onTap: () => setState(() => _moodFilter = null),
                            ),
                            const SizedBox(width: 8),
                            for (var level = JournalEntry.minMood;
                                level <= JournalEntry.maxMood;
                                level++) ...[
                              _MoodFilterChip(
                                mood: level,
                                label: journalMoodLabel(context, level),
                                selected: _moodFilter == level,
                                onTap: () => setState(
                                  () => _moodFilter =
                                      _moodFilter == level ? null : level,
                                ),
                              ),
                              if (level < JournalEntry.maxMood)
                                const SizedBox(width: 8),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (tags.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final tag in tags) ...[
                              JournalSelectableTag(
                                label: journalTagLabel(context, tag),
                                selected: _tagFilter?.toLowerCase() ==
                                    tag.toLowerCase(),
                                onTap: () => setState(
                                  () => _tagFilter =
                                      _tagFilter?.toLowerCase() ==
                                              tag.toLowerCase()
                                          ? null
                                          : tag,
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                  ],
                ],
              ),
            ),
            if (entries.isEmpty && _hasFilters)
              SliverFillRemaining(
                hasScrollBody: false,
                child: AppEmptyState(
                  icon: LucideIcons.searchX,
                  title: context.l10n.journal_search_empty,
                  action: TextButton(
                    onPressed: _clearFilters,
                    child: Text(context.l10n.journal_clear_filters),
                  ),
                ),
              )
            else if (entries.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: AppEmptyState(
                  icon: LucideIcons.bookOpen,
                  title: context.l10n.journal_empty_title,
                  message: context.l10n.journal_empty_body,
                  action: FilledButton.icon(
                    onPressed: () => _openEditor(),
                    icon: const Icon(LucideIcons.plus, size: 18),
                    label: Text(context.l10n.journal_new_entry),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: context.pagePadding(
                  minimal ? 20 : 16,
                  0,
                  minimal ? 20 : 16,
                  110,
                ),
                sliver: SliverList.builder(
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    if (item is DateTime) {
                      return _JournalDayLabel(
                        date: item,
                        first: index == 0,
                      );
                    }
                    final entry = item as JournalEntry;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: JournalEntryCard(
                        entry: entry,
                        onTap: () => _openEditor(entry),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MoodFilterChip extends StatelessWidget {
  const _MoodFilterChip({
    this.mood,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final int? mood;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final tint = mood == null ? scheme.primary : scaleColor(mood!);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 42),
        child: Material(
          color: selected
              ? tint.withValues(alpha: 0.18)
              : scheme.surfaceContainerHighest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
            side: BorderSide(
              color: selected ? tint : Colors.transparent,
              width: 1.4,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: mood == null ? 14 : 10,
                vertical: 8,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (mood != null) ...[
                    ScaleFace(level: mood!, size: 22),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: selected ? scheme.onSurface : context.tokens.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _JournalDayLabel extends StatelessWidget {
  const _JournalDayLabel({required this.date, required this.first});

  final DateTime date;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final today = AppClock.today();
    final diff = today.epochDay - date.atMidnight.epochDay;
    final label = switch (diff) {
      0 => context.l10n.today,
      1 => context.l10n.yesterday,
      -1 => context.l10n.tomorrow,
      _ => DateFormat.yMMMMd(Localizations.localeOf(context).toString())
          .format(date),
    };
    final settings = context.watch<SettingsController>();
    final express = settings.isExpressStyle;
    final minimal = settings.isMinimalStyle;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        express ? 6 : 2,
        first ? 4 : 14,
        4,
        minimal || express ? 10 : 8,
      ),
      child: Text(
        label,
        style: express
            ? ExpressType.headline.at(
                15,
                weight: 800,
                color: context.colors.primary,
              )
            : minimal
                ? TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: context.colors.onSurface,
                  )
                : TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: context.tokens.muted,
                  ),
      ),
    );
  }
}
