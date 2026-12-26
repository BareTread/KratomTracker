import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kratom_tracker_plus/domain/analytics_service.dart';
import 'package:kratom_tracker_plus/models/dosage.dart';

void main() {
  group('rotationSummary', () {
    final range = DateTimeRange(
      start: DateTime(2025, 2, 1),
      end: DateTime(2025, 2, 28),
    );

    List<Dosage> library(int strains) {
      return [
        for (var s = 0; s < strains; s++)
          _dose(
            'd$s',
            (strains - s).toDouble(),
            DateTime(2025, 2, 1 + (s % 20), 9),
            strainId: 'strain-$s',
          ),
      ];
    }

    test('keeps the top eight and folds the rest into one row', () {
      final summary = rotationSummary(library(12), range);

      expect(summary.strainCount, 12);
      expect(summary.rows, hasLength(9));
      expect(
        summary.rows.take(8).map((r) => r.strainId),
        [
          'strain-0',
          'strain-1',
          'strain-2',
          'strain-3',
          'strain-4',
          'strain-5',
          'strain-6',
          'strain-7',
        ],
      );
      expect(summary.rows.last.strainId, isNull);
      // 4 + 3 + 2 + 1 of 78 grams.
      expect(summary.rows.last.share, closeTo(10 / 78, 1e-9));
    });

    test('shares add up to the whole range', () {
      final summary = rotationSummary(library(12), range);
      final total = summary.rows.fold<double>(0, (sum, r) => sum + r.share);

      expect(total, closeTo(1.0, 1e-9));
    });

    test('eight or fewer strains have no tail row', () {
      final summary = rotationSummary(library(8), range);

      expect(summary.rows, hasLength(8));
      expect(summary.rows.last.strainId, 'strain-7');
    });

    test('counts distinct days per strain, and across the folded tail', () {
      final summary = rotationSummary(
        [
          _dose('a1', 2, DateTime(2025, 2, 1, 9), strainId: 'a'),
          _dose('a2', 2, DateTime(2025, 2, 1, 18), strainId: 'a'),
          _dose('a3', 2, DateTime(2025, 2, 2, 9), strainId: 'a'),
          _dose('b1', 1, DateTime(2025, 2, 3, 9), strainId: 'b'),
          _dose('c1', 1, DateTime(2025, 2, 3, 12), strainId: 'c'),
          _dose('c2', 1, DateTime(2025, 2, 4, 9), strainId: 'c'),
        ],
        range,
        topCount: 1,
      );

      expect(summary.rows.first.daysUsed, 2);
      // A day two folded strains share counts once.
      expect(summary.rows.last.daysUsed, 2);
    });

    test('doses outside the range are ignored', () {
      final summary = rotationSummary(
        [
          _dose('in', 5, DateTime(2025, 2, 10, 9), strainId: 'a'),
          _dose('out', 500, DateTime(2025, 1, 10, 9), strainId: 'b'),
        ],
        range,
      );

      expect(summary.strainCount, 1);
      expect(summary.rows.single.strainId, 'a');
      expect(summary.rows.single.share, 1);
    });

    test('no doses is an empty summary, not a crash', () {
      final summary = rotationSummary(const [], range);

      expect(summary.rows, isEmpty);
      expect(summary.strainCount, 0);
    });
  });

  group('typicalDoseGap', () {
    final range = DateTimeRange(
      start: DateTime(2025, 2, 1),
      end: DateTime(2025, 2, 2),
    );

    test('measures same-day gaps and ignores the overnight break', () {
      final doses = [
        _dose('1', 16, DateTime(2025, 2, 1, 8)),
        _dose('2', 16, DateTime(2025, 2, 1, 12)),
        _dose('3', 16, DateTime(2025, 2, 1, 18)),
        // Next morning: a 14h overnight gap that must not be counted.
        _dose('4', 16, DateTime(2025, 2, 2, 8)),
        _dose('5', 16, DateTime(2025, 2, 2, 13)),
      ];

      // Gaps are 4h, 6h (day one) and 5h (day two) — median 5h.
      expect(typicalDoseGap(doses, range), const Duration(hours: 5));
    });

    test('a busy day counts no more than a quiet one', () {
      final doses = [
        for (var hour = 8; hour <= 14; hour++)
          _dose('busy$hour', 2, DateTime(2025, 2, 1, hour)),
        _dose('q1', 2, DateTime(2025, 2, 2, 8)),
        _dose('q2', 2, DateTime(2025, 2, 2, 17)),
      ];

      // Six 1h gaps and one 9h gap: pooled they would say 1h.
      expect(typicalDoseGap(doses, range), const Duration(hours: 5));
    });

    test('a day with a single dose contributes no gap', () {
      final doses = [
        _dose('1', 16, DateTime(2025, 2, 1, 8)),
        _dose('2', 16, DateTime(2025, 2, 2, 9)),
      ];

      expect(typicalDoseGap(doses, range), isNull);
    });

    test('UTC timestamps are bucketed by the local day', () {
      // 23:30 and 00:30 local are different days, so they are not a pair.
      final a = DateTime(2025, 2, 1, 23, 30).toUtc();
      final b = DateTime(2025, 2, 2, 0, 30).toUtc();
      expect(a.isUtc, isTrue);

      expect(
        typicalDoseGap([_dose('1', 16, a), _dose('2', 16, b)], range),
        isNull,
      );
    });
  });
}

Dosage _dose(
  String id,
  double amount,
  DateTime timestamp, {
  String strainId = 'strain',
}) =>
    Dosage(
      id: id,
      strainId: strainId,
      amount: amount,
      timestamp: timestamp,
    );
