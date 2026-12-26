import 'dart:math' as math;

import '../models/dosage.dart';
import 'date_utils.dart';

/// What the Stats page is for: showing a person their own ordinary, so a slow
/// drift away from it is visible, and saying nothing the log cannot support.
///
/// The rules every reading here keeps:
///
///   * Today is unfinished, so it never enters a baseline. It is only ever
///     compared with one, at the same time of day ([TodayPace]).
///   * A day without doses is "nothing logged". The log cannot tell a day off
///     from a day the phone stayed in a drawer, so no reading calls it rest.
///   * [breakDays] or more empty days in a row are a break in the log. They
///     are left out of every average, and no change is dated inside one.
///   * One or two empty days are ordinary and count as zeros.
const int breakDays = 3;

/// Shortest stretch that can stand as a level of its own. Three weeks holds
/// three of every weekday.
const int minChapterDays = 21;

/// Closed days needed before anything is called usual.
const int minBaselineDays = 14;

/// The window "lately" means everywhere on the page: whole weeks, so no
/// weekday counts more than another.
const int recentDays = 28;

/// Two levels closer than this, in doses a day, are the same level.
const double minLevelStep = 0.4;

/// Smallest change in dose size worth a sentence.
const double minDoseSizeChange = 0.07;

/// One closed calendar day.
class HabitDay {
  const HabitDay(this.day, this.doses);

  final DateTime day;

  /// Ascending by time.
  final List<Dosage> doses;

  int get count => doses.length;

  double get grams {
    var total = 0.0;
    for (final dose in doses) {
      total += dose.amount;
    }
    return total;
  }
}

/// A stretch of days at one level.
class Chapter {
  const Chapter({
    required this.days,
    required this.afterBreak,
    required this.afterLongBreak,
  });

  /// The days the level is averaged over. Days inside a break are not here.
  final List<HabitDay> days;

  /// The level begins where logging picked up again after a break, so when it
  /// really changed is unknown.
  final bool afterBreak;

  /// The break before it was long enough to split the history in two.
  final bool afterLongBreak;

  DateTime get start => days.first.day;
  DateTime get end => days.last.day;

  /// Long enough for its average to be called a level.
  bool get settled => days.length >= minBaselineDays;

  double get dosesPerDay =>
      days.fold<int>(0, (sum, day) => sum + day.count) / days.length;

  /// Doses a day in each [DayPart]. Sums to [dosesPerDay].
  List<double> get byPart {
    final counts = List.filled(DayPart.values.length, 0);
    for (final day in days) {
      for (final dose in day.doses) {
        counts[DayPart.of(dose.timestamp).index]++;
      }
    }
    return [for (final count in counts) count / days.length];
  }
}

enum DayPart {
  night,
  morning,
  afternoon,
  evening;

  static DayPart of(DateTime time) =>
      DayPart.values[_local(time).hour ~/ 6];
}

/// How the latest change of level splits over the day.
class LevelChange {
  const LevelChange({
    required this.before,
    required this.now,
    required this.start,
  });

  /// Doses a day by [DayPart], before the change and since.
  final List<double> before;
  final List<double> now;
  final DateTime start;

  double get total => _sum(now) - _sum(before);

  /// The part of the day behind more than half of everything that moved, or
  /// null when it is spread out. Counted against all movement, not the net:
  /// a morning dose added while evenings lose two did not cause the rise.
  DayPart? get carrier {
    final moves = [
      for (final part in DayPart.values) now[part.index] - before[part.index],
    ];
    final all = _sum(moves.map((m) => m.abs()));
    for (final part in DayPart.values) {
      final move = moves[part.index];
      if (move.abs() >= 0.25 &&
          move * total > 0 &&
          move.abs() > all / 2 + 1e-9) {
        return part;
      }
    }
    return null;
  }
}

enum Pace { usual, ahead, behind }

