import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../domain/habit_service.dart';
import '../../models/dosage.dart';
import '../../models/strain.dart';
import '../../theme/app_theme.dart';
import '../../widgets/day_sprig.dart' show sprigLeafColors;
import 'stats_common.dart';
import 'stats_words.dart';

/// Today laid over the days it is made of. One row a day, midnight to
/// midnight, one seed a dose; the cyan line is this minute and runs down
/// through all of them, so what other days had by now is simply what lies to
/// its left. The empty band down the edges is the night.
class TodaySection extends StatefulWidget {
  const TodaySection({
    super.key,
    required this.reading,
    required this.strainsById,
  });

  final HabitReading reading;
  final Map<String, Strain> strainsById;

  @override
  State<TodaySection> createState() => _TodaySectionState();
}

class _TodaySectionState extends State<TodaySection> {
  Timer? _minute;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The line only moves while someone can see it.
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible) {
      if (_minute == null) _nextMinute();
    } else {
      _minute?.cancel();
      _minute = null;
    }
  }

  /// On the minute, so the line and the time in the title turn with the
  /// status bar's clock.
  void _nextMinute() {
    final now = DateTime.now();
    final past = Duration(
      seconds: now.second,
      milliseconds: now.millisecond,
    );
    _minute = Timer(const Duration(minutes: 1) - past, () {
      setState(() {});
      _nextMinute();
    });
  }

  @override
  void dispose() {
    _minute?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reading = widget.reading;
    final now = DateTime.now();
    final pace = reading.paceAt(now);
    // Past midnight with yesterday's reading: the page redoes it itself.
    if (pace == null) return const SizedBox.shrink();
    final words = todayWords(pace);
    final night = reading.night;
    final days = reading.pacedAgainst;
    final scaler = chartTextScaler(context);
    return StatsSection(
      title: words.title,
      detail: words.detail,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: RepaintBoundary(
              child: CustomPaint(
                size: Size(
                  double.infinity,
                  _DayFieldPainter.heightFor(days.length, scaler),
                ),
                painter: _DayFieldPainter(
                  days: days.reversed.toList(),
                  today: [
                    for (final dose in reading.todayDoses)
                      if (!dose.timestamp.isAfter(now)) dose,
                  ],
                  minute: now.hour * 60 + now.minute,
                  strainsById: widget.strainsById,
                  colors: context.c,
                  brightness: Theme.of(context).brightness,
                  ground: Theme.of(context).scaffoldBackgroundColor,
                  scaler: scaler,
                ),
              ),
            ),
          ),
          if (night != null) ...[
            const SizedBox(height: 14),
            Text(nightWords(night), style: quietStyle(context)),
          ],
        ],
      ),
    );
  }
}

/// Where a time of day sits across a drawing, shared by this field and the
/// plate further down.
class HourScale {
  const HourScale(this.left, this.width);

  final double left;
  final double width;

  double at(double minute) => left + minute / 1440 * width;

  double of(DateTime time) {
    final local = time.toLocal();
    return at(local.hour * 60.0 + local.minute);
  }

  static double gutter(TextScaler scaler) => scaler.scale(46);

  void paintHours(
    Canvas canvas, {
    required double top,
    required double bottom,
    required double textAt,
    required AppColors colors,
    required TextScaler scaler,
  }) {
    for (final (hour, label) in const [
      (0, ''),
      (6, '6a'),
      (12, '12p'),
      (18, '6p'),
      (24, ''),
    ]) {
      final x = at(hour * 60.0);
      canvas.drawLine(
        Offset(x, top),
        Offset(x, bottom),
        Paint()
          ..color = colors.hairline
          ..strokeWidth = 1,
      );
      if (label.isEmpty) continue;
      final text = chartText(
        label,
        TextStyle(
          fontFamily: AppType.sans,
          fontSize: 11.5,
          color: colors.textTertiary,
        ),
        scaler,
      );
      text.paint(canvas, Offset(x - text.width / 2, textAt));
    }
  }
}

