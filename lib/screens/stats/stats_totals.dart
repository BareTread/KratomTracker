import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import 'stats_bundle.dart';
import 'stats_common.dart';

/// The plain readout: what was logged in the range, added up.
class TotalsSection extends StatelessWidget {
  const TotalsSection({super.key, required this.bundle});

  final StatsBundle bundle;

  @override
  Widget build(BuildContext context) {
    final doses = bundle.doses;
    final gap = bundle.typicalGap;
    return Column(
      children: [
        FactRow(
          label: 'Total',
          value: '${formatGrams(bundle.grams)} g',
          caption: '$doses dose${doses == 1 ? '' : 's'}',
        ),
        FactRow(
          label: 'Days with a dose',
          value: '${bundle.daysLogged} of ${bundle.days.length}',
        ),
        if (gap != null)
          FactRow(
            label: 'Between doses',
            value: formatGap(gap),
            // Without the night, or this would only be 24 hours divided by
            // the dose count.
            caption: 'typical gap within a day',
          ),
      ],
    );
  }
}

/// One label/value pair. The value is tabular so a column of them lines up.
class FactRow extends StatelessWidget {
  const FactRow({
    super.key,
    required this.label,
    required this.value,
    this.caption,
  });

  final String label;
  final String value;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: c.textSecondary,
                    fontSize: 13.5,
                    height: 1.25,
                  ),
                ),
                if (caption != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    caption!,
                    style: TextStyle(
                      color: c.textTertiary,
                      fontSize: 11.5,
                      height: 1.25,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            value,
            style: TextStyle(
              color: c.textPrimary,
              fontSize: 15,
              height: 1.25,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// Grams with a thousands separator — at eighteen months the lifetime total
/// runs to five figures and reads as noise without one.
String formatGrams(double value) {
  final text = formatAmount(value);
  final dot = text.indexOf('.');
  final whole = dot == -1 ? text : text.substring(0, dot);
  final rest = dot == -1 ? '' : text.substring(dot);

  final buffer = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) buffer.write(',');
    buffer.write(whole[i]);
  }
  return '$buffer$rest';
}

String formatGap(Duration gap) {
  final hours = gap.inHours;
  final minutes = gap.inMinutes.remainder(60);
  if (hours == 0) return '${minutes}m';
  if (minutes == 0) return '${hours}h';
  return '${hours}h ${minutes}m';
}
