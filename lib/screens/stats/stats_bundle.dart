import 'package:flutter/material.dart';

import '../../domain/analytics_service.dart';
import '../../domain/insights_service.dart';
import '../../domain/date_utils.dart';
import '../../models/strain.dart';
import '../../providers/kratom_provider.dart';

/// No 7d. At four to six doses a day a week holds one weekend, one bad
/// night's sleep and maybe a rest day — enough to swing a percentage by
/// double digits and nowhere near enough to mean anything. Offering it only
/// invites a correction to noise.
enum StatsRange { thirty, ninety, all }

extension StatsRangeX on StatsRange {
  String get label => switch (this) {
        StatsRange.thirty => '30d',
        StatsRange.ninety => '90d',
        StatsRange.all => 'All',
      };

  int? get days => switch (this) {
        StatsRange.thirty => 30,
        StatsRange.ninety => 90,
        StatsRange.all => null,
      };

  /// How the drift sentence names this window.
  String get phrase => switch (this) {
        StatsRange.thirty => 'over the last 30 days',
        StatsRange.ninety => 'over the last 90 days',
        StatsRange.all => 'across your whole history',
      };
}

/// Trailing window for the trajectory line. Four weeks smooths the weekly
/// shape out of the picture without smoothing away a real month-long climb.
const int trajectoryWindowDays = 28;

/// Everything the page draws, computed once per range or data change.
class StatsBundle {
  final StatsRange selected;
  final DateTimeRange range;
  final DriftReading drift;

  /// Closed days inside the range, ascending. [dailyGrams] and [trend] are
  /// aligned to it index for index.
  final List<DateTime> days;
  final List<double> dailyGrams;
  final List<double> trend;

  final DayRhythm rhythm;
  final RotationSummary rotation;
  final DoseStats stats;
  final Map<String, Strain> strainsById;

  /// The plain readout. [rangeFactors] spreads the range's grams over every
  /// closed day, [activeFactors] over the dosed ones only; showing both is the
  /// point, since the gap between them is what rest days are worth.
  final IntakeFactors rangeFactors;
  final IntakeFactors activeFactors;
  final DoseSpacing spacing;
  final WeekdayRhythm weekday;
  final GrandTotals totals;

  /// The insight tier. Each is null until it has enough history to speak.
  final GapCompression? gapCompression;
  final ReturnCycle? returnCycle;
  final RotationBreadth? breadth;
  final FirstDoseDrift? firstDoseDrift;

  /// Any dose ever logged, versus any dose inside the selected range. An
  /// empty 30d window on top of a year of history is a different page from a
  /// brand new install.
  final bool hasHistory;
  final bool hasDataInRange;

  const StatsBundle({
    required this.selected,
    required this.range,
    required this.drift,
    required this.days,
    required this.dailyGrams,
    required this.trend,
    required this.rhythm,
    required this.rotation,
    required this.stats,
    required this.strainsById,
    required this.rangeFactors,
    required this.activeFactors,
    required this.spacing,
    required this.weekday,
    required this.totals,
    required this.gapCompression,
    required this.returnCycle,
    required this.breadth,
    required this.firstDoseDrift,
    required this.hasHistory,
    required this.hasDataInRange,
  });

  /// [sibling] is another range's bundle over the same data and day. What
  /// reads all of history is the same for every range, so it is carried over
  /// instead of being walked again on each tap of the picker.
  factory StatsBundle.compute(
    KratomProvider provider,
    StatsRange selected, {
    StatsBundle? sibling,
  }) {
    final now = DateTime.now();
    final today = startOfDay(now);
    final dosages = provider.dosages;

    DateTime? earliest;
    DateTime? latest;
    for (final dose in dosages) {
      final day = startOfDay(dose.timestamp);
      if (earliest == null || day.isBefore(earliest)) earliest = day;
      if (latest == null || day.isAfter(latest)) latest = day;
    }

    final DateTimeRange range;
    final windowDays = selected.days;
    if (windowDays != null) {
      range = lastNDays(windowDays, now: now);
    } else if (earliest == null) {
      range = lastNDays(1, now: now);
    } else {
      // Imported data can carry future timestamps and DateTimeRange asserts
      // start <= end, so run to the later of today and the last dose.
      range = DateTimeRange(
        start: earliest,
        end: latest!.isAfter(today) ? latest : today,
      );
    }

    // The trailing median needs a full window of history behind the left edge
    // of the chart, or the first four weeks of the line are computed from a
    // handful of days and sag for no reason the data supports. Reach back one
    // window — but never past the first dose he ever logged, where there is
    // no history to reach into and zeros would drag the line down.
    var chartStart = addDays(range.start, -(trajectoryWindowDays - 1));
    if (earliest != null && chartStart.isBefore(earliest)) {
      chartStart = earliest;
    }
    if (chartStart.isAfter(range.start)) chartStart = range.start;

    final chartFacts = closedDayFacts(
      dosages,
      DateTimeRange(start: chartStart, end: range.end),
      now: now,
    );
    final medians = trailingMedian(
      {for (final fact in chartFacts) fact.day: fact.grams},
      trajectoryWindowDays,
    );

    final days = <DateTime>[];
    final dailyGrams = <double>[];
    final trend = <double>[];
    // The warm-up days ahead of the left edge feed the median but must not
    // reach the totals, or the range picker would stop meaning anything.
    final rangeFacts = <DayFacts>[];
    for (var i = 0; i < chartFacts.length; i++) {
      if (chartFacts[i].day.isBefore(range.start)) continue;
      days.add(chartFacts[i].day);
      dailyGrams.add(chartFacts[i].grams);
      trend.add(medians[i].value);
      rangeFacts.add(chartFacts[i]);
    }

    final rotation = rotationSummary(dosages, range);

    return StatsBundle(
      selected: selected,
      range: range,
      drift: computeDrift(dosages, range, now: now),
      days: days,
      dailyGrams: dailyGrams,
      trend: trend,
      rhythm: computeDayRhythm(dosages, range),
      rotation: rotation,
      stats: computeDoseStats(dosages, range, now: now),
      strainsById: {for (final strain in provider.strains) strain.id: strain},
      rangeFactors: IntakeFactors.of(rangeFacts),
      activeFactors: activeDayFactors(rangeFacts),
      spacing: computeDoseSpacing(dosages, range),
      weekday: computeWeekdayRhythm(rangeFacts),
      totals: sibling?.totals ?? grandTotals(dosages, now: now),
      // Insights read all of history, not the selected range: they are
      // comparisons between fixed windows and the range picker must not be
      // able to reshape them.
      gapCompression: sibling != null
          ? sibling.gapCompression
          : computeGapCompression(dosages, now: now),
      returnCycle: sibling != null
          ? sibling.returnCycle
          : computeReturnCycle(dosages, now: now),
      breadth: sibling != null
          ? sibling.breadth
          : computeRotationBreadth(dosages, now: now),
      firstDoseDrift: sibling != null
          ? sibling.firstDoseDrift
          : computeFirstDoseDrift(dosages, now: now),
      hasHistory: dosages.isNotEmpty,
      hasDataInRange: rotation.totalGrams > 0,
    );
  }
}
