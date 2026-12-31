import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/express/express_surface.dart';
import 'package:streak/core/express/express_type.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/minimal/minimal_kit.dart';
import 'package:streak/features/habits/widgets/scale_faces.dart';
import 'package:streak/features/journal/data/journal_entry.dart';
import 'package:streak/features/journal/widgets/journal_widgets.dart';
import 'package:streak/features/settings/state/settings_controller.dart';

class JournalMoodChartCard extends StatelessWidget {
  const JournalMoodChartCard({
    super.key,
    required this.stats,
  });

  final JournalStats stats;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final express = settings.isExpressStyle;
    final minimal = settings.isMinimalStyle;
    final scheme = context.colors;
    final muted = context.tokens.muted;
    final today = stats.start.addDays(stats.days - 1);
    final materialL10n = MaterialLocalizations.of(context);

    final body = Semantics(
      label: context.l10n.journal_chart_a11y(stats.totalEntries),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  context.l10n.journal_mood_history,
                  style: express
                      ? ExpressType.headline.at(
                          15,
                          weight: 800,
                          color: scheme.primary,
                        )
                      : TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: scheme.onSurface,
                        ),
                ),
              ),
              Text(
                context.l10n.journal_last_30_days,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (stats.totalEntries == 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                context.l10n.journal_no_mood_data,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13.5, color: muted),
              ),
            )
          else ...[
            SizedBox(
              height: 128,
              child: Row(
                textDirection: TextDirection.ltr,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (var level = JournalEntry.maxMood;
                          level >= JournalEntry.minMood;
                          level--)
                        ScaleFace(level: level, size: 16),
                    ],
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: CustomPaint(
                      painter: _MoodLinePainter(
                        levels: stats.dailyMoods,
                        grid: muted.withValues(alpha: 0.18),
                        line: scheme.primary.withValues(alpha: 0.65),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.only(left: 26),
              child: Row(
                textDirection: TextDirection.ltr,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    materialL10n.formatShortMonthDay(stats.start),
                    style: TextStyle(fontSize: 11, color: muted),
                  ),
                  Text(
                    materialL10n.formatShortMonthDay(today),
                    style: TextStyle(fontSize: 11, color: muted),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              for (var level = JournalEntry.minMood;
                  level <= JournalEntry.maxMood;
                  level++)
                Expanded(
                  child: Semantics(
                    label:
                        '${journalMoodLabel(context, level)}: ${stats.countForMood(level)}',
                    excludeSemantics: true,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ScaleFace(level: level, size: 24),
                        const SizedBox(height: 5),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${stats.countForMood(level)}',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: scheme.onSurface,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );

    if (express) {
      return ExpressCard(
        padding: const EdgeInsets.all(18),
        child: body,
      );
    }
    if (minimal) {
      return MinimalCard(
        padding: const EdgeInsets.all(18),
        child: body,
      );
    }
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(22),
      ),
      child: body,
    );
  }
}

class _MoodLinePainter extends CustomPainter {
  const _MoodLinePainter({
    required this.levels,
    required this.grid,
    required this.line,
  });

  final List<int> levels;
  final Color grid;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 8.0;
    final height = size.height - pad * 2;
    double y(int level) =>
        pad + height * (JournalEntry.maxMood - level) / (JournalEntry.maxMood - 1);
    const side = 5.0;
    final step = levels.length > 1
        ? (size.width - side * 2) / (levels.length - 1)
        : 0.0;
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;

    for (var level = JournalEntry.minMood;
        level <= JournalEntry.maxMood;
        level++) {
      canvas.drawLine(
        Offset(0, y(level)),
        Offset(size.width, y(level)),
        gridPaint,
      );
    }

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = line;

    Path? path;
    for (var i = 0; i < levels.length; i++) {
      final level = levels[i];
      if (level <= 0) {
        if (path != null) canvas.drawPath(path, stroke);
        path = null;
        continue;
      }
      final point = Offset(side + step * i, y(level));
      if (path == null) {
        path = Path()..moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    if (path != null) canvas.drawPath(path, stroke);

    for (var i = 0; i < levels.length; i++) {
      final level = levels[i];
      if (level <= 0) continue;
      canvas.drawCircle(
        Offset(side + step * i, y(level)),
        4,
        Paint()..color = scaleColor(level),
      );
    }
  }

  @override
  bool shouldRepaint(_MoodLinePainter old) =>
      old.levels.join(',') != levels.join(',') ||
      old.grid != grid ||
      old.line != line;
}
