import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:kratom_tracker_plus/domain/date_utils.dart';
import 'package:kratom_tracker_plus/domain/habit_service.dart';
import 'package:kratom_tracker_plus/models/dosage.dart';

/// 2:00 pm, well clear of every boundary these tests move around.
final _now = DateTime(2026, 6, 15, 14);
var _id = 0;

Dosage _at(DateTime time, [double amount = 4]) => Dosage(
      id: '${_id++}',
      strainId: 's',
      amount: amount,
      timestamp: time,
    );

DateTime _day(int ago) => addDays(_now, -ago);

/// Doses at [hours] on the day [ago] days before today.
List<Dosage> _on(int ago, List<double> hours, {double amount = 4}) => [
      for (final h in hours)
        _at(
          _day(ago).copyWith(hour: h.floor(), minute: ((h % 1) * 60).round()),
          amount,
        ),
    ];

const _hours = {
  0: <double>[],
  1: <double>[8],
  2: <double>[8, 13],
  3: <double>[8, 13, 18],
  4: <double>[8, 13, 18, 22],
  5: <double>[8, 11, 13, 18, 22],
};

/// One day per entry of [counts], the last one yesterday.
List<Dosage> _log(List<int> counts, {double Function(int ago)? amount}) => [
      for (var i = 0; i < counts.length; i++)
        ..._on(
          counts.length - i,
          _hours[counts[i]]!,
          amount: amount?.call(counts.length - i) ?? 4,
        ),
    ];

List<int> _rep(int n, int count) => List.filled(n, count);

HabitReading _read(List<Dosage> doses, {DateTime? now}) =>
    HabitReading.of(doses, now: now ?? _now);