/// Today so far, against the same time of day on ordinary days.
class TodayPace {
  const TodayPace({
    required this.now,
    required this.count,
    required this.typical,
    required this.usualFrom,
    required this.usualTo,
    required this.sameDays,
    required this.baselineDays,
    required this.pace,
  });

  final DateTime now;
  final int count;

  /// Median doses by this time of day. Always a whole number of doses.
  final int typical;

  /// The middle half of the days had this many by now. One number when the
  /// two agree.
  final int usualFrom;
  final int usualTo;

  /// Baseline days that had exactly [count] by now.
  final int sameDays;
  final int baselineDays;
  final Pace pace;
}

/// How many doses the recent days had.
class OrdinaryDay {
  const OrdinaryDay({
    required this.recent,
    required this.earlier,
    required this.skipsBreak,
  });

  /// Doses a day, one entry per day.
  final List<int> recent;

  /// The same number of days before those, or empty when there are too few.
  final List<int> earlier;

  /// Whether a break lies among these days, so they reach back further on the
  /// calendar than their number.
  final bool skipsBreak;

  /// The commonest count, the one nearer the middle when two tie.
  int get mode {
    final sorted = [...recent]..sort();
    final middle = sorted[(sorted.length - 1) ~/ 2];
    var best = middle;
    for (final count in recent.toSet()) {
      final more = daysWith(count) - daysWith(best);
      if (more > 0 ||
          (more == 0 && (count - middle).abs() < (best - middle).abs())) {
        best = count;
      }
    }
    return best;
  }

  int daysWith(int count) => recent.where((c) => c == count).length;
  int earlierDaysWith(int count) => earlier.where((c) => c == count).length;
}

/// The stretch between the last dose of one day and the first of the next.
class NightStretch {
  const NightStretch({
    required this.median,
    required this.lastDose,
    required this.firstDose,
  });

  final Duration median;

  /// Median times of day, as minutes after midnight.
  final int lastDose;
  final int firstDose;
}

/// Mean grams a dose lately, against the rest of the current level.
class DoseSizeChange {
  const DoseSizeChange({required this.before, required this.now});

  final double before;
  final double now;
}

/// The whole log read once: every reading the page makes comes from here.
class HabitReading {
  HabitReading._({
    required this.days,
    required this.breaks,
    required this.chapters,
    required this.todayDoses,
    required this.now,
    required List<HabitDay> run,
  }) : _run = run;

  /// Every closed day from the first dose to yesterday, breaks included.
  final List<HabitDay> days;

  /// Breaks in the log as first and last empty day. The last one can still be
  /// open: it then ends yesterday.
  final List<({DateTime first, DateTime last})> breaks;

  /// Ascending. Empty until a day has closed.
  final List<Chapter> chapters;

  /// Doses logged for today, ascending. [paceAt] leaves out later ones.
  final List<Dosage> todayDoses;
  final DateTime now;

  /// Closed days since the last long break, without any break days.
  final List<HabitDay> _run;

