import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../widgets/day_sprig.dart';

/// A past day with nothing on it, drawn the way the week strip and the
/// herbarium draw one: a bare stem with a bud. The headline above already
/// says there were no doses, so this only offers the way to add one.
class HomeEmptyState extends StatelessWidget {
  const HomeEmptyState({super.key, required this.onAddDose});

  final VoidCallback onAddDose;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 80),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(
                    width: 64,
                    height: 144,
                    child: FittedBox(
                      child: DaySprig(doses: [], scaleGrams: 1),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Took something and didn’t log it?',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AppType.sans,
                      color: context.c.textSecondary,
                      fontSize: 14,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Semantics(
                    button: true,
                    label: 'Log a dose',
                    child: InkWell(
                      key: const Key('home-empty-add-dose'),
                      onTap: onAddDose,
                      borderRadius: BorderRadius.circular(24),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 48),
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        decoration: BoxDecoration(
                          color: context.c.accent.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: context.c.accent.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.add,
                              size: 20,
                              color: context.c.accent,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Log a dose',
                              style: TextStyle(
                                fontFamily: AppType.sans,
                                color: context.c.accent,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