void main() {
  group('days', () {
    test('no doses, no reading', () {
      final r = _read(const []);
      expect(r.days, isEmpty);
      expect(r.current, isNull);
      expect(r.paceAt(_now), isNull);
      expect(r.ordinary, isNull);
      expect(r.night, isNull);
      expect(r.change, isNull);
      expect(r.doseSizeChange, isNull);
      expect(r.silentSince, isNull);
      expect(r.recentGramsPerDay, 0);
    });

    test('today alone is not a closed day', () {
      final r = _read(_on(0, [8, 9]));
      expect(r.days, isEmpty);
      expect(r.todayDoses, hasLength(2));
      expect(r.current, isNull);
    });

    test('today never moves a baseline, and the future is not counted', () {
      final log = _log(_rep(30, 3));
      final before = _read(log);
      final after = _read([
        ...log,
        ..._on(0, [7, 8, 9, 10, 11, 12]),
        _at(_now.add(const Duration(hours: 2))),
        _at(_now.add(const Duration(days: 400))),
      ]);
      expect(after.paceAt(_now)!.count, 6);
      expect(after.current!.dosesPerDay, before.current!.dosesPerDay);
      expect(after.recentGramsPerDay, before.recentGramsPerDay);
      expect(after.ordinary!.recent, before.ordinary!.recent);
      expect(after.days, hasLength(30));
    });

    test('order of the log does not matter and UTC is read locally', () {
      final log = _log(_rep(30, 3));
      final shuffled = [
        for (final d in log) d.copyWith(timestamp: d.timestamp.toUtc()),
      ]..shuffle(math.Random(1));
      final r = _read(shuffled);
      expect(r.current!.byPart, _read(log).current!.byPart);
      expect(r.paceAt(_now)!.typical, 2);
    });
  });

  group('breaks', () {
    test('one or two empty days are zeros, three are a break', () {
      for (final (gap, mean, breaks) in [
        (1, 60 / 21, 0),
        (2, 60 / 22, 0),
        (3, 3.0, 1),
      ]) {
        final r = _read(_log([..._rep(10, 3), ..._rep(gap, 0), ..._rep(10, 3)]));
        expect(r.current!.dosesPerDay, closeTo(mean, 1e-9), reason: '$gap');
        expect(r.breaks, hasLength(breaks), reason: '$gap');
      }
    });

    test('a break is given by its first and last empty day', () {
      final r = _read(_log([..._rep(10, 3), ..._rep(4, 0), ..._rep(10, 3)]));
      expect(r.breaks.single.first, startOfDay(_day(14)));
      expect(r.breaks.single.last, startOfDay(_day(11)));
      expect(r.recentIsUnbroken, isFalse);
    });

    test('a log gone quiet says since when, and compares nothing', () {
      final r = _read(_log([..._rep(30, 3), ..._rep(3, 0)]));
      expect(r.silentSince, startOfDay(_day(4)));
      expect(r.paceAt(_now), isNull);
      expect(r.current!.dosesPerDay, 3);
      expect(_read(_log([..._rep(30, 3), 0, 0])).silentSince, isNull);
    });

    test('a dose today ends the silence', () {
      final r = _read([..._log([..._rep(30, 3), ..._rep(3, 0)]), ..._on(0, [9])]);
      expect(r.silentSince, isNull);
      expect(r.paceAt(_now), isNotNull);
    });

    test('a change across a long break is dated to when logging resumed', () {
      final r = _read(_log([..._rep(40, 3), ..._rep(60, 0), ..._rep(40, 4)]));
      expect(r.chapters, hasLength(2));
      expect(r.current!.afterLongBreak, isTrue);
      expect(r.current!.start, startOfDay(_day(40)));
      expect(r.change, isNull);
    });

    test('a change found beside a short break is dated to the break', () {
      // Two days at the old level after it could be chance.
      final r = _read(
        _log([..._rep(60, 3), ..._rep(7, 0), ..._rep(2, 3), ..._rep(60, 4)]),
      );
      expect(r.chapters, hasLength(2));
      expect(r.current!.afterBreak, isTrue);
      expect(r.current!.afterLongBreak, isFalse);
      expect(r.current!.start, startOfDay(_day(62)));
      expect(r.change, isNotNull);
    });

    test('unless the days since the break say it came later', () {
      final r = _read(
        _log([..._rep(60, 2), ..._rep(7, 0), ..._rep(5, 2), ..._rep(60, 4)]),
      );
      expect(r.chapters, hasLength(2));
      expect(r.current!.afterBreak, isFalse);
      expect(r.current!.start, startOfDay(_day(60)));
    });

    test('back today after a long silence starts over', () {
      final r = _read([..._log([..._rep(40, 3), ..._rep(30, 0)]), ..._on(0, [9])]);
      expect(r.settled, isFalse);
      expect(r.daysSinceResumed, 0);
      expect(r.paceAt(_now), isNull);
      expect(r.recent, isEmpty);
    });
  });

  group('a break near a change', () {
    test('does not take a change the days beside it already date', () {
      final log = [3, ..._rep(20, 2), ..._rep(20, 4), 0, 0, 0, ..._rep(3, 3)];
      final r = _read(_log(log));
      for (final chapter in r.chapters) {
        expect(chapter.days.length, greaterThan(7));
      }
      expect(r.current!.start, startOfDay(_day(26)));
      expect(r.change!.total, greaterThan(minLevelStep));
    });

    test('with too few days since, says nothing yet', () {
      final log = [..._rep(60, 2), ..._rep(5, 0), ..._rep(12, 4)];
      expect(_read(_log(log)).chapters, hasLength(1));
      final later = [..._rep(60, 2), ..._rep(5, 0), ..._rep(21, 4)];
      final r = _read(_log(later));
      expect(r.current!.start, startOfDay(_day(21)));
      expect(r.current!.afterBreak, isTrue);
    });

    test('too few days before it are not a level', () {
      // One heavy day, a break, then a real rise three weeks later.
      final log = [5, 0, 0, 0, ..._rep(20, 2), ..._rep(21, 3)];
      final r = _read(_log(log));
      expect(r.chapters, hasLength(2));
      expect(r.current!.start, startOfDay(_day(21)));
      expect(r.change!.total, greaterThan(0));

      // The heavy days alone do not make the rest a fall.
      final flat = [..._rep(3, 5), 0, 0, 0, ..._rep(60, 2)];
      expect(_read(_log(flat)).chapters, hasLength(1));
    });

    test('never turns a later rise into a fall', () {
      final log = [
        ..._rep(12, 5), 0, 0, 0, ..._rep(30, 1), ..._rep(21, 2), //
      ];
      final r = _read(_log(log));
      expect(r.previous!.dosesPerDay, 1);
      expect(r.current!.dosesPerDay, 2);
    });

    test('a change just before it is not swallowed by the next one', () {
      // Up beside a break, then down: the fall must not read as a rise.
      final log = [
        ..._rep(60, 2), ..._rep(10, 4), 0, 0, 0, //
        ..._rep(12, 4), ..._rep(30, 3),
      ];
      final r = _read(_log(log));
      expect(r.previous!.dosesPerDay, 4);
      expect(r.current!.dosesPerDay, 3);
    });

    test('with two breaks close by, the one the days point to counts', () {
      final log = [
        ..._rep(30, 5), 0, 0, 0, ..._rep(4, 3), 0, 0, 0, ..._rep(45, 3), //
      ];
      final r = _read(_log(log));
      expect(r.current!.start, startOfDay(_day(52)));
      expect(r.previous!.dosesPerDay, 5);
    });

    test('a break never flips the change it takes', () {
      final log = [
        ..._rep(21, 3), ..._rep(20, 5), 0, 0, 0, 5, ..._rep(20, 3), //
      ];
      final r = _read(_log(log));
      expect(
        r.current!.dosesPerDay,
        greaterThan(r.previous!.dosesPerDay),
      );
    });

    test('a fall held back does not undo the rise before it', () {
      final log = [
        ..._rep(21, 3), ..._rep(22, 4), 0, 0, 0, ..._rep(20, 1), //
      ];
      final r = _read(_log(log));
      expect(r.chapters[0].dosesPerDay, 3);
      expect(r.chapters[1].dosesPerDay, greaterThan(3));
    });

    test('whatever the log, breaks move changes but never turn them', () {
      final random = math.Random(3);
      for (var n = 0; n < 1000; n++) {
        final log = <int>[];
        while (log.length < 160) {
          final level = 1 + random.nextInt(4);
          for (var d = 3 + random.nextInt(45); d > 0; d--) {
            log.add((level + random.nextInt(3) - 1).clamp(1, 5));
          }
          if (random.nextBool()) log.addAll(_rep(3 + random.nextInt(8), 0));
        }
        final chapters = _read(_log(log)).chapters;

        // The same days with the breaks closed up, and where they were.
        final counts = <int>[];
        final seams = <int>{};
        for (final count in log) {
          count > 0 ? counts.add(count) : seams.add(counts.length);
        }
        final found = [...levelStarts(counts), counts.length];
        double level(int i) {
          final days = counts.sublist(found[i], found[i + 1]);
          return days.reduce((a, b) => a + b) / days.length;
        }

        // Only the newest change can be held back.
        expect(
          chapters.length,
          inInclusiveRange(math.max(1, found.length - 2), found.length - 1),
          reason: '$log',
        );
        var start = 0;
        for (var i = 0; chapters.length > 1 && i < chapters.length; i++) {
          final length = chapters[i].days.length;
          expect(length, greaterThanOrEqualTo(minChapterDays), reason: '$log');
          if (i > 0) {
            expect(
              start == found[i] ||
                  seams.contains(start) &&
                      (start - found[i]).abs() < minChapterDays,
              isTrue,
              reason: '$log',
            );
            final step = chapters[i].dosesPerDay - chapters[i - 1].dosesPerDay;
            expect(
              step * (level(i) - level(i - 1)).sign,
              greaterThanOrEqualTo(minLevelStep - 1e-9),
              reason: '$log',
            );
          }
          start += length;
        }
      }
    });

    test('a moved change leaves the next one its size', () {
      final log = [
        ..._rep(80, 3), 0, 0, 0,
        for (var i = 0; i < 3; i++) ...[4, 3, 4, 3, 3],
        4, 3, 4, 3, ..._rep(52, 4),
        for (var i = 0; i < 20; i++) ...[3, 4, 3, 4, 4], //
      ];
      final r = _read(_log(log));
      for (var i = 1; i < r.chapters.length; i++) {
        final step = r.chapters[i].dosesPerDay - r.chapters[i - 1].dosesPerDay;
        expect(step.abs(), greaterThanOrEqualTo(minLevelStep - 1e-9));
      }
    });

    test('back today after a long silence leaves old changes alone', () {
      final r = _read([
        ..._log([..._rep(21, 2), ..._rep(21, 4), ..._rep(21, 0)]),
        ..._on(0, [9]),
      ]);
      expect(r.daysSinceResumed, 0);
      expect(r.change, isNull);
      expect(r.doseSizeChange, isNull);
    });
  });

  group('levels', () {
    test('a flat log is one level, however short or long', () {
      for (final n in [1, 20, 21, 41, 42, 200]) {
        expect(levelStarts(_rep(n, 4)), [0], reason: '$n');
      }
    });

    test('a step is found where it happened, up or down alike', () {
      expect(levelStarts([..._rep(60, 3), ..._rep(60, 4)]), [0, 60]);
      expect(levelStarts([..._rep(60, 4), ..._rep(60, 3)]), [0, 60]);
    });

    test('a level needs three weeks', () {
      expect(levelStarts([..._rep(60, 2), ..._rep(20, 5)]).length, 1 + 1);
      expect(levelStarts([..._rep(60, 2), ..._rep(20, 5)]).last, lessThan(60));
      expect(levelStarts([..._rep(20, 2), ..._rep(21, 5)]), [0]);
    });

    test('steps under 0.4 a day are the same level', () {
      List<int> mix(int days, int extraPerTen) =>
          [for (var i = 0; i < days; i++) i % 10 < extraPerTen ? 4 : 3];
      expect(levelStarts([...mix(200, 0), ...mix(200, 3)]), [0]);
      expect(levelStarts([...mix(200, 0), ...mix(200, 4)]), hasLength(2));
    });

    test('noise around a constant level seldom makes a level', () {
      var wrong = 0;
      for (var seed = 0; seed < 100; seed++) {
        final random = math.Random(seed);
        var drift = 0.0;
        final counts = [
          for (var i = 0; i < 365; i++)
            () {
              // Neighbouring days correlate at about 0.3, as real ones do.
              drift = 0.6 * drift + (random.nextDouble() - 0.5) * 1.6;
              return (3.5 + drift + (random.nextDouble() - 0.5) * 2)
                  .round()
                  .clamp(0, 8);
            }(),
        ];
        if (levelStarts(counts).length > 1) wrong++;
      }
      expect(wrong, lessThanOrEqualTo(8));
    });

    test('the parts of the day add up to the change', () {
      final r = _read(_log([..._rep(60, 3), ..._rep(60, 4)]));
      final change = r.change!;
      expect(change.total, closeTo(1, 1e-9));
      expect(
        change.total,
        closeTo(r.current!.dosesPerDay - r.previous!.dosesPerDay, 1e-9),
      );
      expect(change.now, [0, 1, 1, 2]);
      expect(change.carrier, DayPart.evening);
    });

    test('a fall names its part too, and an even spread names none', () {
      expect(
        _read(_log([..._rep(60, 4), ..._rep(60, 3)])).change!.carrier,
        DayPart.evening,
      );
      final spread = LevelChange(
        before: const [0, 1, 1, 1],
        now: const [0, 1.3, 1.35, 1.35],
        start: _now,
      );
      expect(spread.carrier, isNull);
    });

    test('exactly half of the change is not most of it', () {
      final change = LevelChange(
        before: const [0, 1.2, 0, 1.8],
        now: const [0, 1.7, 0, 2.3],
        start: _day(60),
      );
      expect(change.carrier, isNull);
    });

    test('a part that moved less than the others is not named', () {
      final r = _read([
        for (var ago = 42; ago > 21; ago--) ..._on(ago, [13, 18, 22]),
        for (var ago = 21; ago > 0; ago--) ..._on(ago, [8, 12, 14, 16]),
      ]);
      expect(r.change!.total, closeTo(1, 1e-9));
      expect(r.change!.carrier, isNull);
    });

    test('day parts turn at 6, 12 and 18', () {
      DayPart at(int h, int m) => DayPart.of(DateTime(2026, 1, 1, h, m));
      expect(at(0, 0), DayPart.night);
      expect(at(5, 59), DayPart.night);
      expect(at(6, 0), DayPart.morning);
      expect(at(12, 0), DayPart.afternoon);
      expect(at(18, 0), DayPart.evening);
      expect(at(23, 59), DayPart.evening);
    });
  });

  group('dose size', () {
    test('a taper by the scale shows while the count holds', () {
      final r = _read(
        _log(_rep(90, 4), amount: (ago) => ago <= 28 ? 3.5 : 4),
      );
      expect(r.chapters, hasLength(1));
      expect(r.doseSizeChange!.now, closeTo(3.5, 1e-9));
      expect(r.doseSizeChange!.before, closeTo(4, 1e-9));
    });

    test('one smaller dose a day is enough', () {
      final r = _read([
        for (var ago = 1; ago <= 90; ago++) ...[
          ..._on(ago, [8, 13, 18]),
          ..._on(ago, [22], amount: ago <= 28 ? 2 : 4),
        ],
      ]);
      expect(r.doseSizeChange!.now, closeTo(3.5, 1e-9));
    });

    test('under seven percent is not worth a sentence', () {
      expect(
        _read(_log(_rep(90, 4), amount: (ago) => ago <= 28 ? 9.4 : 10))
            .doseSizeChange,
        isNull,
      );
      expect(
        _read(_log(_rep(90, 4), amount: (ago) => ago <= 28 ? 9.2 : 10))
            .doseSizeChange,
        isNotNull,
      );
    });

    test('needs something earlier to compare with', () {
      expect(_read(_log(_rep(41, 4))).doseSizeChange, isNull);
    });
  });

  test('lately never reaches back past the latest change', () {
    // Count and size change together, three weeks ago.
    final r = _read(
      _log(
        [..._rep(21, 4), ..._rep(21, 2)],
        amount: (ago) => ago > 28 ? 2.5 : (ago > 21 ? 7 : 3),
      ),
    );
    expect(r.current!.start, startOfDay(_day(21)));
    expect(r.recentGramsPerDay, closeTo(6, 1e-9));
    expect(r.recentGramsPerDose, closeTo(3, 1e-9));
    expect(r.doseSizeChange!.now, r.recentGramsPerDose);
    expect(r.doseSizeChange!.before, closeTo(4, 1e-9));
  });

  group('today', () {
    final month = _log(_rep(28, 4));

    test('counts against the same time of day, not the whole day', () {
      final p = _read([...month, ..._on(0, [8, 13])]).paceAt(_now)!;
      expect(p.typical, 2);
      expect(p.sameDays, 28);
      expect(p.baselineDays, 28);
      expect(p.pace, Pace.usual);
    });

    test('ahead and behind both need the slack half hour', () {
      expect(_read([...month, ..._on(0, [8, 9, 13])]).paceAt(_now)!.pace, Pace.ahead);
      expect(_read([...month, ..._on(0, [8])]).paceAt(_now)!.pace, Pace.behind);
      // 13:20: the 1 pm dose is merely twenty minutes late.
      final late = _now.copyWith(hour: 13, minute: 20);
      expect(
        _read([...month, ..._on(0, [8])]).paceAt(late)!.pace,
        Pace.usual,
      );
      // 12:40: and here twenty minutes early.
      final early = _now.copyWith(hour: 12, minute: 40);
      expect(
        _read([...month, ..._on(0, [8, 12.5])]).paceAt(early)!.pace,
        Pace.usual,
      );
    });

    test('more than one day in five is ordinary company', () {
      HabitReading withBusy(int busy) => _read([
            ..._log([..._rep(20 - busy, 3), ..._rep(busy, 5)]),
            ..._on(0, [8, 10, 13]),
          ]);
      expect(withBusy(4).paceAt(_now)!.pace, Pace.ahead);
      expect(withBusy(5).paceAt(_now)!.pace, Pace.usual);
    });

    test('a clock set back does not unlog a dose', () {
      // The hour that happens twice, wherever these tests run.
      final hours = [
        for (var h = 0; h < 366 * 24; h++)
          DateTime.utc(2026).add(Duration(hours: h)),
      ];
      final twice = hours
          .where(
            (t) =>
                t.toLocal().hour ==
                t.add(const Duration(hours: 1)).toLocal().hour,
          )
          .firstOrNull;
      if (twice == null) return markTestSkipped('no clock change here');
      final dose = twice.add(const Duration(minutes: 50));
      final now = twice.add(const Duration(minutes: 70)).toLocal();
      final r = _read(
        [
          for (var ago = 1; ago < 20; ago++)
            _at(addDays(now, -ago).copyWith(hour: 9)),
          _at(dose),
        ],
        now: now,
      );
      expect(r.paceAt(now)!.count, 1);
    });

    test('usual is the middle half of the days, not one of them', () {
      final log = _log([..._rep(13, 1), ..._rep(1, 2), ..._rep(14, 3)]);
      final pace = _read(log).paceAt(_day(0).copyWith(hour: 19))!;
      expect((pace.usualFrom, pace.usualTo), (1, 3));
    });

    test('nothing yet is never behind', () {
      final p = _read(month).paceAt(_now)!;
      expect(p.count, 0);
      expect(p.typical, 2);
      expect(p.pace, Pace.usual);
    });

    test('a dose just after midnight is last night, not a head start', () {
      final early = _now.copyWith(hour: 7);
      expect(
        _read([...month, ..._on(0, [0.25])]).paceAt(early)!.pace,
        Pace.usual,
      );
    });

    test('stops at midnight, when today is another day', () {
      final r = _read([..._log(_rep(30, 3)), ..._on(0, [9])]);
      expect(r.paceAt(_day(0).copyWith(hour: 23, minute: 59)), isNotNull);
      expect(r.paceAt(startOfDay(_day(-1))), isNull);
    });

    test('needs two weeks', () {
      expect(_read(_log(_rep(13, 4))).paceAt(_now), isNull);
      expect(_read(_log(_rep(14, 4))).paceAt(_now), isNotNull);
    });
  });

  group('ordinary day', () {
    test('counts days, this month and the one before', () {
      final o =
          _read(_log([..._rep(28, 3), ..._rep(10, 3), ..._rep(18, 4)])).ordinary!;
      expect(o.recent, hasLength(28));
      expect(o.earlier, hasLength(28));
      expect(o.mode, 4);
      expect(o.daysWith(4), 18);
      expect(o.daysWith(3), 10);
      expect(o.earlierDaysWith(3), 28);
    });

    test('every other day shows both kinds of day', () {
      final o =
          _read(_log([for (var i = 0; i < 28; i++) i.isEven ? 4 : 0])).ordinary!;
      expect(o.daysWith(4), 14);
      expect(o.daysWith(0), 14);
    });

    test('a short past is left out rather than scaled up', () {
      expect(_read(_log(_rep(55, 3))).ordinary!.earlier, isEmpty);
      expect(_read(_log(_rep(56, 3))).ordinary!.earlier, hasLength(28));
    });
  });

  group('night', () {
    test('runs from the last dose to the first', () {
      final n = _read(_log(_rep(28, 4))).night!;
      expect(n.median, const Duration(hours: 10));
      expect(n.lastDose, 22 * 60);
      expect(n.firstDose, 8 * 60);
    });

    test('a dose past midnight still ends the evening', () {
      final r = _read([
        for (var ago = 1; ago <= 30; ago++) ..._on(ago, [0.5, 9, 14, 20]),
      ]);
      expect(r.night!.median, const Duration(hours: 8, minutes: 30));
      expect(r.night!.lastDose, 30);
      expect(r.night!.firstDose, 9 * 60);
    });

    test('a skipped day is not a long night', () {
      expect(
        _read(_log([for (var i = 0; i < 28; i++) i.isEven ? 4 : 0])).night,
        isNull,
      );
    });
  });
}
