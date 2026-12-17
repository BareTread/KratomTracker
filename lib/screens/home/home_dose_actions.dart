import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/dosage.dart';
import '../../providers/kratom_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/dose_amount_control.dart' show formatDoseAmount;
import '../../widgets/sheet_header.dart';
import '../../widgets/strain_mark.dart';
import '../../widgets/edit_dosage_form.dart';
import '../../widgets/undo_snack_bar.dart';

bool _isLoggingAgain = false;

Future<void> showDosageOptions(BuildContext context, Dosage dosage) {
  final strain = context.read<KratomProvider>().getStrain(dosage.strainId);
  final note = dosage.notes?.trim();
  final time =
      DateFormat('EEE d MMM, h:mm a').format(dosage.timestamp.toLocal());
  return showAppSheet<void>(
    context,
    builder: (sheetContext) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SheetHeader(
              leading: strain == null
                  ? null
                  : StrainMark(
                      shape: resolveLeafShape(strain.icon, strain.code),
                      color: strainTextColor(
                        Color(strain.color),
                        Theme.of(sheetContext).brightness,
                      ),
                      size: 28,
                    ),
              title:
                  '${strain?.code ?? 'Unknown strain'} · ${formatDoseAmount(dosage.amount)}g',
              subtitle: time,
            ),
            if (note != null && note.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: Text(
                  note,
                  style: TextStyle(
                    color: sheetContext.c.textSecondary,
                    fontSize: 16,
                  ),
                ),
              ),
            const Divider(indent: 20, endIndent: 20),
            ListTile(
              leading: const Icon(Icons.replay_outlined),
              title: const Text('Log again now'),
              subtitle: const Text(
                'Add the same strain and amount at the current time',
              ),
              onTap: () => logDoseNow(
                sheetContext,
                strainId: dosage.strainId,
                amount: dosage.amount,
                sheetNavigator: Navigator.of(sheetContext),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit Dose'),
              onTap: () {
                // A date change can dispose the invoking row while this
                // sheet is open. The navigator survives both routes.
                final navigator = Navigator.of(sheetContext);
                navigator.pop();
                showAppSheet<void>(
                  navigator.context,
                  builder: (_) => EditDosageForm(dosage: dosage),
                );
              },
            ),
            ListTile(
              leading:
                  Icon(Icons.delete_outline, color: sheetContext.c.caution),
              title: Text(
                'Delete',
                style: TextStyle(color: sheetContext.c.caution),
              ),
              onTap: () => _deleteWithUndo(sheetContext, dosage),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Delete in one tap — the snackbar's Undo action is the safety net, so a
/// wrong-row delete costs one tap back instead of a confirm dialog on every
/// delete. Undo re-adds the dose at its original timestamp; the new record
/// gets a fresh ID, which nothing keys on.
Future<void> _deleteWithUndo(
  BuildContext sheetContext,
  Dosage dosage,
) async {
  final provider = sheetContext.read<KratomProvider>();
  // Capture the messenger before dismissing the sheet. The
  // undo callback can fire after the page beneath has been swiped away.
  final messenger = ScaffoldMessenger.of(sheetContext);
  final sheetRoute = ModalRoute.of(sheetContext);
  try {
    await provider.deleteDosage(dosage.id);
  } on ArgumentError {
    // A second tap while the first delete was writing: already gone, and
    // the first tap owns the Undo.
    return;
  }
  // Close the sheet only if it is still the top route (not swiped away, and
  // not already replaced by, say, the Edit sheet), but offer Undo either
  // way: a sheet dismissed mid-write must not turn the delete permanent.
  if (sheetContext.mounted && (sheetRoute?.isCurrent ?? false)) {
    Navigator.pop(sheetContext);
  }
  showUndoSnackBar(
    messenger,
    message: 'Dose deleted',
    onUndo: () async {
      try {
        await provider.addDosage(
          dosage.strainId,
          dosage.amount,
          dosage.timestamp,
          notes: dosage.notes,
        );
      } on ArgumentError {
        // The strain was deleted too while the bar was up; a dose
        // cannot come back without it.
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Could not undo — strain no longer exists'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    },
  );
}

/// One-tap re-log shared by "Log again now" and the FAB's repeat pill.
/// [context] must stay mounted through the await: the sheet's own context for
/// "Log again now" (the row that opened the sheet can unmount mid-write when
/// the day page re-keys at midnight), the home screen's for the repeat pill.
/// [sheetNavigator] pops the options sheet after a successful write; null for
/// callers with nothing to dismiss. Capturing these BEFORE the await is the
/// guard: a write that already succeeded must still close the sheet and
/// confirm, and a second tap must not log a duplicate.
Future<void> logDoseNow(
  BuildContext context, {
  required String strainId,
  required double amount,
  NavigatorState? sheetNavigator,
}) async {
  if (_isLoggingAgain) return;
  _isLoggingAgain = true;
  try {
    final provider = context.read<KratomProvider>();
    final messenger = ScaffoldMessenger.of(context);
    // The options sheet's own route: after the write, pop only if it is still
    // on top, not an Edit sheet opened meanwhile, and not after a swipe-away.
    final sheetRoute = sheetNavigator == null ? null : ModalRoute.of(context);
    final strain = provider.getStrain(strainId);
    if (strain == null) {
      sheetNavigator?.pop();
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Could not log — this strain no longer exists'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final Dosage created;
    try {
      created = await provider.addDosage(
        strainId,
        amount,
        DateTime.now(),
      );
      // Fire-and-forget like every other haptic in the app: awaiting it
      // parks the write-confirm path on a platform channel that never
      // answers under flutter_test.
      unawaited(HapticFeedback.lightImpact());
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Could not log dose: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    if (sheetRoute?.isCurrent ?? false) sheetNavigator?.pop();
    showUndoSnackBar(
      messenger,
      message: 'Logged ${strain.code} · ${_formatAmount(amount)}',
      onUndo: () async {
        try {
          await provider.deleteDosage(created.id);
        } on ArgumentError {
          // The dose is already gone — nothing to undo.
        }
      },
    );
  } finally {
    _isLoggingAgain = false;
  }
}

/// Matches the dose-row formatting in home_dosage_list.dart: up to two
/// decimals, trailing zeros stripped (16.6 → "16.6g", 2 → "2g").
String _formatAmount(double value) {
  final body = value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value
          .toStringAsFixed(2)
          .replaceFirst(RegExp(r'0+$'), '')
          .replaceFirst(RegExp(r'\.$'), '');
  return '${body}g';
}

/// The home FAB is a hand-positioned disc, not a Scaffold FAB, so Scaffold
/// never insets snackbars for it: a default floating bar's action button
/// lands dead under the disc. Right-margin clears the 56 px FAB plus its
/// 16 px screen edge and a small gap.
