import 'package:flutter/material.dart';

import '../../domain/analytics_service.dart';
import 'stats_common.dart';

/// Rest days and streaks in one line. Three numbers he already knows how to
/// read do not need three boxes to sit in.
class RestLine extends StatelessWidget {
  const RestLine({super.key, required this.stats});

  final DoseStats stats;

  @override
  Widget build(BuildContext context) {
    return Text(restLine(stats), style: quietStyle(context));
  }
}

String restLine(DoseStats stats) {
  final total = stats.activeDays + stats.restDays;
  if (total == 0) return 'No days in this range yet.';

  final parts = <String>[
    stats.restDays == 0
        ? 'No rest days in $total'
        : '${stats.restDays} rest ${_days(stats.restDays)} in $total',
    if (stats.currentStreakDays > 0)
      'on ${_article(stats.currentStreakDays)} ${stats.currentStreakDays}-day run',
    if (stats.longestRestStreak > 0)
      'longest rest ${stats.longestRestStreak} ${_days(stats.longestRestStreak)}',
  ];
  return parts.join(' · ');
}

/// "an 8-day run", "an 11-day run", "an 80-day run"; "a" for the rest.
String _article(int n) =>
    n == 11 || n == 18 || '$n'.startsWith('8') ? 'an' : 'a';

String _days(int n) => n == 1 ? 'day' : 'days';