  factory HabitReading.of(Iterable<Dosage> dosages, {required DateTime now}) {
    final clock = _local(now);
    final today = startOfDay(clock);
    final byDay = <DateTime, List<Dosage>>{};
    // Imported data can carry future timestamps: not lived yet, not counted.
    for (final dose in dosages) {
      final day = startOfDay(dose.timestamp);
      if (day.isAfter(today)) continue;
      (byDay[day] ??= []).add(dose);
    }
    for (final doses in byDay.values) {
      doses.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    }
    final todayDoses = byDay.remove(today) ?? const <Dosage>[];
    final days = <HabitDay>[];
    if (byDay.isNotEmpty) {
      final first = byDay.keys.reduce((a, b) => a.isBefore(b) ? a : b);
      for (var day = first; day.isBefore(today); day = addDays(day, 1)) {
        days.add(HabitDay(day, byDay[day] ?? const []));
      }
    }

    // Split at the breaks. [seams] marks where a run steps over a short one.
    final breaks = <({DateTime first, DateTime last})>[];
    final runs = <({List<HabitDay> days, List<int> seams})>[];
    if (days.isNotEmpty) runs.add((days: [], seams: []));
    for (var i = 0; i < days.length;) {
      var end = i;
      while (end < days.length && days[end].count == 0) {
        end++;
      }
      final empty = end - i;
      if (empty >= breakDays) {
        breaks.add((first: days[i].day, last: days[end - 1].day));
        if (end == days.length) {
          // Back today after a long silence: nothing before it is current.
          if (empty >= minChapterDays && todayDoses.isNotEmpty) {
            runs.add((days: [], seams: []));
          }
          break;
        }
        if (empty >= minChapterDays) {
          runs.add((days: [], seams: []));
        } else {
          runs.last.seams.add(runs.last.days.length);
        }
      } else {
        runs.last.days.addAll(days.sublist(i, end));
      }
      if (end < days.length) runs.last.days.add(days[end]);
      i = end + 1;
    }

    final chapters = <Chapter>[];
    for (var r = 0; r < runs.length; r++) {
      final run = runs[r];
      if (run.days.isEmpty) continue;
      final counts = [for (final day in run.days) day.count];
      final cuts = _datedStarts(counts, run.seams);
      for (var i = 0; i < cuts.length; i++) {
        final end = i + 1 < cuts.length ? cuts[i + 1] : run.days.length;
        chapters.add(
          Chapter(
            days: run.days.sublist(cuts[i], end),
            afterBreak: cuts[i] == 0 ? r > 0 : run.seams.contains(cuts[i]),
            afterLongBreak: cuts[i] == 0 && r > 0,
          ),
        );
      }
    }

    return HabitReading._(
      days: days,
      breaks: breaks,
      chapters: chapters,
      todayDoses: todayDoses,
      now: clock,
      run: runs.isEmpty ? const [] : runs.last.days,
    );
  }

  Chapter? get current => chapters.isEmpty ? null : chapters.last;
  Chapter? get previous =>
      chapters.length < 2 ? null : chapters[chapters.length - 2];

  /// Closed days logged since the last long break.
  int get daysSinceResumed => _run.length;

  /// Enough closed days to call anything usual.
  bool get settled => _run.length >= minBaselineDays;

  /// The last logged day, when the log has been silent for a break or more.
  DateTime? get silentSince {
    if (breaks.isEmpty || todayDoses.isNotEmpty) return null;
    final open = breaks.last;
    return open.last == days.last.day ? addDays(open.first, -1) : null;
  }

  /// The last [recentDays] closed days outside breaks, whatever their level.
  List<HabitDay> get recent => _last(_run, recentDays);

  /// Whether [recent] is simply the last days on the calendar.
  bool get recentIsUnbroken =>
      recent.isNotEmpty &&
      recent.last.day == days.last.day &&
      daysBetween(recent.first.day, recent.last.day) == recent.length - 1;

  /// Grams lately, on the days today is compared with: never from before the
  /// latest change, or they would describe neither level.
  double get recentGramsPerDay {
    final days = pacedAgainst;
    return days.isEmpty ? 0 : _sum(days.map((d) => d.grams)) / days.length;
  }

  double get recentGramsPerDose => _meanDose(pacedAgainst) ?? 0;

  /// Null when the level has never changed, when it changed across a break so
  /// long that comparing the two sides would explain nothing, or when either
  /// side is too short to be an ordinary anything.
  LevelChange? get change {
    final before = previous;
    final now = current;
    if (before == null || now == null || now.afterLongBreak) return null;
    if (_run.isEmpty || before.days.length < minBaselineDays) return null;
    return LevelChange(
      before: before.byPart,
      now: now.byPart,
      start: now.start,
    );
  }

