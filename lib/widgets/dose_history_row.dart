import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/dosage.dart';
import '../providers/kratom_provider.dart';
import '../theme/app_theme.dart';
import 'dose_amount_control.dart' show formatDoseAmount;
import 'strain_mark.dart';

/// The same time, identity, note and amount in the report and the day sheet.
class DoseHistoryRow extends StatelessWidget {
  const DoseHistoryRow({super.key, required this.dosage, this.onTap});

  final Dosage dosage;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final provider = context.read<KratomProvider>();
    final c = context.c;
    final strain = provider.getStrain(dosage.strainId);
    final strainColor = strain == null
        ? c.textSecondary
        : strainTextColor(Color(strain.color), Theme.of(context).brightness);
    final note = dosage.notes?.trim();
    const figures = [FontFeature.tabularFigures()];
    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.hairline)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 74,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          DateFormat('h:mm a')
                              .format(dosage.timestamp.toLocal()),
                          maxLines: 1,
                          style: TextStyle(
                            fontFamily: AppType.sans,
                            fontSize: 13,
                            color: c.textSecondary,
                            fontFeatures: figures,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (strain != null) ...[
                    StrainMark(
                      shape: resolveLeafShape(strain.icon, strain.code),
                      color: strainColor,
                      size: 18,
                    ),
                    const SizedBox(width: 6),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          children: [
                            if (strain != null)
                              Text(
                                strain.code,
                                style: TextStyle(
                                  fontFamily: AppType.sans,
                                  fontWeight: FontWeight.w600,
                                  color: strainColor,
                                ),
                              ),
                            Text(
                              strain?.name ?? 'Unknown strain',
                              style: TextStyle(
                                fontFamily: AppType.sans,
                                color: c.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        if (note != null && note.isNotEmpty)
                          Text(
                            note,
                            style: TextStyle(
                              fontFamily: AppType.sans,
                              fontSize: 14,
                              color: c.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${formatDoseAmount(dosage.amount)}g',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontFamily: AppType.sans,
                      fontWeight: FontWeight.w600,
                      color: c.textPrimary,
                      fontFeatures: figures,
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
