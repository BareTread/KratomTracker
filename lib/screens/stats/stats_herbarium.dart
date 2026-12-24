import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../domain/date_utils.dart';
import '../../providers/kratom_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/day_sprig.dart';
import '../../widgets/dose_amount_control.dart' show formatDoseAmount;
import '../../widgets/dose_history_row.dart';
import '../../widgets/sheet_header.dart';
import 'stats_bundle.dart';

/// The range as a page of pressed sprigs, one per closed day, seven to a row
/// (Monday first, like the Home week strip). Every leaf is a dose at its time
/// of day; leaf length is grams on one scale for the whole page, so a heavy
/// day is visibly heavier and a rest day is a bare stem with a bud.
class StatsHerbarium extends StatelessWidget {
  const StatsHerbarium({super.key, required this.bundle});

  final StatsBundle bundle;

  static const double sprigHeight = 64;
  static const double sprigWidth = 40;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final days = bundle.days;
    if (days.isEmpty) return const SizedBox.shrink();

    // The page above rebuilds this with a new bundle when a dose changes.
    final provider = context.read<KratomProvider>();
    final byDay = {
      for (final day in days)
        day: [
          for (final dose in provider.getDosagesForDate(day))
            SprigDose.fromDosage(
              dose,
              Color(
                bundle.strainsById[dose.strainId]?.color ??
                    c.textTertiary.toARGB32(),
              ),
            ),
        ],
    };
    final first = days.first;
    final scale = sprigScaleFor(byDay.values);

    // The exception worth naming: the heaviest day gets its total under it.
    DateTime? heaviest;
    var heaviestGrams = 0.0;
    for (var i = 0; i < days.length; i++) {
      if (bundle.dailyGrams[i] > heaviestGrams) {
        heaviestGrams = bundle.dailyGrams[i];
        heaviest = days[i];
      }
    }

    final today = startOfDay(DateTime.now());
    final leading = first.weekday - 1;
    final cells = <DateTime?>[
      for (var i = 0; i < leading; i++) null,
      ...days,
    ];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }

    final weekdays = [
      for (var i = 0; i < 7; i++)
        DateFormat.E().format(DateTime(2024, 1, 1 + i)).substring(0, 1),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(),
        const SizedBox(height: 14),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '${DateFormat('d MMM').format(first)} – ${DateFormat('d MMM').format(days.last)}',
              style: AppType.display(size: 22, color: c.textPrimary),
            ),
            Text(
              'Tap a day for details',
              style: TextStyle(fontSize: 13, color: c.textSecondary),
            ),
          ],
        ),
        const SizedBox(height: 14),
        ExcludeSemantics(
          child: Row(
            children: [
              for (final label in weekdays)
                Expanded(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: AppType.eyebrow(c.textTertiary),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        for (var row = 0; row < cells.length ~/ 7; row++)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.hairline)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final day in cells.skip(row * 7).take(7))
                  Expanded(
                    child: day == null
                        ? const SizedBox(height: sprigHeight + 16)
                        : _SprigCell(
                            day: day,
                            doses: byDay[day]!,
                            scale: scale,
                            isToday: day == today,
                            heaviestGrams:
                                day == heaviest ? heaviestGrams : null,
                          ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 10),
        Text(
          'Each leaf marks a dose, morning at the top. '
          'The longest leaf is ${_grams(scale)} g.',
          style: TextStyle(
            fontFamily: AppType.sans,
            fontSize: 12,
            height: 1.35,
            color: c.textTertiary,
          ),
        ),
      ],
    );
  }
}

class _SprigCell extends StatelessWidget {
  const _SprigCell({
    required this.day,
    required this.doses,
    required this.scale,
    required this.isToday,
    this.heaviestGrams,
  });

  final DateTime day;
  final List<SprigDose> doses;
  final double scale;

  /// Today is still growing: an empty today is not a rest day (no bud), and
  /// its date takes the accent the Home week strip uses for today.
  final bool isToday;
  final double? heaviestGrams;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final heaviest = heaviestGrams != null;
    final date = day.day == 1 ? DateFormat('d MMM').format(day) : '${day.day}';
    void openDay() => showAppSheet<void>(
          context,
          builder: (_) =>
              _DaySheet(day: day, doses: doses, scale: scale, isToday: isToday),
        );
    return Semantics(
      label: doses.isEmpty && isToday
          ? 'Today, no doses yet'
          : daySprigLabel(day, doses),
      button: true,
      onTap: openDay,
      excludeSemantics: true,
      child: InkWell(
        onTap: openDay,
        borderRadius: BorderRadius.circular(10),
        child: Column(
          children: [
            DaySprig(
              key: ValueKey('stats-sprig-${day.year}-${day.month}-${day.day}'),
              doses: doses,
              scaleGrams: scale,
              rest: !isToday,
              size: const Size(
                StatsHerbarium.sprigWidth,
                StatsHerbarium.sprigHeight,
              ),
            ),
            const SizedBox(height: 2),
            SizedBox(
              height: 14,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  heaviest ? '$date · ${_grams(heaviestGrams!)}g' : date,
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: AppType.sans,
                    fontSize: 12,
                    height: 1.2,
                    fontWeight:
                        heaviest || isToday ? FontWeight.w600 : FontWeight.w500,
                    color: isToday
                        ? c.accent
                        : heaviest
                            ? c.textPrimary
                            : c.textTertiary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DaySheet extends StatelessWidget {
  const _DaySheet({
    required this.day,
    required this.doses,
    required this.scale,
    required this.isToday,
  });
  final DateTime day;
  final List<SprigDose> doses;
  final double scale;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final provider = context.read<KratomProvider>();
    final entries = provider.getDosagesForDate(day);
    final total = formatDoseAmount(provider.totalForDate(day));
    final count = entries.length;
    final summary = count == 0
        ? (isToday ? 'No doses yet' : 'No doses recorded')
        : '${total}g · $count ${count == 1 ? 'dose' : 'doses'}';
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          SheetHeader(
            leading: DaySprig(
              doses: doses,
              scaleGrams: scale,
              rest: !isToday,
              surface: context.c.surfaceRaised,
              size: const Size(54, 80),
            ),
            title: DateFormat('EEEE d MMMM').format(day),
            subtitle: summary,
            trailing: CloseButton(onPressed: () => Navigator.pop(context)),
          ),
          for (final entry in entries)
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: SheetHeader.inset),
              child: DoseHistoryRow(dosage: entry),
            ),
        ],
      ),
    );
  }
}

String _grams(double value) {
  final rounded = value.roundToDouble();
  return (value - rounded).abs() < 0.05
      ? rounded.toStringAsFixed(0)
      : value.toStringAsFixed(1);
}
