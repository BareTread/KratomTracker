import '../models/dosage.dart';
import '../models/strain.dart';
import 'date_utils.dart';

class StrainUsage {
  final Strain strain;
  final DateTime? lastUsed;

  /// Whole calendar days since the last dose, not elapsed 24h periods: a dose
  /// at 23:00 yesterday reads as 1, never as 0.
  final double daysSinceLastUse;
  final int doses30d;
  final double grams30d;
  final double avgDoseSize;

  const StrainUsage({
    required this.strain,
    required this.lastUsed,
    required this.daysSinceLastUse,
    required this.doses30d,
    required this.grams30d,
    required this.avgDoseSize,
  });
}

/// Ranks strains for the Add Dose picker by rotation rest.
///
/// Calendar days since last dose is the only primary key: a strain last taken
/// 5 days ago always ranks ahead of one taken 2 days ago, even if it carried
/// far more of the month. Never-used strains are treated as the most rested.
/// 30-day grams break ties only inside the same rest bucket, lighter first;
/// equal rest and equal volume fall back to strain code, then strain ID,
/// so the order is a total deterministic order.
/// Future timestamps clamp to "today" so corrupt clocks cannot invert the list.
List<StrainUsage> computeStrainUsage(
  List<Strain> strains,
  List<Dosage> dosages, {
  DateTime? now,
}) {
  final effectiveNow = now ?? DateTime.now();
  final range30d = lastNDays(30, now: effectiveNow);
  final usage = <StrainUsage>[];

  for (final strain in strains) {
    final strainDoses = dosages
        .where((dose) => dose.strainId == strain.id)
        .toList(growable: false);
    DateTime? lastUsed;
    for (final dose in strainDoses) {
      if (lastUsed == null || dose.timestamp.isAfter(lastUsed)) {
        lastUsed = dose.timestamp;
      }
    }

    final last30d = strainDoses
        .where(
          (dose) =>
              inRangeInclusive(dose.timestamp, range30d.start, range30d.end),
        )
        .toList(growable: false);

    final grams30d = _sum(last30d);
    usage.add(
      StrainUsage(
        strain: strain,
        lastUsed: lastUsed,
        // Calendar days, so an evening dose still reads as "yesterday" the
        // next morning instead of collapsing to "today". A future/corrupt
        // timestamp is treated as today rather than a negative rest.
        daysSinceLastUse: lastUsed == null
            ? 365.0
            : _nonNegativeDays(lastUsed, effectiveNow),
        doses30d: last30d.length,
        grams30d: grams30d,
        avgDoseSize: last30d.isEmpty ? 0 : grams30d / last30d.length,
      ),
    );
  }

  return usage
    ..sort((a, b) {
      final aNever = a.lastUsed == null;
      final bNever = b.lastUsed == null;
      if (aNever != bNever) return aNever ? -1 : 1;

      final byRest = b.daysSinceLastUse.compareTo(a.daysSinceLastUse);
      if (byRest != 0) return byRest;

      final byVolume = a.grams30d.compareTo(b.grams30d);
      if (byVolume != 0) return byVolume;

      final byCode = a.strain.code.compareTo(b.strain.code);
      if (byCode != 0) return byCode;

      return a.strain.id.compareTo(b.strain.id);
    });
}

double _sum(Iterable<Dosage> dosages) =>
    dosages.fold(0, (total, dosage) => total + dosage.amount);

double _nonNegativeDays(DateTime lastUsed, DateTime now) {
  final elapsed = daysBetween(lastUsed, now);
  return (elapsed < 0 ? 0 : elapsed).toDouble();
}
