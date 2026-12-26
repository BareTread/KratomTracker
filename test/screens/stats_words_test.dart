import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:kratom_tracker_plus/domain/date_utils.dart';
import 'package:kratom_tracker_plus/domain/habit_service.dart';
import 'package:kratom_tracker_plus/models/dosage.dart';
import 'package:kratom_tracker_plus/screens/stats/stats_words.dart';

final _now = DateTime(2026, 6, 15, 14, 15);

HabitReading _log(
  int Function(int ago) count, {
  int days = 120,
  double Function(int ago)? size,
}) =>
    HabitReading.of(
      [
        for (var ago = days; ago >= 0; ago--)
          for (var i = 0; i < count(ago); i++)
            Dosage(
              id: '$ago-$i',
              strainId: 's',
              amount: size?.call(ago) ?? 4,
              timestamp: addDays(_now, -ago).copyWith(hour: 8 + i * 3),
            ),
      ],
      now: _now,
    );

void main() {
  test('a level is said the way a person would', () {
    expect(levelPhrase(4.0), 'Four doses a day');
    expect(levelPhrase(4.2), 'Four doses a day');
    expect(levelPhrase(3.5), 'Three to four doses a day');
    expect(levelPhrase(1), 'One dose a day');
    expect(levelPhrase(0.8), 'One dose a day');
    expect(levelPhrase(10 / 14), 'Two doses every 3 days');
    expect(levelPhrase(0.6), 'Two doses every 3 days');
    expect(levelPhrase(0.5), 'A dose every other day');
    expect(levelPhrase(0.33), 'A dose every 3 days');
    expect(levelPhrase(14), '14 doses a day');
  });

  test('a change is dated about, never exactly', () {
    expect(aboutWhen(DateTime(2026, 3, 1), _now), 'early March');
    expect(aboutWhen(DateTime(2026, 3, 10), _now), 'early March');
    expect(aboutWhen(DateTime(2026, 3, 11), _now), 'mid-March');
    expect(aboutWhen(DateTime(2026, 3, 21), _now), 'late March');
    expect(aboutWhen(DateTime(2025, 3, 21), _now), 'late March 2025');
  });

  group('headline', () {
    test('a change across a break is dated to the return', () {
      final words = levelWords(_log((ago) => ago > 90 ? 3 : (ago > 50 ? 0 : 4)));
      expect(
        words.title,
        'Four doses a day,\nsince logging resumed in April',
      );
    });

    test('a taper by the scale is the headline when the count holds', () {
      final words = levelWords(
        _log((ago) => 4, size: (ago) => ago <= 28 ? 3 : 4),
      );
      expect(words.title, 'Four doses a day,\nsmaller than before');
      expect(words.detail, contains('A dose was 4 g before.'));
      expect(words.detail, isNot(contains('No lasting change')));
    });

    test('a size that prints the same has not changed', () {
      final words = levelWords(
        _log((ago) => 4, size: (ago) => ago <= 28 ? 0.54 : 0.5),
      );
      expect(words.title, 'Four doses a day');
      expect(words.detail, isNot(contains('before')));
    });

    test('silence is only silence', () {
      final words = levelWords(_log((ago) => ago < 6 ? 0 : 4));
      expect(words.title, 'Nothing logged since 9 June');
      expect(words.detail, 'Four doses a day before that.');
    });

    test('silence from another year names the year', () {
      expect(
        levelWords(_log((ago) => ago > 371 ? 3 : 0, days: 400)).title,
        'Nothing logged since 8 June 2025',
      );
    });

    test('the first days and the first days back', () {
      expect(levelWords(_log((_) => 3, days: 0)).title, 'Day one');
      expect(levelWords(_log((_) => 3, days: 1)).title, 'One day in');
      expect(
        levelWords(_log((ago) => ago > 60 || ago < 5 ? 3 : 0)).title,
        'Back for four days',
      );
      expect(
        levelWords(_log((ago) => ago > 60 || ago == 0 ? 3 : 0)).title,
        'Back today',
      );
    });
  });

  test('today is compared in days, never in advice', () {
    ({String title, String detail}) words(int today) =>
        todayWords(_log((ago) => ago == 0 ? today : 4).paceAt(_now)!);
    // Other days had three by 2:15 pm, at 8, 11 and 2.
    expect(words(3).title, 'Three doses by 2:15 PM');
    expect(words(3).detail, 'The same as on 28 of 28 earlier days.');
    expect(words(1).title, 'One dose by 2:15 PM');
    expect(words(1).detail, 'Fewer than usual: by now it is usually three.');
    expect(words(0).title, 'Nothing yet at 2:15 PM');
    expect(
      words(0).detail,
      'By now it is usually three; none of 28 earlier days were like today.',
    );
  });

  test('a split habit is given as a range', () {
    ({String title, String detail}) words(int low, int high, int today) =>
        todayWords(
          _log((ago) => ago == 0 ? today : (ago.isEven ? low : high))
              .paceAt(_now)!,
        );
    expect(words(1, 3, 2).detail, startsWith('By now it is usually one to three;'));
    expect(words(1, 2, 0).detail, startsWith('By now it is usually one or two;'));
  });

  group('the printed parts of a change', () {
    int whole(List<double> parts) =>
        (parts.reduce((a, b) => a + b) * 10 + 1e-9).round();

    void check(List<double> before, List<double> now) {
      final printed = tenthsOfChange(before, now);
      final reason = '$before -> $now printed $printed';
      expect(printed.before.reduce((a, b) => a + b), whole(before));
      expect(printed.now.reduce((a, b) => a + b), whole(now));
      for (var i = 0; i < before.length; i++) {
        expect((printed.before[i] - before[i] * 10).abs(), lessThan(1.001));
        expect((printed.now[i] - now[i] * 10).abs(), lessThan(1.001));
        if (before[i] == 0) expect(printed.before[i], 0);
        if (now[i] == 0) expect(printed.now[i], 0);
        final moved = now[i] - before[i];
        final shown = printed.now[i] - printed.before[i];
        expect(
          moved.abs() < 1e-9 ? shown == 0 : shown * moved >= 0,
          isTrue,
          reason: reason,
        );
      }
    }

    test('add up to the printed whole', () {
      check([0.25, 0.25, 0.25, 0.25], [0.0, 1.14, 1.14, 1.14]);
      check([0.0, 0.0, 0.0, 0.0], [0.04, 1.36, 1.46, 1.31]);
      // 2.35 in all, which is 23.499999999999996 tenths to the machine.
      check([0, 1.2, 1.15, 0], [0, 1.2, 1.15, 1]);
    });

    test('never move the other way', () {
      check([0, 1.25, 0.78, 0.97], [0, 1.24, 1.23, 1.53]);
      check([0, 1.25, 0.78, 0.97], [0, 1.25, 1.23, 1.53]);
      final random = math.Random(5);
      for (var n = 0; n < 5000; n++) {
        List<double> parts() =>
            [for (var i = 0; i < 4; i++) random.nextInt(150) / 100];
        final before = parts();
        final now = [
          for (final v in before)
            random.nextBool() ? v : math.max(0.0, v + parts().first - 0.5),
        ];
        // A change is only ever shown from this step up.
        final step = now.reduce((a, b) => a + b) - before.reduce((a, b) => a + b);
        if (step.abs() < 0.4) continue;
        check(before, now);
      }
    });
  });
}