class _DayFieldPainter extends CustomPainter {
  const _DayFieldPainter({
    required this.days,
    required this.today,
    required this.minute,
    required this.strainsById,
    required this.colors,
    required this.brightness,
    required this.ground,
    required this.scaler,
  });

  /// Newest first.
  final List<HabitDay> days;
  final List<Dosage> today;
  final int minute;
  final Map<String, Strain> strainsById;
  final AppColors colors;
  final Brightness brightness;
  final Color ground;
  final TextScaler scaler;

  static const double _row = 9;
  static const double _todayRow = 40;

  static double heightFor(int days, TextScaler scaler) =>
      scaler.scale(18) + _todayRow + days * _row + 4;

  @override
  void paint(Canvas canvas, Size size) {
    final head = scaler.scale(18);
    final gutter = HourScale.gutter(scaler);
    final hours = HourScale(gutter, size.width - gutter - 6);
    final todayY = head + _todayRow / 2;
    final first = head + _todayRow;
    hours.paintHours(
      canvas,
      top: head,
      bottom: size.height,
      textAt: 0,
      colors: colors,
      scaler: scaler,
    );

    final label = TextStyle(
      fontFamily: AppType.sans,
      fontSize: 11.5,
      color: colors.textTertiary,
    );
    void side(String text, double y, TextStyle style) {
      final painted = chartText(text, style, scaler);
      painted.paint(canvas, Offset(0, y - painted.height / 2));
    }

    side(
      'Today',
      todayY,
      label.copyWith(color: colors.textPrimary, fontWeight: FontWeight.w600),
    );
    canvas.drawLine(
      Offset(hours.left, todayY),
      Offset(hours.at(1440), todayY),
      Paint()
        ..color = colors.hairline
        ..strokeWidth = 1,
    );

    for (var i = 0; i < days.length; i++) {
      final y = first + (i + 0.5) * _row;
      if (i % 7 == 0) side(DateFormat('d MMM').format(days[i].day), y, label);
      for (final dose in days[i].doses) {
        final local = dose.timestamp.toLocal();
        final later = local.hour * 60 + local.minute > minute;
        final color = _color(dose).fill;
        canvas.drawCircle(
          Offset(hours.of(dose.timestamp), y),
          3,
          Paint()..color = later ? color.withValues(alpha: 0.34) : color,
        );
      }
    }

    final x = hours.at(minute.toDouble());
    canvas.drawLine(
      Offset(x, head),
      Offset(x, size.height),
      Paint()
        ..color = colors.accent
        ..strokeWidth = 1.5,
    );

    for (final dose in today) {
      final color = _color(dose);
      final at = Offset(hours.of(dose.timestamp), todayY);
      canvas.drawCircle(at, 7.5, Paint()..color = ground);
      canvas.drawCircle(at, 6, Paint()..color = color.fill);
      canvas.drawCircle(
        at,
        6,
        Paint()
          ..color = color.edge
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }
  }

  ({Color fill, Color edge}) _color(Dosage dose) => sprigLeafColors(
        Color(
          strainsById[dose.strainId]?.color ?? colors.textTertiary.toARGB32(),
        ),
        brightness,
        surface: ground,
      );

  @override
  bool shouldRepaint(covariant _DayFieldPainter old) =>
      old.minute != minute ||
      !listEquals(old.today, today) ||
      old.strainsById != strainsById ||
      old.colors != colors ||
      old.scaler != scaler ||
      old.days.length != days.length ||
      (days.isNotEmpty && !identical(old.days.first, days.first));
}

/// Ninety days or the whole log on one plate: the same drawing as the field
/// above it, pressed flat. Habits show as columns, late nights as strays,
/// weeks away as bare ground.
class DosePlate extends StatelessWidget {
  const DosePlate({super.key, required this.days, required this.strainsById});

