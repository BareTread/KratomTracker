import 'package:flutter/material.dart';

import '../models/dosage.dart';
import 'date_utils.dart';

/// One strain's lifetime figures, for its detail sheet.
class StrainInsight {
  final int totalDoses;
  final double totalGrams;
  final double avgDoseSize;
  final ({double p25, double median, double p75})? doseSpread;
  final DateTime? firstUsed;
  final DateTime? lastUsed;

  const StrainInsight({
    required this.totalDoses,
    required this.totalGrams,
    required this.avgDoseSize,
    required this.doseSpread,
    required this.firstUsed,
    required this.lastUsed,
  });
}

StrainInsight computeStrainInsight(
  String strainId,
  List<Dosage> all,
) {
  final doses = all.where((dose) => dose.strainId == strainId).toList()
    ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
  final totalGrams = doses.fold<double>(0, (sum, dose) => sum + dose.amount);
  final sortedAmounts = doses.map((dose) => dose.amount).toList()..sort();

  return StrainInsight(
    totalDoses: doses.length,
    totalGrams: totalGrams,
    avgDoseSize: doses.isEmpty ? 0 : totalGrams / doses.length,
    doseSpread: sortedAmounts.isEmpty
        ? null
        : (
            p25: _percentile(sortedAmounts, 0.25),
            median: _percentile(sortedAmounts, 0.5),
            p75: _percentile(sortedAmounts, 0.75),
          ),
    firstUsed: doses.isEmpty ? null : doses.first.timestamp,
    lastUsed: doses.isEmpty ? null : doses.last.timestamp,
  );
}

// ---------------------------------------------------------------------------
// Rotation
// ---------------------------------------------------------------------------

/// One strain's slice of the range, or the folded tail when [strainId] is null.
class StrainShare {
  final String? strainId;
  final int daysUsed;

  /// 0–1 of the range's total grams.
  final double share;

  const StrainShare({
    required this.strainId,
    required this.daysUsed,
    required this.share,
  });
}

class RotationSummary {
  /// Top strains by grams, then the folded tail last when there is one.
  final List<StrainShare> rows;

  /// Every strain in the range, the folded ones included.
  final int strainCount;

  const RotationSummary({required this.rows, required this.strainCount});
}

const int rotationTopCount = 8;

RotationSummary rotationSummary(
  List<Dosage> dosages,
  DateTimeRange range, {
  int topCount = rotationTopCount,
}) {
  final grams = <String, double>{};
  final days = <String, Set<DateTime>>{};
  var totalGrams = 0.0;

  for (final dose in dosages) {
    if (!inRangeInclusive(dose.timestamp, range.start, range.end)) continue;
    grams[dose.strainId] = (grams[dose.strainId] ?? 0) + dose.amount;
    (days[dose.strainId] ??= <DateTime>{}).add(startOfDay(dose.timestamp));
    totalGrams += dose.amount;
  }

  final ranked = grams.keys.toList()
    ..sort((a, b) {
      final byGrams = grams[b]!.compareTo(grams[a]!);
      // Stable, so a redraw cannot shuffle two strains that tie.
      return byGrams != 0 ? byGrams : a.compareTo(b);
    });

  double shareOf(double g) => totalGrams <= 0 ? 0 : g / totalGrams;

  final rest = ranked.skip(topCount).toList();
  return RotationSummary(
    rows: [
      for (final id in ranked.take(topCount))
        StrainShare(
          strainId: id,
          daysUsed: days[id]!.length,
          share: shareOf(grams[id]!),
        ),
      if (rest.isNotEmpty)
        StrainShare(
          strainId: null,
          daysUsed: {for (final id in rest) ...days[id]!}.length,
          share: shareOf(rest.fold(0, (sum, id) => sum + grams[id]!)),
        ),
    ],
    strainCount: ranked.length,
  );
}

// ---------------------------------------------------------------------------
// Spacing
// ---------------------------------------------------------------------------

/// How far apart doses usually sit, counting only pairs inside the same
/// calendar day. Null when no day in the range holds two doses.
///
/// The naive version — every consecutive pair across the whole range — folds
/// the overnight break into the average and converges on `24h / dosesPerDay`
/// regardless of how the day is actually shaped. That number looks like a
/// spacing measurement and is really just the dose count in disguise. Same-day
/// pairs measure the thing the name promises.
Duration? typicalDoseGap(List<Dosage> dosages, DateTimeRange range) {
  final byDay = <DateTime, List<DateTime>>{};
  for (final dose in dosages) {
    if (!inRangeInclusive(dose.timestamp, range.start, range.end)) continue;
    (byDay[startOfDay(dose.timestamp)] ??= []).add(dose.timestamp);
  }

  // Each day contributes its own median, and the answer is the median of
  // those. Pooling every gap instead would let a six-dose day outvote a
  // two-dose day five to one, so the figure would drift toward whatever the
  // busiest days looked like rather than the typical day.
  final dailyMedians = <double>[];
  for (final times in byDay.values) {
    if (times.length < 2) continue;
    times.sort();
    dailyMedians.add(
      _median([
        for (var i = 1; i < times.length; i++)
          times[i].difference(times[i - 1]).inSeconds.toDouble(),
      ]),
    );
  }
  if (dailyMedians.isEmpty) return null;
  return Duration(seconds: _median(dailyMedians).round());
}

double _median(List<double> values) {
  final sorted = List<double>.from(values)..sort();
  final middle = sorted.length ~/ 2;
  if (sorted.length.isOdd) return sorted[middle];
  return (sorted[middle - 1] + sorted[middle]) / 2;
}

double _percentile(List<double> sorted, double fraction) {
  if (sorted.length == 1) return sorted.single;
  final position = (sorted.length - 1) * fraction;
  final lower = position.floor();
  final upper = position.ceil();
  if (lower == upper) return sorted[lower];
  final weight = position - lower;
  return sorted[lower] + (sorted[upper] - sorted[lower]) * weight;
}
