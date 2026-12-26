import 'package:flutter/material.dart';

import '../../domain/analytics_service.dart';
import '../../models/strain.dart';
import '../../theme/app_theme.dart';
import '../../widgets/strain_mark.dart';
import 'stats_common.dart';

/// Eight rows and a folded tail: which strains the range really ran on, by
/// weight and by how many days each one came up.
class RotationSection extends StatelessWidget {
  const RotationSection({
    super.key,
    required this.rotation,
    required this.strainsById,
  });

  final RotationSummary rotation;
  final Map<String, Strain> strainsById;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Names the trailing column once instead of stamping "days" on every
        // row — the 17d figures sit directly under it.
        Row(
          children: [
            const Spacer(),
            for (final (label, width) in const [('share', 40.0), ('days', 42.0)])
              SizedBox(
                width: columnWidth(context, width),
                child: Text(
                  label,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    color: c.textTertiary,
                    fontSize: 11,
                    height: 1.2,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        for (final row in rotation.rows)
          _RotationRow(
            share: row,
            strain: row.strainId == null ? null : strainsById[row.strainId],
          ),
      ],
    );
  }
}

class _RotationRow extends StatelessWidget {
  const _RotationRow({
    required this.share,
    required this.strain,
  });

  final StrainShare share;
  final Strain? strain;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final folded = share.strainId == null;
    final color = strain == null
        ? c.textTertiary
        : strainTextColor(
            Color(strain!.color),
            Theme.of(context).brightness,
          );
    final label = folded
        ? 'Other'
        : (strain?.code.isNotEmpty ?? false)
            ? strain!.code
            : '—';

    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Row(
        children: [
          SizedBox(
            width: columnWidth(context, 78),
            child: Row(
              children: [
                // Shape carries identity where colour cannot: two red
                // strains stay distinct by mark + code.
                if (strain != null && !folded) ...[
                  StrainMark(
                    shape: resolveLeafShape(strain!.icon, strain!.code),
                    color: color,
                    size: 14,
                  ),
                  const SizedBox(width: 7),
                ] else
                  const SizedBox(width: 21),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: color,
                      fontSize: 12.5,
                      height: 1.1,
                      fontWeight:
                          folded ? FontWeight.w400 : FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: CustomPaint(
              size: const Size(double.infinity, 5),
              // A 21% share fills 21% of the track. The old version scaled
              // bars to the heaviest strain, so 19–21% all drew full.
              painter: ShareBarPainter(
                share: share.share,
                fill: color,
                track: c.hairline,
              ),
            ),
          ),
          SizedBox(
            width: columnWidth(context, 40),
            child: Text(
              '${(share.share * 100).round()}%',
              textAlign: TextAlign.right,
              style: TextStyle(
                color: c.textSecondary,
                fontSize: 12.5,
                height: 1.1,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          SizedBox(
            width: columnWidth(context, 42),
            child: Text(
              '${share.daysUsed}d',
              textAlign: TextAlign.right,
              style: TextStyle(
                color: c.textTertiary,
                fontSize: 12.5,
                height: 1.1,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Public so tests can read the fraction off the widget: the share is the
/// whole contract of this bar.
class ShareBarPainter extends CustomPainter {
  const ShareBarPainter({
    required this.share,
    required this.fill,
    required this.track,
  });

  final double share;
  final Color fill;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final inset = size.height / 2;
    final span = size.width - inset * 2;
    if (span <= 0) return;

    canvas.drawLine(
      Offset(inset, y),
      Offset(size.width - inset, y),
      Paint()
        ..color = track
        ..strokeWidth = size.height
        ..strokeCap = StrokeCap.round,
    );
    final width = span * share.clamp(0.0, 1.0);
    if (width <= 0) return;
    canvas.drawLine(
      Offset(inset, y),
      Offset(inset + width, y),
      Paint()
        ..color = fill.withValues(alpha: 0.85)
        ..strokeWidth = size.height
        ..strokeCap = StrokeCap.round
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(covariant ShareBarPainter old) =>
      old.share != share || old.fill != fill || old.track != track;
}
