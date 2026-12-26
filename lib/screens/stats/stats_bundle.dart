import 'package:flutter/material.dart';

import '../../domain/analytics_service.dart';
import '../../domain/date_utils.dart';
import '../../domain/habit_service.dart';
import '../../models/strain.dart';
import '../../providers/kratom_provider.dart';

/// What the record at the foot of the page covers. The readings above it
/// choose their own windows and do not follow this.
///
/// No 7d: a week holds one weekend and one bad night, and offering it only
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
}

/// The plain account of one range, today included: sums of what was logged,
/// never averages, so nothing here can disagree with the readings above.
class StatsBundle {
  const StatsBundle({
    required this.reading,
    required this.selected,
    required this.range,
    required this.days,
    required this.rotation,
    required this.typicalGap,
    required this.strainsById,
  });

  /// The whole log, whatever range is picked.
  final HabitReading reading;

  final StatsRange selected;
  final DateTimeRange range;

  /// Every calendar day in the range, ascending; the last one is today.
  final List<HabitDay> days;
  final RotationSummary rotation;
  final Duration? typicalGap;
  final Map<String, Strain> strainsById;

  int get doses => days.fold(0, (sum, day) => sum + day.count);
  double get grams => days.fold(0, (sum, day) => sum + day.grams);
  int get daysLogged => days.where((day) => day.count > 0).length;

  /// [sibling] is another range over the same data and day. The reading is
  /// the same for all of them, so it is carried over, not worked out again.
  factory StatsBundle.compute(
    KratomProvider provider,
    StatsRange selected, {
    StatsBundle? sibling,
  }) {
    final dosages = provider.dosages;
    final reading =
        sibling?.reading ?? HabitReading.of(dosages, now: DateTime.now());
    final today = startOfDay(reading.now);
    final first = reading.days.isEmpty ? today : reading.days.first.day;
    final window = selected.days;
    var start = window == null ? first : addDays(today, -(window - 1));
    // Days before the log began are not empty days.
    if (window != null && start.isBefore(first)) start = first;
    final range = DateTimeRange(start: start, end: today);
    return StatsBundle(
      reading: reading,
      selected: selected,
      range: range,
      days: [
        for (final day in reading.days)
          if (!day.day.isBefore(start)) day,
        HabitDay(today, reading.todayDoses),
      ],
      rotation: rotationSummary(dosages, range),
      typicalGap: typicalDoseGap(dosages, range),
      strainsById: sibling?.strainsById ??
          {for (final strain in provider.strains) strain.id: strain},
    );
  }
}
