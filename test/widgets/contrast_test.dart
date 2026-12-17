import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kratom_tracker_plus/providers/theme_provider.dart';
import 'package:kratom_tracker_plus/theme/app_theme.dart';

void main() {
  double contrast(Color a, Color b) {
    final x = a.computeLuminance() + 0.05;
    final y = b.computeLuminance() + 0.05;
    return x > y ? x / y : y / x;
  }

  for (final theme in [ThemeProvider.lightTheme, ThemeProvider.darkTheme]) {
    test('journal text and actions are legible in ${theme.brightness}', () {
      final colors = theme.extension<AppColors>()!;
      expect(
        contrast(colors.accent, theme.colorScheme.onPrimary),
        greaterThanOrEqualTo(4.5),
      );
      for (final surface in [
        theme.scaffoldBackgroundColor,
        colors.surfaceSunken,
        colors.surfaceRaised,
      ]) {
        for (final color in [colors.textTertiary, colors.accent]) {
          expect(contrast(color, surface), greaterThanOrEqualTo(4.5));
        }
        for (final raw in [
          Colors.white,
          Colors.black,
          ...Colors.primaries,
          ...Colors.accents,
        ]) {
          expect(
            contrast(strainTextColor(raw, theme.brightness), surface),
            greaterThanOrEqualTo(4.5),
          );
        }
      }
    });
  }
}