  /// Dose size moves without the count moving: a taper by the scale. Means,
  /// not medians, so one smaller dose among four full ones still shows.
  DoseSizeChange? get doseSizeChange {
    final chapter = current;
    if (chapter == null || _run.isEmpty) return null;
    final lately = _last(chapter.days, recentDays);
    var earlier = chapter.days.sublist(0, chapter.days.length - lately.length);
    if (earlier.length < minBaselineDays) {
      final before = previous;
      if (before == null || chapter.afterLongBreak) return null;
      earlier = [...before.days, ...earlier];
    }
    if (lately.length < minBaselineDays || earlier.length < minBaselineDays) {
      return null;
    }
    final now = _meanDose(lately);
    final before = _meanDose(earlier);
    if (now == null || before == null || before <= 0) return null;
    if ((now / before - 1).abs() < minDoseSizeChange) return null;
    return DoseSizeChange(before: before, now: now);
  }

  /// Takes its own clock: the rest of the reading holds all day, this one
  /// moves with the minute.
  TodayPace? paceAt(DateTime now) {
    if (!settled || silentSince != null) return null;
    // Past midnight this reading's today is yesterday.
    if (startOfDay(now) != startOfDay(this.now)) return null;
    final baseline = pacedAgainst;
    final minute = _minuteOfDay(now);
    final soFarToday = [
      for (final dose in todayDoses)
        // By instant, not by clock: when clocks go back an hour repeats.
        if (!dose.timestamp.isAfter(now)) dose,
    ];
    final count = soFarToday.length;
    List<int> by(int limit) => [
          for (final day in baseline)
            day.doses.where((d) => _minuteOfDay(d.timestamp) <= limit).length,
        ];
    final soFar = by(minute);
    final sorted = [...soFar]..sort();
    final typical = _median(soFar);
    final quarter = (sorted.length - 1) ~/ 4;

    // Half an hour of slack either way, so a dose taken a few minutes off its
    // usual time is not a finding.
    var pace = Pace.usual;
    if (count > typical) {
      final reached = by(minute + 30).where((c) => c >= count).length;
      // A late dose that ran past midnight belongs to last night.
      final onlyLastNight =
          soFarToday.every((d) => _minuteOfDay(d.timestamp) < 4 * 60);
      if (!onlyLastNight && reached <= baseline.length * 0.2) {
        pace = Pace.ahead;
      }
    } else if (count > 0 && count < typical) {
      // Nothing logged yet says nothing, so it is never "behind".
      final asFew = by(minute - 30).where((c) => c <= count).length;
      if (asFew <= baseline.length * 0.2) pace = Pace.behind;
    }
    return TodayPace(
      now: now,
      count: count,
      typical: typical,
      usualFrom: sorted[quarter],
      usualTo: sorted[sorted.length - 1 - quarter],
      sameDays: soFar.where((c) => c == count).length,
      baselineDays: baseline.length,
      pace: pace,
    );
  }

  /// Recent days at the current level, when it has lasted long enough.
  List<HabitDay> get pacedAgainst {
    final chapter = current;
    return chapter != null &&
            _run.isNotEmpty &&
            chapter.settled
        ? _last(chapter.days, recentDays)
        : recent;
  }

  OrdinaryDay? get ordinary {
    if (!settled) return null;
    final before = _run.sublist(0, _run.length - recent.length);
    final earlier = before.length < recentDays
        ? const <HabitDay>[]
        : _last(before, recentDays);
    final all = [...earlier, ...recent];
    return OrdinaryDay(
      recent: [for (final day in recent) day.count],
      earlier: [for (final day in earlier) day.count],
      skipsBreak: daysBetween(all.first.day, all.last.day) != all.length - 1,
    );
  }

