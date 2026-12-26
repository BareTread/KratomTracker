import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/kratom_provider.dart';
import '../widgets/add_strain_form.dart';
import '../domain/strain_usage.dart';
import '../domain/date_utils.dart';
import '../models/strain.dart';
import '../widgets/sheet_header.dart';
import '../widgets/strain_details_view.dart';
import '../widgets/strain_mark.dart';
import '../widgets/when_visible.dart';
import '../theme/app_theme.dart';

/// The strains index: rows sit directly on the screen background behind
/// hairline dividers, stock is stated only when it is the exception, and the
/// single action lives in the header. Edit/delete/stock toggling moved into
/// the details sheet each row opens.
class StrainsScreen extends StatelessWidget {
  const StrainsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return WhenVisible(
      builder: (context) {
        context.select<KratomProvider, int>((p) => p.dataRevision);
        final provider = context.read<KratomProvider>();
        // The provider's rotation order, most rested first, with out of stock
        // last. The dose sheet cuts the same list into shelves of its own.
        final usage = provider.strainUsage;
        final usageByStrain = <String, StrainUsage>{
          for (final u in usage) u.strain.id: u,
        };
        // Daily grams, oldest on the left. A single scale across the index
        // makes one strain's month comparable to another's.
        final activeDays = <String, List<double>>{};
        var peak = 0.0;
        final showDays = MediaQuery.sizeOf(context).width >=
            150 + MediaQuery.textScalerOf(context).scale(206);
        if (showDays && provider.dosages.isNotEmpty) {
          final today = DateTime.now();
          for (var i = 0; i < 30; i++) {
            for (final dose in provider.getDosagesForDate(addDays(today, -i))) {
              if (usageByStrain[dose.strainId]?.strain.inStock != true) {
                continue;
              }
              final grams = activeDays[dose.strainId] ??= List.filled(30, 0.0);
              grams[i] += dose.amount;
              if (grams[i] > peak) peak = grams[i];
            }
          }
        }
        final all = provider.strains;
        final rank = <String, int>{
          for (var i = 0; i < all.length; i++) all[i].id: usage.length + i,
          for (var i = 0; i < usage.length; i++) usage[i].strain.id: i,
        };
        final strains = [...all]..sort((a, b) {
            if (a.inStock != b.inStock) return a.inStock ? -1 : 1;
            return rank[a.id]!.compareTo(rank[b.id]!);
          });

        return Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: MediaQuery.paddingOf(context).top + 8),
              _Head(
                strains: strains,
                showDays: activeDays.isNotEmpty,
                onAdd: () => _showAddStrainForm(context),
              ),
              Expanded(
                child: strains.isEmpty
                    ? _EmptyState(onAdd: () => _showAddStrainForm(context))
                    : ListView.separated(
                        padding: const EdgeInsets.only(bottom: 80),
                        physics: const AlwaysScrollableScrollPhysics(
                          parent: BouncingScrollPhysics(),
                        ),
                        addAutomaticKeepAlives: false,
                        itemCount: strains.length,
                        separatorBuilder: (context, index) => Padding(
                          // Indented to the text column so the hairline
                          // starts beside the mark, not under it.
                          padding: const EdgeInsets.only(left: 54, right: 16),
                          child:
                              Container(height: 1, color: context.c.hairline),
                        ),
                        itemBuilder: (context, index) {
                          final strain = strains[index];
                          return _StrainRow(
                            strain: strain,
                            days: activeDays[strain.id],
                            peak: peak,
                            usage: usageByStrain[strain.id],
                            onTap: () => _showStrainDetails(context, strain),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showStrainDetails(BuildContext context, Strain strain) {
    showAppSheet(
      context,
      builder: (context) => StrainDetailsView(strain: strain),
    );
  }

  void _showAddStrainForm(BuildContext context) {
    showAppSheet(context, builder: (context) => const AddStrainForm());
  }
}

/// Title row plus the quiet count line. The add action sits on the title row
/// and is hidden when there is nothing to index — the empty state carries
/// the only action instead.
class _Head extends StatelessWidget {
  final List<Strain> strains;
  final VoidCallback onAdd;

  final bool showDays;
  const _Head({
    required this.strains,
    required this.onAdd,
    required this.showDays,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final outOfStock = strains.where((s) => !s.inStock).length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  'Strains',
                  style: AppType.display(size: 36, color: c.textPrimary),
                ),
              ),
              if (strains.isNotEmpty)
                _AddStrainAction(label: 'Add strain', onTap: onAdd),
            ],
          ),
          if (outOfStock > 0 || showDays)
            Row(
              children: [
                if (outOfStock > 0)
                  Text(
                    '$outOfStock out of stock',
                    style: TextStyle(
                      fontFamily: AppType.sans,
                      color: c.textTertiary,
                      fontSize: 14,
                      height: 1.2,
                    ),
                  ),
                if (showDays) ...[
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(
                      'Daily grams · 30d',
                      style: TextStyle(color: c.textTertiary, fontSize: 12),
                    ),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

/// One index row: mark, code + name, a recency line, and a
/// stock word only when the strain is out. No card, no menu, no chip.
class _StrainRow extends StatelessWidget {
  final Strain strain;
  final StrainUsage? usage;
  final List<double>? days;
  final double peak;
  final VoidCallback onTap;

  const _StrainRow({
    required this.strain,
    required this.usage,
    required this.days,
    required this.peak,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final brightness = Theme.of(context).brightness;
    final strainColor = Color(strain.color);
    final inStock = strain.inStock;

    final showName = strain.name.trim().isNotEmpty &&
        strain.name.trim().toLowerCase() != strain.code.trim().toLowerCase();

    final secondLine = usage == null || usage!.lastUsed == null
        ? 'Not used yet'
        : _recencyLine(usage!);

    final semantics = StringBuffer(strain.code)
      ..write(showName ? ', ${strain.name}' : '')
      ..write(', $secondLine')
      ..write(inStock ? ', in stock' : ', out of stock');

    return Semantics(
      button: true,
      label: semantics.toString(),
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 72),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Row(
              children: [
                StrainMark(
                  shape: resolveLeafShape(strain.icon, strain.code),
                  color: legibleStrainColor(strainColor, brightness),
                  size: 26,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              strain.code,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: AppType.sans,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: strainTextColor(
                                  strainColor,
                                  brightness,
                                ),
                              ),
                            ),
                          ),
                          if (showName) ...[
                            const SizedBox(width: 8),
                            Flexible(
                              flex: 2,
                              child: Text(
                                strain.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: AppType.sans,
                                  fontSize: 15,
                                  color:
                                      inStock ? c.textPrimary : c.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        secondLine,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppType.sans,
                          fontSize: 13,
                          height: 1.25,
                          color: c.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (inStock && days != null) ...[
                  const SizedBox(width: 12),
                  CustomPaint(
                    size: const Size(90, 26),
                    painter:
                        _MonthMarks(days!, peak, c.textSecondary, c.hairline),
                  ),
                ],
                if (!inStock) ...[
                  const SizedBox(width: 8),
                  Text(
                    'Out of stock',
                    style: TextStyle(
                      fontFamily: AppType.sans,
                      fontSize: 12,
                      color: c.textTertiary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MonthMarks extends CustomPainter {
  const _MonthMarks(this.days, this.peak, this.ink, this.track);
  final List<double> days;
  final double peak;
  final Color ink;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.8;
    final baseline = size.height - 1;
    for (var i = 0; i < 30; i++) {
      final x = size.width * (29.5 - i) / 30;
      pen.color = days[i] > 0 ? ink : track;
      final height = days[i] > 0
          ? (days[i] / peak * (baseline - 1)).clamp(2.0, baseline)
          : 0.5;
      canvas.drawLine(Offset(x, baseline), Offset(x, baseline - height), pen);
    }
  }

  @override
  bool shouldRepaint(_MonthMarks old) =>
      !listEquals(old.days, days) ||
      old.peak != peak ||
      old.ink != ink ||
      old.track != track;
}

/// First run: two calm lines of orientation and the one accent action the
/// head row hides when the index is empty.
class _EmptyState extends StatelessWidget {
  final VoidCallback onAdd;

  const _EmptyState({required this.onAdd});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'No strains yet',
            style: AppType.display(size: 26, color: c.textPrimary),
          ),
          const SizedBox(height: 6),
          Text(
            'Add the strains you keep on hand. Each gets a code and a colour '
            'that marks its doses everywhere in the app.',
            style: TextStyle(
              fontFamily: AppType.sans,
              fontSize: 14,
              height: 1.4,
              color: c.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          _AddStrainAction(label: 'Add a strain', onTap: onAdd),
        ],
      ),
    );
  }
}

/// The restrained accent text action used by the head row and the empty
/// state: a plus glyph and a label inside a 48dp tap target.
class _AddStrainAction extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _AddStrainAction({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        key: const Key('strains-add'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 15),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.add, size: 18, color: c.textPrimary),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontFamily: AppType.sans,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  height: 1.0,
                  color: c.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Rest, then load: "2d ago · 262.7g in 30d", "1mo ago · none in 30d".
/// The same two facts the order is built from, so it can be read off the rows.
String _recencyLine(StrainUsage usage) {
  final when = _whenLabel(usage.daysSinceLastUse);
  if (usage.grams30d <= 0) return '$when · none in 30d';
  return '$when · ${_formatGrams(usage.grams30d)}g in 30d';
}

String _whenLabel(double daysSince) {
  final days = daysSince.floor();
  if (days <= 0) return 'today';
  if (days == 1) return 'yesterday';
  if (days < 30) return '${days}d ago';
  final months = (days / 30).floor();
  if (months < 12) return '${months}mo ago';
  final years = (days / 365).floor();
  return years <= 1 ? '1y ago' : '${years}y ago';
}

String _formatGrams(double grams) {
  if (grams == grams.roundToDouble()) {
    return grams.toStringAsFixed(0);
  }
  final one = grams.toStringAsFixed(1);
  return one.endsWith('.0') ? one.substring(0, one.length - 2) : one;
}
