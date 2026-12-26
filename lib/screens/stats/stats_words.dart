import 'package:intl/intl.dart';

import '../../domain/date_utils.dart';
import '../../domain/habit_service.dart';
import 'stats_common.dart';

/// Every sentence on the Stats page. They state what the log holds and stop:
/// no verdict, no advice, and the same words for a rise as for a fall.

const _numbers = [
  'no', 'one', 'two', 'three', 'four', 'five', 'six', //
  'seven', 'eight', 'nine', 'ten', 'eleven', 'twelve',
];

String countWord(int n) => n < _numbers.length ? _numbers[n] : '$n';

String capitalised(String text) =>
    text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

/// "Four doses a day", "Three to four doses a day", "A dose every 3 days".
String levelPhrase(double dosesPerDay) {
  if (dosesPerDay <= 0) return 'No doses';
  if (dosesPerDay < 0.75) {
    if (dosesPerDay > 0.58) return 'Two doses every 3 days';
    final every = (1 / dosesPerDay).round();
    return every == 2 ? 'A dose every other day' : 'A dose every $every days';
  }
  final near = dosesPerDay.round();
  if ((dosesPerDay - near).abs() <= 0.25) {
    return '${capitalised(countWord(near))} dose${near == 1 ? '' : 's'} a day';
  }
  final low = dosesPerDay.floor();
  return '${capitalised(countWord(low))} to ${countWord(low + 1)} doses a day';
}

/// "late January", with the year once it is no longer the obvious one. A
/// change is only ever known to within a few weeks, so it never gets a date.
String aboutWhen(DateTime day, DateTime now) {
  final third = day.day <= 10 ? 'early' : (day.day <= 20 ? 'mid' : 'late');
  return '$third${third == 'mid' ? '-' : ' '}${_month(day, now)}';
}

String _month(DateTime day, DateTime now) => daysBetween(day, now) > 330
    ? DateFormat('MMMM yyyy').format(day)
    : DateFormat('MMMM').format(day);

/// The page's first sentence and the line under it.
({String title, String? detail}) levelWords(HabitReading reading) {
  final now = reading.now;
  final level = reading.current;
  final silent = reading.silentSince;
  if (silent != null) {
    return (
      title: 'Nothing logged since ${DateFormat('d MMMM').format(silent)}',
      detail: reading.settled && level != null
          ? '${levelPhrase(level.dosesPerDay)} before that.'
          : null,
    );
  }
  if (!reading.settled || level == null) {
    final n = reading.daysSinceResumed;
    final days = '${countWord(n)} day${n == 1 ? '' : 's'}';
    final back = reading.breaks.any(
      (b) => daysBetween(b.first, b.last) + 1 >= minChapterDays,
    );
    return (
      title: n == 0
          ? (back ? 'Back today' : 'Day one')
          : (back ? 'Back for $days' : '${capitalised(days)} in'),
      detail: 'Two weeks of logging shows what an ordinary day is for you.',
    );
  }

  final since = level.afterBreak
      ? ',\nsince logging resumed in ${_month(level.start, now)}'
      : reading.chapters.length > 1
          ? ',\nsince ${aboutWhen(level.start, now)}'
          : '';
  final change = reading.doseSizeChange;
  // Two figures that print alike are no change to a reader.
  final sizeChange = change != null &&
          formatAmount(change.now) != formatAmount(change.before)
      ? change
      : null;
  // With the count unchanged, the size is the news.
  final smaller = since.isEmpty && sizeChange != null
      ? (sizeChange.now < sizeChange.before
          ? ',\nsmaller than before'
          : ',\nbigger than before')
      : '';
  final first = reading.days.first.day;
  return (
    title: '${levelPhrase(level.dosesPerDay)}$since$smaller',
    detail: [
      'Lately ${formatAmount(reading.recentGramsPerDay)} g a day, '
          '${formatAmount(reading.recentGramsPerDose)} g at a time.',
      if (sizeChange != null)
        'A dose was ${formatAmount(sizeChange.before)} g before.'
      else if (reading.chapters.length == 1)
        reading.daysSinceResumed < 2 * minChapterDays
            ? 'A lasting change takes about six weeks to show.'
            : 'No lasting change in doses a day since ${_month(first, now)}, '
                'when this log begins.',
    ].join(' '),
  );
}

