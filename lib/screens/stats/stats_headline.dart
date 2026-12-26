import 'package:flutter/material.dart';

import '../../domain/habit_service.dart';
import '../../theme/app_theme.dart';
import 'stats_common.dart';
import 'stats_words.dart';

/// The answer to the only question worth a whole page: what is ordinary for
/// me now, and since when.
class StatsHeadline extends StatelessWidget {
  const StatsHeadline({super.key, required this.reading});

  final HabitReading reading;

  @override
  Widget build(BuildContext context) {
    final words = levelWords(reading);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            words.title,
            style: AppType.display(
              size: 40,
              height: 1.02,
              letterSpacing: -0.6,
              color: context.c.textPrimary,
            ),
          ),
        ),
        if (words.detail != null) ...[
          const SizedBox(height: 12),
          Text(words.detail!, style: quietStyle(context)),
        ],
      ],
    );
  }
}