  /// Read on days that turn at 04:00, so a dose at half past midnight ends
  /// the evening it belongs to instead of starting the next day.
  NightStretch? get night {
    if (!settled) return null;
    final from = recent.first.day;
    final doses = [
      for (final day in days)
        if (!day.day.isBefore(from)) ...day.doses,
    ];
    final gaps = <int>[];
    final lasts = <int>[];
    final firsts = <int>[];
    for (var i = 1; i < doses.length; i++) {
      final last = _local(doses[i - 1].timestamp);
      final first = _local(doses[i].timestamp);
      DateTime turn(DateTime t) =>
          startOfDay(DateTime(t.year, t.month, t.day, t.hour - 4, t.minute));
      if (daysBetween(turn(last), turn(first)) != 1) continue;
      final gap = first.difference(last).inMinutes;
      if (gap < 2 * 60 || gap > 20 * 60) continue;
      gaps.add(gap);
      // Minutes past noon, so 23:50 and 00:10 sit next to each other.
      lasts.add((_minuteOfDay(last) + 720) % 1440);
      firsts.add(_minuteOfDay(first));
    }
    if (gaps.length < minBaselineDays) return null;
    return NightStretch(
      median: Duration(minutes: _median(gaps)),
      lastDose: (_median(lasts) + 720) % 1440,
      firstDose: _median(firsts),
    );
  }
}

/// Where each level in [counts] begins; always starts with 0.
///
/// Optimal partitioning on squared error: every split must cut the error by
/// more than a day-to-day series this noisy would by luck. Daily counts are
/// not independent (a heavy day tends to follow a heavy day), which makes
/// plain noise look like steps, so the price of a split rises with the
/// correlation between neighbours.
///
/// Measured on simulated years with no change in them, this reports a false
/// one in 2 to 7 of 100. A move from three to four doses a day is found
/// within 60 days in about nine of ten.
List<int> levelStarts(List<int> counts) {
  final n = counts.length;
  if (n < 2 * minChapterDays) return const [0];

  var noise = 0.0;
  for (var i = 1; i < n; i++) {
    final step = (counts[i] - counts[i - 1]).clamp(-2, 2);
    noise += step * step;
  }
  noise = noise / (n - 1) / 2;
  final r = _neighbourCorrelation(counts);
  final penalty =
      3 * math.log(n) * math.max(0.25, noise * (1 + r) / (1 - r));

  final sum = List.filled(n + 1, 0.0);
  final squares = List.filled(n + 1, 0.0);
  for (var i = 0; i < n; i++) {
    sum[i + 1] = sum[i] + counts[i];
    squares[i + 1] = squares[i] + counts[i] * counts[i];
  }
  final best = List.filled(n + 1, double.infinity)..[0] = -penalty;
  final from = List.filled(n + 1, 0);
  for (var end = minChapterDays; end <= n; end++) {
    for (var start = 0; start <= end - minChapterDays; start++) {
      if (best[start] == double.infinity) continue;
      final total = sum[end] - sum[start];
      final error =
          squares[end] - squares[start] - total * total / (end - start);
      final cost = best[start] + error + penalty;
      if (cost < best[end]) {
        best[end] = cost;
        from[end] = start;
      }
    }
  }

  final starts = <int>[];
  for (var end = n; end > 0; end = from[end]) {
    starts.insert(0, from[end]);
  }

  // Join the closest neighbours until every step is one a person would notice.
  double level(int i) {
    final end = i + 1 < starts.length ? starts[i + 1] : n;
    return (sum[end] - sum[starts[i]]) / (end - starts[i]);
  }

  while (starts.length > 1) {
    var closest = 1;
    var step = double.infinity;
    for (var i = 1; i < starts.length; i++) {
      final gap = (level(i) - level(i - 1)).abs();
      if (gap < step) {
        step = gap;
        closest = i;
      }
    }
    if (step >= minLevelStep - 1e-9) break;
    starts.removeAt(closest);
  }
  return starts;
}