/// "Two doses by 2:15 PM" and how that sits with ordinary days.
({String title, String detail}) todayWords(TodayPace pace) {
  final time = DateFormat('h:mm a').format(pace.now);
  final count = pace.count;
  final typical = pace.typical;
  final title = count == 0
      ? 'Nothing yet at $time'
      : '${capitalised(countWord(count))} dose${count == 1 ? '' : 's'} '
          'by $time';
  final (low, high) = (pace.usualFrom, pace.usualTo);
  String some(int n) => n == 0 ? 'none' : countWord(n);
  final usual = low == high
      ? some(low)
      : '${some(low)} ${high - low == 1 ? 'or' : 'to'} ${some(high)}';
  final company = pace.sameDays == 0
      ? 'none of ${pace.baselineDays} earlier days'
      : '${pace.sameDays} of ${pace.baselineDays} earlier days';
  final detail = switch (pace.pace) {
    Pace.ahead => 'More than usual: by now it is usually $usual.',
    Pace.behind => 'Fewer than usual: by now it is usually $usual.',
    Pace.usual when count == typical => 'The same as on $company.',
    Pace.usual => 'By now it is usually $usual; $company '
        '${pace.sameDays == 1 ? 'was' : 'were'} like today.',
  };
  return (title: title, detail: detail);
}

/// "Four doses on 17 of the last 28 days". With a break among them they are
/// not the last days on the calendar, and the title does not say so.
String ordinaryTitle(OrdinaryDay ordinary, {required bool unbroken}) {
  final mode = ordinary.mode;
  final doses = switch (mode) {
    0 => 'Nothing',
    1 => 'One dose',
    _ => '${capitalised(countWord(mode))} doses',
  };
  final n = ordinary.recent.length;
  return '$doses on ${ordinary.daysWith(mode)} of '
      '${unbroken ? 'the last ' : ''}$n days';
}

/// "The change is mostly in the evening".
String changeTitle(LevelChange change) => switch (change.carrier) {
      DayPart.night => 'The difference is mostly at night',
      DayPart.morning => 'The difference is mostly in the morning',
      DayPart.afternoon => 'The difference is mostly in the afternoon',
      DayPart.evening => 'The difference is mostly in the evening',
      null => 'The difference is spread over the day',
    };

String dayPartName(DayPart part) => switch (part) {
      DayPart.night => 'Night',
      DayPart.morning => 'Morning',
      DayPart.afternoon => 'Afternoon',
      DayPart.evening => 'Evening',
    };

/// A change by part of the day in tenths, to print. Each side adds up to its
/// total's own tenths, and no part is printed moving the way it did not:
/// rounded on its own, 1.25 before and 1.24 now could read 1.2 and 1.3.
({List<int> before, List<int> now}) tenthsOfChange(
  List<double> before,
  List<double> now,
) {
  // Every way to round the values up or down that keeps their total. The hair
  // added decides halves by their value, not by how the sum came out.
  List<List<int>> roundings(List<double> values) {
    final target = (values.fold(0.0, (a, b) => a + b) * 10 + 1e-9).round();
    var partial = [<int>[]];
    for (final value in values) {
      final low = (value * 10).floor();
      partial = [
        for (final head in partial) ...[
          [...head, low],
          // An exact tenth, zero above all, stays what it is.
          if (value * 10 - low > 1e-9) [...head, low + 1],
        ],
      ];
    }
    return [
      for (final all in partial)
        if (all.fold(0, (a, b) => a + b) == target) all,
    ];
  }

  var best = (before: const <int>[], now: const <int>[]);
  var least = double.infinity;
  for (final a in roundings(before)) {
    for (final b in roundings(now)) {
      var cost = 0.0;
      for (var i = 0; i < before.length; i++) {
        final offBefore = a[i] - before[i] * 10;
        final offNow = b[i] - now[i] * 10;
        cost += offBefore * offBefore + offNow * offNow;
        final moved = now[i] - before[i];
        final shown = b[i] - a[i];
        if (moved.abs() < 1e-9 ? shown != 0 : shown * moved < 0) cost += 100;
      }
      if (cost < least) {
        least = cost;
        best = (before: a, now: b);
      }
    }
  }
  return best;
}

/// "About 10½ hours overnight, from around 9:45 PM to 8:15 AM."
String nightWords(NightStretch night) {
  final halves = (night.median.inMinutes / 30).round();
  final hours = '${halves ~/ 2}${halves.isOdd ? '½' : ''}';
  return 'About $hours hours overnight, last dose around '
      '${_clock(night.lastDose)} and first around ${_clock(night.firstDose)}.';
}

/// To the quarter hour: these are middles of a spread, not appointments.
String _clock(int minuteOfDay) {
  final quarter = (minuteOfDay / 15).round() * 15 % 1440;
  return DateFormat('h:mm a')
      .format(DateTime(2024, 1, 1, quarter ~/ 60, quarter % 60));
}

String strainsTitle(int strains, String? top, double topShare) {
  if (strains == 1 && top != null) return 'One strain, $top';
  final count = strains < 13 ? capitalised(countWord(strains)) : '$strains';
  return top != null && topShare >= 0.6
      ? '$count strains, mostly $top'
      : '$count strains';
}
