import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Page chrome for stats: no cards, no labels over headings. Each section is
/// opened by the sentence it exists to say, set in the serif, and what
/// follows is the evidence for it.
class StatsSection extends StatelessWidget {
  const StatsSection({
    super.key,
    required this.title,
    this.detail,
    required this.child,
  });

  final String title;
  final String? detail;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 34),
        const FadedRule(),
        const SizedBox(height: 24),
        SectionTitle(title),
        if (detail != null) ...[
          const SizedBox(height: 6),
          Text(detail!, style: quietStyle(context)),
        ],
        const SizedBox(height: 18),
        child,
      ],
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Text(
          text,
          style: AppType.display(
            size: 26,
            height: 1.1,
            color: context.c.textPrimary,
          ),
        ),
      );
}

/// Quiet secondary line — the register the home screen's status line uses.
TextStyle quietStyle(BuildContext context) => TextStyle(
      color: context.c.textSecondary,
      fontSize: 14,
      height: 1.4,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

/// How a drawing is to be read, and axis text.
TextStyle captionStyle(BuildContext context) => TextStyle(
      fontFamily: AppType.sans,
      color: context.c.textTertiary,
      fontSize: 12,
      height: 1.35,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

/// A column of figures grows with the system text size, at a little over half
/// its pace so the drawing beside it keeps some room.
double columnWidth(BuildContext context, double width) {
  final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
  return width * (scale <= 1 ? 1 : 1 + (scale - 1) * 0.6);
}

/// Painted text cannot wrap, so it follows the system size only this far.
TextScaler chartTextScaler(BuildContext context) =>
    MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);

TextPainter chartText(String text, TextStyle style, TextScaler scaler) =>
    TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();

class FadedRule extends StatelessWidget {
  const FadedRule({super.key});

  @override
  Widget build(BuildContext context) {
    final line = context.c.hairline;
    return SizedBox(
      width: double.infinity,
      height: 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              line.withValues(alpha: 0),
              line,
              line,
              line.withValues(alpha: 0),
            ],
            stops: const [0, 0.06, 0.94, 1],
          ),
        ),
      ),
    );
  }
}

/// One decimal, but never a trailing `.0` — `11g` reads faster than `11.0g`.
String formatAmount(double value) {
  if (!value.isFinite) return '0';
  final rounded = (value * 10).roundToDouble() / 10;
  if (rounded == rounded.roundToDouble()) return rounded.toStringAsFixed(0);
  return rounded.toStringAsFixed(1);
}
