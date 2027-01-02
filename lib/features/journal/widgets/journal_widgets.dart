import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/express/express_surface.dart';
import 'package:streak/core/express/express_type.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/minimal/minimal_kit.dart';
import 'package:streak/core/widgets/photo_viewer.dart';
import 'package:streak/features/habits/widgets/scale_faces.dart';
import 'package:streak/features/journal/data/journal_entry.dart';
import 'package:streak/features/settings/state/settings_controller.dart';

String journalMoodLabel(BuildContext context, int mood) => switch (mood.clamp(1, 5)) {
      1 => context.l10n.journal_mood_1,
      2 => context.l10n.journal_mood_2,
      3 => context.l10n.journal_mood_3,
      4 => context.l10n.journal_mood_4,
      _ => context.l10n.journal_mood_5,
    };

String journalTagLabel(BuildContext context, String tag) => switch (tag.toLowerCase()) {
      'tired' => context.l10n.journal_tag_tired,
      'focused' => context.l10n.journal_tag_focused,
      'anxious' => context.l10n.journal_tag_anxious,
      'grateful' => context.l10n.journal_tag_grateful,
      'calm' => context.l10n.journal_tag_calm,
      'energized' => context.l10n.journal_tag_energized,
      _ => tag,
    };

List<PhotoShot> journalPhotoShots(BuildContext context, JournalEntry entry) {
  final locale = Localizations.localeOf(context).toString();
  final day = DateFormat.yMMMMd(locale).format(parseDayKey(entry.date));
  final text = entry.title.isNotEmpty ? entry.title : entry.body;
  return [
    for (final path in entry.photos)
      PhotoShot(path: path, day: day, text: text),
  ];
}

class JournalMoodDot extends StatelessWidget {
  const JournalMoodDot({
    super.key,
    required this.mood,
    this.size = 5,
  });

  final int mood;
  final double size;

  @override
  Widget build(BuildContext context) {
    final label = journalMoodLabel(context, mood);
    return Semantics(
      label: context.l10n.journal_mood_dot_a11y(label),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: scaleColor(mood),
        ),
      ),
    );
  }
}

class JournalMoodBadge extends StatelessWidget {
  const JournalMoodBadge({
    super.key,
    required this.mood,
    this.size = 28,
  });

  final int mood;
  final double size;

  @override
  Widget build(BuildContext context) {
    final label = journalMoodLabel(context, mood);
    return Semantics(
      label: context.l10n.journal_mood_label(label),
      child: Tooltip(
        message: label,
        child: ScaleFace(level: JournalEntry.clampMood(mood), size: size),
      ),
    );
  }
}

class JournalEntryCard extends StatelessWidget {
  const JournalEntryCard({
    super.key,
    required this.entry,
    required this.onTap,
  });

  final JournalEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final express = settings.isExpressStyle;
    final minimal = settings.isMinimalStyle;
    final scheme = context.colors;
    final muted = context.tokens.muted;
    final locale = Localizations.localeOf(context).toString();
    final time = DateFormat.Hm(locale).format(entry.createdAt);
    final moodLabel = journalMoodLabel(context, entry.mood);
    final hasTitle = entry.title.isNotEmpty;
    final headline = hasTitle ? entry.title : context.l10n.journal_untitled;
    final preview = hasTitle ? entry.body : entry.body;

    final content = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: JournalMoodBadge(mood: entry.mood, size: 34),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      headline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: express
                          ? ExpressType.headline.at(
                              16,
                              weight: 800,
                              color: scheme.onSurface,
                            )
                          : TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurface,
                            ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    time,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: muted,
                    ),
                  ),
                ],
              ),
              if (preview.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  preview,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.35,
                    color: muted,
                  ),
                ),
              ],
              if (entry.tags.isNotEmpty ||
                  entry.photos.isNotEmpty ||
                  entry.audioPaths.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final tag in entry.tags)
                      JournalTagPill(label: journalTagLabel(context, tag)),
                    if (entry.photos.isNotEmpty)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.image, size: 13, color: muted),
                          const SizedBox(width: 4),
                          Text(
                            '${entry.photos.length}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: muted,
                            ),
                          ),
                        ],
                      ),
                    if (entry.audioPaths.isNotEmpty)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.mic, size: 13, color: muted),
                          const SizedBox(width: 4),
                          Text(
                            '${entry.audioPaths.length}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: muted,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );

    final semanticLabel = [
      headline,
      context.l10n.journal_mood_label(moodLabel),
      time,
      if (preview.isNotEmpty) preview,
    ].join(', ');

    if (express) {
      return Semantics(
        button: true,
        label: semanticLabel,
        child: ExpressCard(
          onTap: onTap,
          padding: const EdgeInsets.all(16),
          child: ExcludeSemantics(child: content),
        ),
      );
    }

    if (minimal) {
      return Semantics(
        button: true,
        label: semanticLabel,
        child: MinimalCard(
          onTap: onTap,
          padding: const EdgeInsets.all(16),
          child: ExcludeSemantics(child: content),
        ),
      );
    }

    return Semantics(
      button: true,
      label: semanticLabel,
      child: Material(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: ExcludeSemantics(child: content),
          ),
        ),
      ),
    );
  }
}

class JournalTagPill extends StatelessWidget {
  const JournalTagPill({
    super.key,
    required this.label,
    this.selected = false,
  });

  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: selected
            ? scheme.primary.withValues(alpha: 0.18)
            : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: selected ? scheme.primary : context.tokens.muted,
        ),
      ),
    );
  }
}

class JournalSelectableTag extends StatelessWidget {
  const JournalSelectableTag({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Material(
          color: selected
              ? scheme.primary.withValues(alpha: 0.18)
              : scheme.surfaceContainerHighest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
            side: BorderSide(
              color: selected ? scheme.primary : Colors.transparent,
              width: 1.3,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: selected ? scheme.primary : scheme.onSurface,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
