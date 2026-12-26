import 'package:flutter_test/flutter_test.dart';
import 'package:kratom_tracker_plus/domain/date_utils.dart';
import 'package:kratom_tracker_plus/domain/habit_service.dart';
import 'package:kratom_tracker_plus/models/dosage.dart';

Dosage _dose(DateTime at, double amount) => Dosage(
  id: at.toIso8601String(),
  strainId: 's1',
  timestamp: at,
  amount: amount,
);

void main() {
  group('calendar-day arithmetic', () {
    test('addDays lands on the same wall-clock midnight', () {
      final start = DateTime(2026, 3, 28);
      for (var n = 0; n < 400; n++) {
        final day = addDays(start, n);
        expect(day.hour, 0, reason: 'day $n drifted off midnight');
        expect(day.minute, 0);
      }
    });

    test('daysBetween is exact and antisymmetric', () {
      final a = DateTime(2026, 3, 28);
      for (var n = -400; n <= 400; n++) {
        expect(daysBetween(a, addDays(a, n)), n);
        expect(daysBetween(addDays(a, n), a), -n);
      }
    });

    test('startOfDay reads a UTC stamp as its local day', () {
      final utc = DateTime.utc(2026, 3, 1, 23, 30);
      expect(startOfDay(utc), startOfDay(utc.toLocal()));
      expect(startOfDay(utc).isUtc, isFalse);
    });

    // The precise shape of the original bug: the upper bound was
    // `startOfDay(end) + Duration(days: 1)`, i.e. 24 elapsed hours. On a
    // 25-hour fall-back day that lands an hour *early* and drops late doses;
    // on a 23-hour spring-forward day it reaches into the next day.
    // These assertions hold in any zone but only bite in one with DST —
    // running the suite under TZ=UTC will pass them either way.
    test('a day ends at the next local midnight, not 24 hours later', () {
      final days = [
        DateTime(2026, 3, 29), // Europe/London: 23 hours
        DateTime(2026, 10, 25), // Europe/London: 25 hours
        DateTime(2026, 7, 1), // ordinary 24 hours
      ];
      for (final day in days) {
        final next = addDays(day, 1);
        expect(next.hour, 0, reason: '$day + 1 must be a local midnight');

        final lastMoment = next.subtract(const Duration(minutes: 1));
        expect(
          inRangeInclusive(lastMoment, day, day),
          isTrue,
          reason: 'a dose at $lastMoment belongs to $day',
        );
        expect(
          inRangeInclusive(next, day, day),
          isFalse,
          reason: 'the next midnight belongs to the next day',
        );
      }
    });

    test('lastNDays spans exactly n calendar days', () {
      for (final n in [1, 7, 30, 90, 365]) {
        final r = lastNDays(n, now: DateTime(2026, 10, 26, 13, 5));
        expect(daysBetween(r.start, r.end), n - 1);
      }
    });
  });

  // The crash this guards: ranges were measured in 24-hour steps while days
  // were calendar days, so over a clock change a dose could pass the range
  // check with no day to land in. No dose may be lost, and nothing may throw.
  group('every dose lands in its day across a clock change', () {
    void check(DateTime start, int days) {
      final doses = [
        for (var d = 0; d < days; d++)
          for (final hour in [0, 1, 2, 12, 22, 23])
            _dose(addDays(start, d).copyWith(hour: hour), hour + d / 10),
      ];
      final end = addDays(start, days - 1);
      final reading = HabitReading.of(doses, now: addDays(end, 1));

      expect(
        [for (final day in reading.days) day.day],
        [for (var d = 0; d < days; d++) addDays(start, d)],
      );
      for (final (d, day) in reading.days.indexed) {
        expect(day.count, 6);
        expect(day.grams, closeTo(60 + 6 * d / 10, 1e-9));
      }
      expect(
        doses.where((d) => inRangeInclusive(d.timestamp, start, end)),
        hasLength(days * 6),
      );
    }

    test('in spring', () => check(DateTime(2026, 3, 27), 6));
    test('in autumn', () => check(DateTime(2026, 10, 23), 5));
  });
}
