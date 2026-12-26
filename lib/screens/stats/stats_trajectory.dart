import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../domain/date_utils.dart';
import '../../domain/habit_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/day_sprig.dart' show sprigLeafPath;
import '../../widgets/vine_painter.dart' show dashPath;
import 'stats_common.dart';
import 'stats_words.dart';

/// The whole log as one stem. Its height is the level, in doses a day; it
/// runs flat for as long as nothing lasting changed and climbs or drops where
/// something did, with a leaf at the turn. The grass under it is the evidence:
/// one blade a week, as tall as that week really was. Where nothing was
/// logged there is no grass, and the stem is only a dotted guess. So is a
/// stretch too short to have a level.
class LevelVine extends StatefulWidget {
  const LevelVine({super.key, required this.reading});

  final HabitReading reading;

  @override
  State<LevelVine> createState() => _LevelVineState();
}

class _LevelVineState extends State<LevelVine> {
  static const double _height = 210;

  /// The first day of the touched blade: blades regroup with the width.
  int? _selected;

  @override
  void didUpdateWidget(LevelVine old) {
    super.didUpdateWidget(old);
    if (old.reading != widget.reading) _selected = null;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final reading = widget.reading;
    final scaler = chartTextScaler(context);
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        final blades = vineBlades(reading.days, reading.breaks, width);
        VineBlade bladeAt(int day) => blades.lastWhere(
              (blade) => blade.first <= day,
              orElse: () => blades.first,
            );
        final selected = _selected == null || blades.isEmpty
            ? null
            : bladeAt(_selected!);

        void select(Offset at) {
          final x = (at.dx / _VinePainter.plotWidth(width)).clamp(0.0, 1.0);
          final day = (x * reading.days.length).floor();
          final first = bladeAt(day).first;
          if (first != _selected) setState(() => _selected = first);
        }

        return Semantics(
          label: _spoken(reading),
          excludeSemantics: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => select(d.localPosition),
                onHorizontalDragStart: (d) => select(d.localPosition),
                onHorizontalDragUpdate: (d) => select(d.localPosition),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: AppMotion.reduced(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 1100),
                  curve: AppMotion.emphasized,
                  builder: (context, grown, _) => RepaintBoundary(
                    child: CustomPaint(
                      size: Size(width, _height + scaler.scale(20)),
                      painter: _VinePainter(
                        reading: reading,
                        blades: blades,
                        selected: selected,
                        grown: grown,
                        colors: c,
                        scaler: scaler,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                selected == null
                    ? 'Doses a day, one line per '
                        '${blades.isEmpty ? 'day' : _span(blades.last.span)}'
                    : _bladeWords(selected, reading),
                style: captionStyle(context).copyWith(
                  color: selected == null ? null : c.textPrimary,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

String _span(int days) => switch (days) {
      1 => 'day',
      7 => 'week',
      14 => 'two weeks',
      28 => 'four weeks',
      _ => '$days days',
    };

String _bladeWords(VineBlade blade, HabitReading reading) {
  final from = reading.days[blade.first].day;
  final year = from.year == reading.now.year ? '' : ' yyyy';
  final date = DateFormat('d MMM$year').format(from);
  final head = blade.span == 1
      ? DateFormat('EEE d MMM$year').format(from)
      : '${capitalised(_span(blade.end - blade.first))} from $date';
  final level = blade.dosesPerDay;
  final out = blade.leftOut;
  if (level == null) return '$head: nothing logged';
  return blade.span == 1
      ? '$head: ${formatAmount(level)} '
          'dose${level == 1 ? '' : 's'}, ${formatAmount(blade.gramsPerDay)} g'
      : '$head: ${formatAmount(level)} doses a day, '
          '${formatAmount(blade.gramsPerDay)} g a day'
          '${out == 0 ? '' : ', leaving out $out empty day${out == 1 ? '' : 's'}'}';
}

String _spoken(HabitReading reading) {
  final month = DateFormat('MMMM yyyy');
  return 'Doses a day over time. ${[
    for (final chapter in reading.chapters.where((c) => c.settled))
      '${month.format(chapter.start)} to ${month.format(chapter.end)}: '
          'about ${formatAmount(chapter.dosesPerDay)}',
  ].join('. ')}';
}

/// One blade: the days from index [first] up to [end], averaged over those not
/// inside a break. [dosesPerDay] is null when all of them were. [span] is the
/// usual width; the oldest blade can be somewhat wider or narrower.
class VineBlade {
  const VineBlade(
    this.first,
    this.end,
    this.span,
    this.dosesPerDay,
    this.gramsPerDay,
    this.leftOut,
  );

  final int first;
  final int end;
  final int span;
  final double? dosesPerDay;
  final double gramsPerDay;

  /// Break days among them.
  final int leftOut;
}

/// Daily blades while they fit, then whole weeks, then more. Counted back
/// from yesterday, so the newest blade is always a full one.
List<VineBlade> vineBlades(
  List<HabitDay> days,
  List<({DateTime first, DateTime last})> breaks,
  double width,
) {
  if (days.isEmpty) return const [];
  final span = [1, 7, 14, 28].firstWhere(
    (s) => width / (days.length / s) >= 4.2,
    orElse: () => 28,
  );
  final broken = List.filled(days.length, false);
  final origin = days.first.day;
  for (final gap in breaks) {
    final from = daysBetween(origin, gap.first);
    final to = daysBetween(origin, gap.last);
    for (var i = from; i <= to; i++) {
      broken[i] = true;
    }
  }
  final blades = <VineBlade>[];
  for (var end = days.length; end > 0; end = blades.last.first) {
    // A stub of a week at the start joins the week after it.
    final first = end - span < span / 2 ? 0 : end - span;
    var doses = 0;
    var grams = 0.0;
    var seen = 0;
    for (var i = first; i < end; i++) {
      if (broken[i]) continue;
      seen++;
      doses += days[i].count;
      grams += days[i].grams;
    }
    blades.add(
      VineBlade(
        first,
        end,
        span,
        seen == 0 ? null : doses / seen,
        seen == 0 ? 0 : grams / seen,
        end - first - seen,
      ),
    );
  }
  return blades.reversed.toList();
}

class _VinePainter extends CustomPainter {
  const _VinePainter({
    required this.reading,
    required this.blades,
    required this.selected,
    required this.grown,
    required this.colors,
    required this.scaler,
  });

  final HabitReading reading;
  final List<VineBlade> blades;
  final VineBlade? selected;
  final double grown;
  final AppColors colors;
  final TextScaler scaler;

  /// Room past yesterday for the tip.
  static double plotWidth(double width) => width - 14;

  @override
  void paint(Canvas canvas, Size size) {
    final days = reading.days;
    if (days.isEmpty) return;
    final base = size.height - scaler.scale(20);
    final plot = plotWidth(size.width);
    double x(num day) => day / days.length * plot;

    var peak = 1.0;
    for (final blade in blades) {
      peak = math.max(peak, blade.dosesPerDay ?? 0);
    }
    // A few days back can stand above the wide blade they share.
    for (final chapter in reading.chapters) {
      peak = math.max(peak, chapter.dosesPerDay);
    }
    // The figures over the stem need a line of their own above the grass.
    final top = scaler.scale(26);
    double y(double level) => base - level / peak * (base - top);

    final gap = blades.isEmpty ? 4.0 : x(blades.last.span);
    final stroke = (gap * 0.34).clamp(1.2, 3.0);
    for (final blade in blades) {
      final level = blade.dosesPerDay;
      if (level == null || level <= 0) continue;
      final at = x((blade.first + blade.end) / 2);
      final lit = identical(blade, selected);
      canvas.drawLine(
        Offset(at, base),
        Offset(at, y(level)),
        Paint()
          ..color = lit
              ? colors.textPrimary
              : colors.textTertiary.withValues(alpha: 0.42)
          ..strokeWidth = lit ? stroke + 0.8 : stroke
          ..strokeCap = StrokeCap.round,
      );
    }
    canvas.drawLine(
      Offset(0, base),
      Offset(size.width, base),
      Paint()
        ..color = colors.hairline
        ..strokeWidth = 1,
    );
    _months(canvas, base, x, plot);

    // The stem grows in from the first day.
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(-2, 0, 2 + size.width * grown, size.height));
    final origin = days.first.day;
    int index(DateTime day) => daysBetween(origin, day);
    final ink = Paint()
      ..color = colors.textPrimary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final chapters = reading.chapters;
    final solid = Path();
    final guessed = Path();
    Offset? pen;
    for (var i = 0; i < chapters.length; i++) {
      final chapter = chapters[i];
      final stem = chapter.settled ? solid : guessed;
      final level = y(chapter.dosesPerDay);
      final from = index(chapter.start);
      final to = index(chapter.end) + 1;
      var start = Offset(x(from), level);
      if (pen != null) {
        if (x(from) - pen.dx > 1.5) {
          // Days between the two are a break: joined, but only as a guess.
          _join(guessed, pen, start);
        } else {
          final reach = math.min(
            13.0,
            math.min(x(to) - x(from), pen.dx) * 0.45,
          );
          start = Offset(x(from) + reach, level);
          _join(solid, Offset(pen.dx - reach, pen.dy), start);
        }
      }
      final last = i == chapters.length - 1;
      final next = last ? null : chapters[i + 1];
      final meets = next != null && index(next.start) == to;
      final end = meets
          ? x(to) - math.min(13.0, math.min(x(index(next.end) + 1) - x(to), x(to)) * 0.45)
          : x(to);
      // Short breaks inside the level.
      var at = start.dx;
      for (final gap in reading.breaks) {
        final a = index(gap.first);
        final b = index(gap.last) + 1;
        if (a < from || b > to) continue;
        if (x(b) - x(a) < 3) continue;
        stem
          ..moveTo(at, level)
          ..lineTo(math.max(at, x(a)), level);
        guessed
          ..moveTo(math.max(at, x(a)), level)
          ..lineTo(x(b), level);
        at = x(b);
      }
      stem
        ..moveTo(at, level)
        ..lineTo(math.max(at, end), level);
      pen = Offset(x(to), level);
    }

    final tip = Offset(size.width - 6, pen?.dy ?? base);
    if (pen != null) {
      // Empty since: a guess, whether or not logging resumed today.
      final toTip = x(days.length) - pen.dx > 0.5 || !chapters.last.settled
          ? guessed
          : solid;
      toTip
        ..moveTo(pen.dx, pen.dy)
        ..lineTo(tip.dx, tip.dy);
    }
    // A halo in the ground colour lifts the stem off the grass.
    canvas.drawPath(
      solid,
      Paint()
        ..color = colors.surfaceSunken.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7,
    );
    canvas.drawPath(solid, ink);
    canvas.drawPath(
      dashPath(guessed, pattern: const [2, 6]),
      Paint()
        ..color = colors.textTertiary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );

    double? named;
    for (var i = 0; i < chapters.length; i++) {
      final chapter = chapters[i];
      final last = i == chapters.length - 1;
      final from = x(index(chapter.start));
      final to = x(index(chapter.end) + 1);
      final level = y(chapter.dosesPerDay);
      if (i > 0 && !chapter.afterLongBreak) {
        final up = chapter.dosesPerDay > chapters[i - 1].dosesPerDay;
        canvas.drawPath(
          sprigLeafPath(
            Offset(from, (level + y(chapters[i - 1].dosesPerDay)) / 2),
            17,
            up ? -math.pi * 0.78 : -math.pi * 0.22,
            bend: up ? 0.35 : -0.35,
          ),
          Paint()..color = colors.textPrimary,
        );
      }
      if (!chapter.settled) continue;
      // The same level again after a break needs no second figure.
      final known = named;
      if (!last &&
          known != null &&
          (chapter.dosesPerDay - known).abs() < minLevelStep) {
        continue;
      }
      final figure = chartText(
        chapter.dosesPerDay.toStringAsFixed(1),
        AppType.display(size: 22, color: colors.textPrimary),
        scaler,
      );
      if (to - from < figure.width + 8) continue;
      named = chapter.dosesPerDay;
      // Over the grass it stands on, not in it.
      final left = last ? to - figure.width : from + (i == 0 ? 0 : 10);
      var ceiling = level;
      for (final blade in blades) {
        final at = x((blade.first + blade.end) / 2);
        if (blade.dosesPerDay == null) continue;
        if (at < left - 4 || at > left + figure.width + 4) continue;
        ceiling = math.min(ceiling, y(blade.dosesPerDay!));
      }
      figure.paint(canvas, Offset(left, ceiling - figure.height - 3));
    }
    canvas.restore();

    if (pen != null && grown > 0.92) {
      canvas.drawCircle(
        tip,
        9,
        Paint()..color = colors.accent.withValues(alpha: 0.28),
      );
      canvas.drawCircle(tip, 5, Paint()..color = colors.accent);
    }
  }

  static void _join(Path path, Offset a, Offset b) {
    final middle = (a.dx + b.dx) / 2;
    path
      ..moveTo(a.dx, a.dy)
      ..cubicTo(middle, a.dy, middle, b.dy, b.dx, b.dy);
  }

  void _months(
    Canvas canvas,
    double base,
    double Function(num) x,
    double plot,
  ) {
    final days = reading.days;
    final style = TextStyle(
      fontFamily: AppType.sans,
      fontSize: 11.5,
      color: colors.textTertiary,
    );
    final months = <DateTime>[];
    var month = DateTime(days.first.day.year, days.first.day.month + 1);
    while (!month.isAfter(days.last.day)) {
      months.add(month);
      month = DateTime(month.year, month.month + 1);
    }
    if (months.isEmpty) {
      final text = chartText(
        DateFormat('d MMM').format(days.first.day),
        style,
        scaler,
      );
      text.paint(canvas, Offset(0, base + 6));
      return;
    }
    final room = plot / (days.length / 30.4);
    final step = [1, 2, 3, 6, 12].firstWhere(
      (s) => s * room >= scaler.scale(44),
      orElse: () => 12,
    );
    for (final month in months) {
      if ((month.month - 1) % step != 0) continue;
      final at = x(daysBetween(days.first.day, month));
      canvas.drawLine(
        Offset(at, base),
        Offset(at, base + 4),
        Paint()
          ..color = colors.textTertiary
          ..strokeWidth = 1,
      );
      final text = chartText(
        month.month == 1
            ? DateFormat('yyyy').format(month)
            : DateFormat('MMM').format(month),
        style,
        scaler,
      );
      if (at + 4 + text.width > plot + 14) continue;
      text.paint(canvas, Offset(at + 4, base + 6));
    }
  }

  @override
  bool shouldRepaint(covariant _VinePainter old) =>
      old.reading != reading ||
      old.selected != selected ||
      old.grown != grown ||
      old.colors != colors ||
      old.scaler != scaler ||
      old.blades.length != blades.length;
}