/// [levelStarts], with changes near a break in the log dated with it in mind.
///
/// Such a change may have happened inside the break. If the days fit that about
/// as well, it is dated to when logging resumed, one of [seams]. A break with
/// less than a level's worth of days before it takes no change: those days
/// cannot be told from a few unusual ones. When the log ends too soon after the
/// break to call the new days a level, the change is held back.
///
/// Neither may cost another change its size or direction.
List<int> _datedStarts(List<int> counts, List<int> seams) {
  final n = counts.length;
  final found = levelStarts(counts);

  double step(List<int> starts, int i) {
    final end = i + 1 < starts.length ? starts[i + 1] : n;
    return _mean(counts, starts[i], end) -
        _mean(counts, starts[i - 1], starts[i]);
  }

  bool holds(List<int> starts) {
    for (var i = 1; i < starts.length; i++) {
      final kept = step(starts, i) * step(found, i).sign;
      if (kept < minLevelStep - 1e-9) return false;
    }
    return true;
  }

  var starts = found;
  for (var i = 1; i < found.length; i++) {
    final from = starts[i - 1];
    final last = i + 1 == found.length;
    final to = last ? n : found[i + 1];
    double error(int cut) =>
        _squaredError(counts, from, cut) + _squaredError(counts, cut, to);

    int? seam;
    var best = double.infinity;
    for (final s in seams) {
      if (s - from < minChapterDays || s >= to) continue;
      if ((s - found[i]).abs() >= minChapterDays) continue;
      final cost = error(s);
      if (cost < best) {
        best = cost;
        seam = s;
      }
    }
    if (seam == null) continue;

    final asFound = error(found[i]);
    // About the 95% range for where a step sits, in units of the noise.
    final slack = 8 * math.max(0.25, asFound / (to - from));
    if (best > asFound + slack) continue;

    final tooSoon = to - seam < minChapterDays;
    if (tooSoon && !last) continue;
    final moved = [
      ...starts.take(i),
      if (!tooSoon) seam,
      ...starts.skip(i + 1),
    ];
    if (holds(moved)) starts = moved;
  }
  return starts;
}

double _squaredError(List<int> counts, int from, int to) {
  final mean = _mean(counts, from, to);
  var error = 0.0;
  for (var i = from; i < to; i++) {
    error += (counts[i] - mean) * (counts[i] - mean);
  }
  return error;
}

double _mean(List<int> counts, int from, int to) {
  var total = 0;
  for (var i = from; i < to; i++) {
    total += counts[i];
  }
  return total / (to - from);
}

/// Lag-one correlation left after a three-week moving average is taken out,
/// held between 0 and 0.5.
double _neighbourCorrelation(List<int> counts) {
  final n = counts.length;
  final rest = <double>[];
  for (var i = 0; i < n; i++) {
    final from = math.max(0, i - 10);
    final to = math.min(n, i + 11);
    var total = 0;
    for (var j = from; j < to; j++) {
      total += counts[j];
    }
    rest.add(counts[i] - total / (to - from));
  }
  var together = 0.0;
  var alone = 0.0;
  for (var i = 0; i < n; i++) {
    alone += rest[i] * rest[i];
    if (i > 0) together += rest[i] * rest[i - 1];
  }
  return alone == 0 ? 0 : (together / alone).clamp(0.0, 0.5);
}

DateTime _local(DateTime time) => time.isUtc ? time.toLocal() : time;

int _minuteOfDay(DateTime time) {
  final local = _local(time);
  return local.hour * 60 + local.minute;
}

List<T> _last<T>(List<T> list, int n) =>
    list.length <= n ? list : list.sublist(list.length - n);

double _sum(Iterable<double> values) => values.fold(0, (a, b) => a + b);

/// The lower middle when the count is even, so it is always a value that
/// happened.
int _median(List<int> values) =>
    ([...values]..sort())[(values.length - 1) ~/ 2];

double? _meanDose(List<HabitDay> days) {
  var grams = 0.0;
  var doses = 0;
  for (final day in days) {
    grams += day.grams;
    doses += day.count;
  }
  return doses == 0 ? null : grams / doses;
}
