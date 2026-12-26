import 'package:flutter/material.dart';

import '../../domain/habit_service.dart';
import '../../theme/app_theme.dart';
import 'stats_common.dart';
import 'stats_words.dart';

/// Which part of the day the latest change of level sits in: one line per
/// part, from the level before (ring) to the level now (dot).
class ChangeSection extends StatelessWidget {
  const ChangeSection({super.key, required this.change, required this.now});

  final LevelChange change;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final (:before, now: after) = tenthsOfChange(change.before, change.now);
    final peak = [...change.before, ...change.now]
        .reduce((a, b) => a > b ? a : b);
    final figures = TextStyle(
      color: c.textPrimary,
      fontSize: 14,
      height: 1.2,
      fontWeight: FontWeight.w600,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    String tenths(int n) => '${n ~/ 10}.${n % 10}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final part in DayPart.values)
          // Nights with nothing before or since are no news.
          if (before[part.index] > 0 || after[part.index] > 0)
            Semantics(
              label: '${dayPartName(part)}: ${tenths(after[part.index])} doses '
                  'a day, ${tenths(before[part.index])} before',
              excludeSemantics: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(
                  children: [
                    SizedBox(
                      width: columnWidth(context, 82),
                      child: Text(
                        dayPartName(part),
                        style: quietStyle(context).copyWith(height: 1.2),
                      ),
                    ),
                    Expanded(
                      child: CustomPaint(
                        size: const Size(double.infinity, 12),
                        painter: _ShiftPainter(
                          before: change.before[part.index] / peak,
                          now: change.now[part.index] / peak,
                          ink: c.textPrimary,
                          quiet: c.textTertiary,
                          track: c.hairline,
                          ground: Theme.of(context).scaffoldBackgroundColor,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: columnWidth(context, 76),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '${tenths(before[part.index])}  ',
                              style: figures.copyWith(
                                color: c.textTertiary,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                            TextSpan(text: tenths(after[part.index])),
                          ],
                        ),
                        textAlign: TextAlign.right,
                        style: figures,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        const SizedBox(height: 10),
        Text(
          'Doses a day. Ring: before ${aboutWhen(change.start, now)}. '
          'Dot: since.',
          style: captionStyle(context),
        ),
      ],
    );
  }
}

class _ShiftPainter extends CustomPainter {
  const _ShiftPainter({
    required this.before,
    required this.now,
    required this.ink,
    required this.quiet,
    required this.track,
    required this.ground,
  });

  final double before;
  final double now;
  final Color ink;
  final Color quiet;
  final Color track;
  final Color ground;

  @override
  void paint(Canvas canvas, Size size) {
    const r = 4.5;
    final y = size.height / 2;
    double x(double v) => r + (size.width - 2 * r) * v;
    canvas.drawLine(
      Offset(r, y),
      Offset(size.width - r, y),
      Paint()
        ..color = track
        ..strokeWidth = 1,
    );
    canvas.drawLine(
      Offset(x(before), y),
      Offset(x(now), y),
      Paint()
        ..color = ink
        ..strokeWidth = 2,
    );
    canvas.drawCircle(Offset(x(before), y), r, Paint()..color = ground);
    canvas.drawCircle(
      Offset(x(before), y),
      r - 0.75,
      Paint()
        ..color = quiet
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    canvas.drawCircle(Offset(x(now), y), r + 1.5, Paint()..color = ground);
    canvas.drawCircle(Offset(x(now), y), r, Paint()..color = ink);
  }

  @override
  bool shouldRepaint(covariant _ShiftPainter old) =>
      old.before != before ||
      old.now != now ||
      old.ink != ink ||
      old.quiet != quiet ||
      old.track != track ||
      old.ground != ground;
}
