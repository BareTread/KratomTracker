import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/habit_service.dart';
import '../../theme/app_theme.dart';
import 'stats_common.dart';

/// Every recent day as one seed, piled by how many doses it had, beside the
/// same pile a month earlier. An average hides that four a day can be four
/// every day or two and six by turns; this cannot.
class OrdinarySection extends StatelessWidget {
  const OrdinarySection({super.key, required this.ordinary});

  final OrdinaryDay ordinary;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final all = [...ordinary.recent, ...ordinary.earlier];
    final low = all.reduce(math.min);
    final high = all.reduce(math.max);
    final counts = [for (var n = low; n <= high; n++) n];
    var tallest = 0;
    for (final n in counts) {
      tallest = math.max(
        tallest,
        math.max(ordinary.daysWith(n), ordinary.earlierDaysWith(n)),
      );
    }
    final compared = ordinary.earlier.isNotEmpty;
    final scaler = chartTextScaler(context);
    final rows = (tallest / _PilePainter.across).ceil();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          label: [
            for (final n in counts)
              '$n doses: ${ordinary.daysWith(n)} days'
                  '${compared ? ', ${ordinary.earlierDaysWith(n)} before' : ''}',
          ].join('. '),
          child: SizedBox(
            width: double.infinity,
            height: rows * _PilePainter.pitch + scaler.scale(46),
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _PilePainter(
                  counts: counts,
                  recent: [for (final n in counts) ordinary.daysWith(n)],
                  earlier: [
                    for (final n in counts) ordinary.earlierDaysWith(n),
                  ],
                  compared: compared,
                  ink: c.textPrimary,
                  quiet: c.textTertiary,
                  line: c.hairline,
                  scaler: scaler,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          compared
              ? 'Doses in a day, one dot per day. '
                  'Rings: the ${ordinary.earlier.length} days before those'
                  '${ordinary.skipsBreak ? ', breaks left out' : ''}.'
              : 'Doses in a day, one dot per day.',
          style: captionStyle(context),
        ),
      ],
    );
  }
}

class _PilePainter extends CustomPainter {
  const _PilePainter({
    required this.counts,
    required this.recent,
    required this.earlier,
    required this.compared,
    required this.ink,
    required this.quiet,
    required this.line,
    required this.scaler,
  });

  /// Seeds to a row of a pile, and their spacing.
  static const across = 3;
  static const pitch = 9.0;
  static const _r = 3.2;

  final List<int> counts;
  final List<int> recent;
  final List<int> earlier;
  final bool compared;
  final Color ink;
  final Color quiet;
  final Color line;
  final TextScaler scaler;

  @override
  void paint(Canvas canvas, Size size) {
    final base = size.height - scaler.scale(22);
    canvas.drawLine(
      Offset(0, base),
      Offset(size.width, base),
      Paint()
        ..color = line
        ..strokeWidth = 1,
    );
    // Few columns would drift apart on the full width, so they stop growing.
    final cell = math.min(size.width / counts.length, 120.0);
    const pile = across * pitch;
    final fill = Paint()..color = ink;
    final ring = Paint()
      ..color = quiet
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    // Both piles fit side by side from 60 px a column; below that they
    // shrink together rather than overlap.
    final need = compared ? pile * 2 + 6 : pile;
    final scale = math.min(1.0, (cell - 4) / need);

    for (var i = 0; i < counts.length; i++) {
      final middle = cell * (i + 0.5);
      final left = middle - need * scale / 2;
      void seeds(int n, double x0, double r, Paint paint) {
        for (var s = 0; s < n; s++) {
          canvas.drawCircle(
            Offset(
              x0 + (s % across + 0.5) * pitch * scale,
              base - 7 - (s ~/ across) * pitch,
            ),
            r * scale,
            paint,
          );
        }
      }

      if (compared) seeds(earlier[i], left, _r - 0.5, ring);
      final x = compared ? left + (pile + 6) * scale : left;
      seeds(recent[i], x, _r, fill);

      if (recent[i] > 0) {
        final figure = chartText(
          '${recent[i]}',
          AppType.display(size: 17, color: ink),
          scaler,
        );
        final top = base - 7 - ((recent[i] - 1) ~/ across) * pitch - _r;
        figure.paint(
          canvas,
          Offset(x + pile * scale / 2 - figure.width / 2, top - figure.height),
        );
      }
      final label = chartText(
        '${counts[i]}',
        TextStyle(fontFamily: AppType.sans, fontSize: 13, color: quiet),
        scaler,
      );
      label.paint(canvas, Offset(middle - label.width / 2, base + 5));
    }
  }

  @override
  bool shouldRepaint(covariant _PilePainter old) =>
      old.recent != recent ||
      old.earlier != earlier ||
      old.ink != ink ||
      old.scaler != scaler;
}