  /// Ascending, one entry per calendar day.
  final List<HabitDay> days;
  final Map<String, Strain> strainsById;

  static double rowFor(int days) => (540 / days).clamp(0.6, 4.6);

  @override
  Widget build(BuildContext context) {
    final scaler = chartTextScaler(context);
    var doses = 0;
    for (final day in days) {
      doses += day.count;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          label: 'Every dose by time of day, $doses over ${days.length} days',
          child: RepaintBoundary(
            child: CustomPaint(
              isComplex: true,
              size: Size(
                double.infinity,
                scaler.scale(18) + days.length * rowFor(days.length) + 4,
              ),
              painter: _PlatePainter(
                days: days,
                strainsById: strainsById,
                colors: context.c,
                brightness: Theme.of(context).brightness,
                ground: Theme.of(context).scaffoldBackgroundColor,
                scaler: scaler,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Every dose at its time of day, newest day at the top.',
          style: captionStyle(context),
        ),
      ],
    );
  }
}

class _PlatePainter extends CustomPainter {
  const _PlatePainter({
    required this.days,
    required this.strainsById,
    required this.colors,
    required this.brightness,
    required this.ground,
    required this.scaler,
  });

  final List<HabitDay> days;
  final Map<String, Strain> strainsById;
  final AppColors colors;
  final Brightness brightness;
  final Color ground;
  final TextScaler scaler;

  @override
  void paint(Canvas canvas, Size size) {
    final head = scaler.scale(18);
    final gutter = HourScale.gutter(scaler);
    final hours = HourScale(gutter, size.width - gutter - 6);
    final row = DosePlate.rowFor(days.length);
    hours.paintHours(
      canvas,
      top: head,
      bottom: size.height,
      textAt: 0,
      colors: colors,
      scaler: scaler,
    );

    final paints = <String, Paint>{};
    Paint inkFor(String strainId) => paints[strainId] ??= Paint()
      ..color = _speck(
        Color(strainsById[strainId]?.color ?? colors.textTertiary.toARGB32()),
      ).withValues(alpha: days.length > 150 ? 0.85 : 1);
    final r = (row * 0.36).clamp(1.15, 1.9);
    var lastLabel = double.negativeInfinity;
    for (var i = days.length - 1; i >= 0; i--) {
      final day = days[i];
      final y = head + (days.length - 1 - i + 0.5) * row;
      for (final dose in day.doses) {
        canvas.drawCircle(
          Offset(hours.of(dose.timestamp), y),
          r,
          inkFor(dose.strainId),
        );
      }
      // A month is named where its last day sits, at the top of its block.
      final newest = i == days.length - 1;
      final monthTop = newest || days[i + 1].day.month != day.day.month;
      if (!monthTop) continue;
      if (!newest) {
        canvas.drawLine(
          Offset(hours.left, y - row / 2),
          Offset(hours.at(1440), y - row / 2),
          Paint()
            ..color = colors.hairline
            ..strokeWidth = 1,
        );
      }
      final text = chartText(
        DateFormat(day.day.month == 12 && !newest ? 'MMM yy' : 'MMM')
            .format(day.day),
        TextStyle(
          fontFamily: AppType.sans,
          fontSize: 11.5,
          color: colors.textTertiary,
        ),
        scaler,
      );
      final top = math.max(head, y - row / 2 + 1);
      if (top < lastLabel + text.height) continue;
      if (top + text.height > size.height) continue;
      text.paint(canvas, Offset(0, top));
      lastLabel = top;
    }
  }

  /// Too small for an outline, so on paper the darker edge colour does the
  /// whole job.
  Color _speck(Color strain) {
    final leaf = sprigLeafColors(strain, brightness, surface: ground);
    return brightness == Brightness.light ? leaf.edge : leaf.fill;
  }

  @override
  bool shouldRepaint(covariant _PlatePainter old) =>
      old.days != days ||
      old.strainsById != strainsById ||
      old.colors != colors ||
      old.scaler != scaler;
}
