import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../models/dosage.dart';
import '../../models/strain.dart';
import '../../theme/app_theme.dart';
import '../../widgets/dose_amount_control.dart' show formatDoseAmount;
import '../../widgets/strain_mark.dart';
import '../../widgets/vine_painter.dart';
import 'home_dose_actions.dart';

const _tabular = [FontFeature.tabularFigures()];
final _hourFormat = DateFormat('h:mm');
final _meridiemFormat = DateFormat('a');
final _amountParts = RegExp('[ghmd]|[^ghmd]+');

/// Sans amount. Digits keep [style]; the unit letter drops to 85%.
/// No characters are inserted, so plain text is unchanged.
Text _amountText(String text, TextStyle style) {
  final unit = style.copyWith(fontSize: (style.fontSize ?? 13) * 0.85);
  return Text.rich(
    TextSpan(
      style: style,
      children: [
        for (final match in _amountParts.allMatches(text))
          TextSpan(
            text: match[0],
            style: _isUnitLetter(match[0]!) ? unit : null,
          ),
      ],
    ),
  );
}

bool _isUnitLetter(String part) => part.length == 1 && 'ghmd'.contains(part);

/// Dose ids the ledger has already shown, keyed by day. A row whose id first
/// appears on a later build — one just logged — is the only row whose mark
/// settles in; a day's first build records its ids without animating.
final Map<DateTime, Set<String>> _seenDoseIdsByDay = {};

/// The day's doses as leaves on a single vine. Three fixed columns:
/// time gutter (64) · vine band (~72) · content. Only the vine itself curves.
///
/// On low-dose days the vertical rhythm expands (via [VineRhythm]) so the
/// ledger occupies the available viewport instead of clustering at the top.
class HomeDosageList extends StatelessWidget {
  const HomeDosageList({
    super.key,
    required this.dosages,
    required this.strainsById,
    this.isToday = true,
    this.now,
    this.reveal,
    this.header = const SizedBox.shrink(),
  });

  final List<Dosage> dosages;
  final Map<String, Strain> strainsById;

  /// When true, the vine continues past the last dose to a terminal NOW node.
  final bool isToday;

  /// Ticking clock the live gap label listens to. Null (tests, static
  /// embeds) keeps the label computed once at build, as before.
  final ValueListenable<DateTime>? now;

  /// 0→1 entrance clock for the day. Rows rise in on it one beat apart; null
  /// (tests, static embeds) shows everything at rest.
  final Animation<double>? reveal;

  /// Optional widget rendered above the vine (kept for call-site compatibility).
  final Widget header;

  @override
  Widget build(BuildContext context) {
    final sorted = [...dosages]
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));

    // Ids already shown for this day: on the day's first build everything is
    // recorded quietly; on later builds an unseen id is a just-logged dose
    // whose mark settles in once (see [_MarkSettle]).
    final dayKey = DateUtils.dateOnly(
      sorted.isEmpty ? DateTime.now() : sorted.first.timestamp.toLocal(),
    );
    final daySeen = _seenDoseIdsByDay.containsKey(dayKey);
    final seen = _seenDoseIdsByDay.putIfAbsent(dayKey, () => <String>{});
    final justLogged = <String>{};
    for (final dose in sorted) {
      if (seen.add(dose.id) && daySeen) justLogged.add(dose.id);
    }

    // Build the flat item list: optional header, then dose rows interleaved
    // with gap strips, then the NOW node on today (or a trailing stem end).
    final items = <_VineItem>[];
    for (var i = 0; i < sorted.length; i++) {
      if (i > 0) {
        items.add(
          _VineItem.gap(
            sorted[i].timestamp.difference(sorted[i - 1].timestamp),
            fromIndex: i - 1,
            toIndex: i,
          ),
        );
      }
      items.add(_VineItem.dose(sorted[i], nodeIndex: i));
    }
    if (isToday) {
      final last = sorted.isEmpty ? null : sorted.last;
      final since = last == null
          ? Duration.zero
          : DateTime.now().difference(last.timestamp);
      if (sorted.isNotEmpty) {
        items.add(
          _VineItem.gap(
            since,
            fromIndex: sorted.length - 1,
            toIndex: sorted.length,
            toNow: true,
            liveFrom: last!.timestamp,
          ),
        );
      }
      items.add(
        _VineItem.now(
          nodeIndex: sorted.length,
          lastColor: last == null
              ? null
              : _strainColor(context, strainsById[last.strainId]),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final rhythm = VineRhythm.compute(
          viewportHeight: constraints.maxHeight,
          doseCount: sorted.length,
          showNow: isToday,
        );
        // Whole physical pixels, so the square-cut stem ends of a row and
        // the gap below it meet exactly instead of each half-covering one.
        final dpr = MediaQuery.devicePixelRatioOf(context);
        double snap(double v) => (v * dpr).floorToDouble() / dpr;
        final rowPitch = snap(rhythm.rowPitch);
        final gapStrip = snap(rhythm.gapStrip);
        final beat = _Beat(
          nodes: sorted.length + (isToday ? 1 : 0),
          rowShare: rowPitch / (rowPitch + gapStrip),
        );
        // One colour ramp per stretch between leaves, shared by the row
        // above, the gap and the row below.
        final seam = VineGeometry.seamFraction(row: rowPitch, gap: gapStrip);
        Color leafAt(int node) =>
            _strainColor(context, strainsById[sorted[node].strainId]);
        Color ramp(int node, double t) =>
            Color.lerp(leafAt(node), leafAt(node + 1), t)!;

        return ListView.builder(
          // Bottom pad clears the circular FAB floating above the nav.
          padding: const EdgeInsets.only(
            top: VineRhythm.listTopPad,
            bottom: VineRhythm.listBottomPad,
          ),
          itemCount: 1 + items.length,
          itemBuilder: (context, index) {
            if (index == 0) return header;
            final item = items[index - 1];
            return switch (item.kind) {
              _Kind.dose => _DoseRow(
                  key: ValueKey(item.dosage!.id),
                  dosage: item.dosage!,
                  strain: strainsById[item.dosage!.strainId],
                  nodeIndex: item.nodeIndex,
                  rowPitch: rowPitch,
                  reveal: reveal,
                  beat: beat,
                  colorAbove:
                      item.nodeIndex > 0 ? ramp(item.nodeIndex - 1, 1 - seam) : null,
                  // The last stretch runs into the live tail's colour.
                  colorBelow: item.nodeIndex < sorted.length - 1
                      ? ramp(item.nodeIndex, seam)
                      : (isToday ? context.c.accent : null),
                  isFirst: item.nodeIndex == 0,
                  isLast: item.nodeIndex == sorted.length - 1 && !isToday,
                  intoTail: item.nodeIndex == sorted.length - 1 && isToday,
                  settles: justLogged.contains(item.dosage!.id),
                ),
              _Kind.gap => _GapRow(
                  gap: item.gap!,
                  gapStrip: gapStrip,
                  reveal: reveal,
                  beat: beat,
                  fromIndex: item.fromIndex,
                  toIndex: item.toIndex,
                  liveFrom: item.liveFrom,
                  now: now,
                  fromColor: item.toNow
                      ? context.c.accent
                      : ramp(item.fromIndex, seam),
                  toColor: item.toNow
                      ? context.c.accent
                      : ramp(item.fromIndex, 1 - seam),
                  toNow: item.toNow,
                ),
              _Kind.now => _NowRow(
                  nodeIndex: item.nodeIndex,
                  nowPitch: rhythm.nowPitch,
                  gapStrip: gapStrip,
                  reveal: reveal,
                  beat: beat,
                  lastColor: item.lastColor,
                ),
            };
          },
        );
      },
    );
  }

  static Color _strainColor(BuildContext context, Strain? strain) {
    if (strain == null) return context.c.textTertiary;
    return legibleStrainColor(
      Color(strain.color),
      Theme.of(context).brightness,
    );
  }
}

enum _Kind { dose, gap, now }

class _VineItem {
  const _VineItem._({
    required this.kind,
    this.dosage,
    this.gap,
    this.nodeIndex = 0,
    this.fromIndex = 0,
    this.toIndex = 0,
    this.toNow = false,
    this.liveFrom,
    this.lastColor,
  });

  factory _VineItem.dose(Dosage d, {required int nodeIndex}) =>
      _VineItem._(kind: _Kind.dose, dosage: d, nodeIndex: nodeIndex);

  factory _VineItem.gap(
    Duration gap, {
    required int fromIndex,
    required int toIndex,
    bool toNow = false,
    DateTime? liveFrom,
  }) =>
      _VineItem._(
        kind: _Kind.gap,
        gap: gap,
        fromIndex: fromIndex,
        toIndex: toIndex,
        toNow: toNow,
        liveFrom: liveFrom,
      );

  factory _VineItem.now({required int nodeIndex, Color? lastColor}) =>
      _VineItem._(kind: _Kind.now, nodeIndex: nodeIndex, lastColor: lastColor);

  final _Kind kind;
  final Dosage? dosage;
  final Duration? gap;

  /// Anchor for the live (to NOW) gap label: recompute, don't freeze.
  final DateTime? liveFrom;
  final int nodeIndex;
  final int fromIndex;
  final int toIndex;
  final bool toNow;
  final Color? lastColor;
}

// ── Entrance ──────────────────────────────────────────────────────────────

/// The entrance's timing. The vine grows down the page and each leaf opens as
/// the stem reaches it, so both read their moment from here. However many
/// nodes a day has, the last one on screen starts by the halfway mark.
class _Beat {
  _Beat({required int nodes, required this.rowShare})
      : _step = 0.5 / (nodes - 1).clamp(2, _onScreen);

  static const _onScreen = 7;

  /// The part of a node's stretch its row takes; its gap takes the rest.
  final double rowShare;
  final double _step;

  /// When the stem enters [node]'s row.
  double enter(int node) => math.min(node, _onScreen) * _step;

  /// When the stem leaves [node]'s row for the gap under it.
  double leave(int node) => enter(node) + _step * rowShare;

  /// When the stem is level with [node]'s leaf.
  double reach(int node) => enter(node) + _step * rowShare / 2;

  /// When the stem has crossed the gap under [node].
  double cross(int node) => enter(node) + _step;
}

/// Uncovers a stretch of stem from its top edge down, between [start] and
/// [end] of the entrance clock. Repaints only; nothing below rebuilds.
class _Grow extends StatelessWidget {
  const _Grow({
    required this.reveal,
    required this.start,
    required this.end,
    required this.child,
  });

  final Animation<double>? reveal;
  final double start;
  final double end;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final clock = reveal;
    if (clock == null || clock.isCompleted) return child;
    return ClipRect(
      clipper: _GrowClipper(
        clock.drive(CurveTween(curve: Interval(start, end))),
      ),
      child: child,
    );
  }
}

class _GrowClipper extends CustomClipper<Rect> {
  const _GrowClipper(this.grown) : super(reclip: grown);

  final Animation<double> grown;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-8, 0, size.width + 8, size.height * grown.value);

  @override
  bool shouldReclip(_GrowClipper old) => old.grown != grown;
}

/// Something arriving as the vine reaches it: it fades in while rising or
/// scaling to rest. Rows built later by scrolling see the clock already
/// finished and show at rest.
class _Entrance extends StatelessWidget {
  const _Entrance({
    required this.reveal,
    required this.start,
    required this.child,
    this.rise = 12,
    this.scaleFrom,
    this.curve = AppMotion.spring,
  });

  final Animation<double>? reveal;

  /// When it starts, as a fraction of the whole entrance.
  final double start;
  final Widget child;

  /// Pixels the content travels up while it fades in.
  final double rise;
  final double? scaleFrom;
  final Curve curve;

  @override
  Widget build(BuildContext context) {
    final clock = reveal;
    if (clock == null || clock.isCompleted) return child;
    final t = clock.drive(
      CurveTween(curve: Interval(start, math.min(1, start + 0.45))),
    );
    return AnimatedBuilder(
      animation: t,
      child: child,
      builder: (context, child) {
        final v = curve.transform(t.value);
        Widget out = child!;
        if (scaleFrom != null) {
          out = Transform.scale(
            scale: scaleFrom! + (1 - scaleFrom!) * v,
            child: out,
          );
        }
        if (rise != 0) {
          out = Transform.translate(
            offset: Offset(0, rise * (1 - v)),
            child: out,
          );
        }
        return Opacity(opacity: t.value.clamp(0.0, 1.0), child: out);
      },
    );
  }
}

// ── Dose row ──────────────────────────────────────────────────────────────

class _DoseRow extends StatelessWidget {
  const _DoseRow({
    super.key,
    required this.dosage,
    required this.strain,
    required this.nodeIndex,
    required this.rowPitch,
    required this.reveal,
    required this.beat,
    required this.colorAbove,
    required this.colorBelow,
    required this.isFirst,
    required this.isLast,
    required this.intoTail,
    required this.settles,
  });

  final Dosage dosage;
  final Strain? strain;
  final int nodeIndex;
  final double rowPitch;
  final Animation<double>? reveal;
  final _Beat beat;

  /// The stem's colour at the row's top and bottom edges; null at the vine's
  /// own ends, where it keeps this leaf's colour.
  final Color? colorAbove;
  final Color? colorBelow;
  final bool isFirst;
  final bool isLast;
  final bool intoTail;

  /// True only for a dose that just appeared (logged while Home was
  /// showing its day): its mark settles in once.
  final bool settles;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final rawColor =
        strain == null ? context.c.textTertiary : Color(strain!.color);
    final leafColor = legibleStrainColor(rawColor, brightness);
    final code = strain?.code ?? '???';
    final codeColor = strainTextColor(rawColor, brightness);
    final hasNote = dosage.notes?.trim().isNotEmpty ?? false;
    // The code is the identity; the full name only earns a line when it says
    // something the code doesn't.
    final fullName = strain?.name.trim() ?? '';
    final showName =
        fullName.isNotEmpty && fullName.toLowerCase() != code.toLowerCase();
    final shape = resolveLeafShape(strain?.icon ?? '', strain?.code ?? '');
    final xOff = VineGeometry.offsetFor(nodeIndex);

    final localTimestamp = dosage.timestamp.toLocal();
    final hour = _hourFormat.format(localTimestamp);
    final ampm = _meridiemFormat.format(localTimestamp).toUpperCase();

    final semantics =
        '$hour $ampm, $code${showName ? ' ($fullName)' : ''}, ${dosage.amount} grams${hasNote ? ', with note' : ''}';

    final arrives = beat.reach(nodeIndex);

    return Semantics(
      button: true,
      label: semantics,
      child: SizedBox(
        height: rowPitch,
        child: InkWell(
          onTap: () => showDosageOptions(context, dosage),
          onLongPress: () {
            HapticFeedback.mediumImpact();
            showDosageOptions(context, dosage);
          },
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Time gutter — right-aligned, fixed 64px.
              SizedBox(
                width: VineGeometry.timeGutter,
                child: _Entrance(
                  reveal: reveal,
                  start: arrives,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 6),
                    // scaleDown keeps "12:00" inside the fixed gutter when the
                    // system font scale is large, instead of overflowing.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            hour,
                            style: TextStyle(
                              color: context.c.textPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              height: 1.1,
                              fontFeatures: _tabular,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            ampm,
                            style: TextStyle(
                              color: context.c.textTertiary,
                              fontSize: 10,
                              fontWeight: FontWeight.w500,
                              height: 1.1,
                              letterSpacing: 0.6, // ~0.06em at 10px
                              fontFeatures: _tabular,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              // Vine band — stem runs beside the leaf; petiole attaches.
              SizedBox(
                width: VineGeometry.vineBand,
                height: rowPitch,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    _Grow(
                      reveal: reveal,
                      start: beat.enter(nodeIndex),
                      end: beat.leave(nodeIndex),
                      child: CustomPaint(
                        size: Size(VineGeometry.vineBand, rowPitch),
                        painter: VineRowStemPainter(
                          xOffset: xOff,
                          colorAbove: colorAbove ?? leafColor,
                          colorMid: leafColor,
                          colorBelow: colorBelow ?? leafColor,
                          extendUp: !isFirst,
                          extendDown: !isLast,
                          intoTail: intoTail,
                        ),
                      ),
                    ),
                    // Leaf stays band-centred so data columns remain stable.
                    // The stem is offset beside it (see VineGeometry.offsetFor).
                    Align(
                      alignment: Alignment.center,
                      child: _Entrance(
                        reveal: reveal,
                        start: arrives,
                        rise: 0,
                        scaleFrom: 0.55,
                        curve: Curves.easeOutBack,
                        child: _MarkSettle(
                          animate: settles,
                          child: StrainMark(
                            shape: shape,
                            color: leafColor,
                            size: VineGeometry.leafSize,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Content — the strain CODE leads: it is the identity people
              // read the day by, and it changes from dose to dose while the
              // amount barely does. It carries the strain's colour. Under it,
              // quiet supporting text: the amount, then the full name.
              // Nothing is pinned to the right margin, so the last row of a
              // full day can't end up under the add button.
              Expanded(
                child: _Entrance(
                  reveal: reveal,
                  start: arrives,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 12, right: 4),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                code,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: codeColor,
                                  fontSize: 26,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.8,
                                  height: 1.05,
                                ),
                              ),
                            ),
                            if (hasNote) ...[
                              const SizedBox(width: 8),
                              Icon(
                                Icons.notes_rounded,
                                size: 16,
                                color: context.c.textTertiary,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            _amountText(
                              '${formatDoseAmount(dosage.amount)}g',
                              TextStyle(
                                fontFamily: AppType.sans,
                                color: context.c.textSecondary,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                height: 1.0,
                                fontFeatures: _tabular,
                              ),
                            ),
                            if (showName) ...[
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                child: Container(
                                  width: 3,
                                  height: 3,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: context.c.textTertiary
                                        .withValues(alpha: 0.6),
                                  ),
                                ),
                              ),
                              Flexible(
                                child: Text(
                                  fullName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: context.c.textTertiary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    height: 1.0,
                                  ),
                                ),
                              ),
                            ],
                          ],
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
    );
  }
}

/// A just-logged dose's mark settles in once: scale 0.6→1 with a fade,
/// 200 ms easeOutCubic, no bounce. [animate] false (or OS animations off)
/// shows it at rest. The controller only ever forwards once, so rebuilds
/// can't restart it.
class _MarkSettle extends StatefulWidget {
  const _MarkSettle({required this.animate, required this.child});

  final bool animate;
  final Widget child;

  @override
  State<_MarkSettle> createState() => _MarkSettleState();
}

class _MarkSettleState extends State<_MarkSettle>
    with SingleTickerProviderStateMixin {
  /// Only a just-logged row ever plays, so only it gets a controller.
  AnimationController? _controller;
  Animation<double> _settle = kAlwaysCompleteAnimation;
  bool _played = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_played) return;
    _played = true;
    if (!widget.animate || MediaQuery.disableAnimationsOf(context)) return;
    final controller = _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _settle = controller.drive(CurveTween(curve: Curves.easeOutCubic));
    controller.forward();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _settle,
      child: ScaleTransition(
        scale: _settle.drive(Tween(begin: 0.6, end: 1)),
        child: widget.child,
      ),
    );
  }
}

// ── Gap strip ─────────────────────────────────────────────────────────────

class _GapRow extends StatelessWidget {
  const _GapRow({
    required this.gap,
    required this.gapStrip,
    required this.reveal,
    required this.beat,
    required this.fromIndex,
    required this.toIndex,
    required this.fromColor,
    required this.toColor,
    this.toNow = false,
    this.liveFrom,
    this.now,
  });

  final Duration gap;
  final double gapStrip;
  final Animation<double>? reveal;
  final _Beat beat;
  final int fromIndex;
  final int toIndex;
  final Color fromColor;
  final Color toColor;
  final bool toNow;

  /// When [toNow], the gap is live: the label recomputes from this dose's
  /// timestamp against the ticking [now] instead of freezing at build time.
  final DateTime? liveFrom;
  final ValueListenable<DateTime>? now;

  @override
  Widget build(BuildContext context) {
    final fromOff = VineGeometry.offsetFor(fromIndex);
    final toOff = VineGeometry.offsetFor(toIndex);

    CustomPaint paintStem({double dashOffset = 0}) => CustomPaint(
          size: Size(VineGeometry.vineBand, gapStrip),
          painter: VineGapStemPainter(
            fromOffset: fromOff,
            toOffset: toOff,
            fromColor: fromColor,
            toColor: toColor,
            live: toNow,
            dashOffset: dashOffset,
          ),
        );
    final stem = toNow
        ? _LiveTail(builder: (offset) => paintStem(dashOffset: offset))
        : paintStem();

    // Gap labels only exist from one minute up; under a minute the strip
    // stays blank — the NOW row already says it, and a settled gap of 0m is
    // not "now". The live label keeps ticking so it appears once a minute passes.
    final liveAnchor = liveFrom;
    Widget gutterLabel(Duration d) {
      final text = _gapLabel(d);
      if (text.isEmpty) return const SizedBox.shrink();
      return Text(
        text,
        style: TextStyle(
          color: toNow ? context.c.textSecondary : context.c.textTertiary,
          fontFamily: AppType.serif,
          fontStyle: FontStyle.italic,
          fontSize: 16,
          height: 1.1,
          fontFeatures: _tabular,
        ),
      );
    }

    final label = (toNow && liveAnchor != null && now != null)
        ? ValueListenableBuilder<DateTime>(
            valueListenable: now!,
            builder: (context, tick, _) =>
                gutterLabel(tick.difference(liveAnchor)),
          )
        : gutterLabel(gap);

    return SizedBox(
      height: gapStrip,
      child: Row(
        children: [
          SizedBox(
            width: VineGeometry.timeGutter,
            child: Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Align(
                alignment: Alignment.centerRight,
                child: _Entrance(
                  reveal: reveal,
                  start: beat.leave(fromIndex),
                  rise: 4,
                  child: FittedBox(fit: BoxFit.scaleDown, child: label),
                ),
              ),
            ),
          ),
          SizedBox(
            width: VineGeometry.vineBand,
            height: gapStrip,
            child: _Grow(
              reveal: reveal,
              start: beat.leave(fromIndex),
              end: beat.cross(fromIndex),
              child: stem,
            ),
          ),
          const Expanded(child: SizedBox.shrink()),
        ],
      ),
    );
  }

  String _gapLabel(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60);
    if (hours > 0) return '${hours}h ${minutes}m';
    if (minutes > 0) return '${minutes}m';
    return '';
  }
}

/// Drives the live dashed tail. Isolated in its own [RepaintBoundary] so the
/// rest of the list never repaints.
///
/// The tail moves one physical pixel about 39 times a second, so it asks for
/// exactly those frames: each one drawn arms a timer for the next. A ticker
/// would hold the whole app at the display's 120, most of them identical.
/// With no frames being drawn (app in the background) no timer is re-armed,
/// and the tail rests while hidden, under a sheet, or with animations off.
class _LiveTail extends StatefulWidget {
  const _LiveTail({required this.builder});

  final Widget Function(double dashOffset) builder;

  @override
  State<_LiveTail> createState() => _LiveTailState();
}

class _LiveTailState extends State<_LiveTail> {
  Timer? _next;

  @override
  void dispose() {
    _next?.cancel();
    super.dispose();
  }

  /// Read off the wall clock, so the gap's dashes and NOW's stay in step
  /// without sharing a controller.
  double get _offset {
    final period = VineGeometry.livePeriod.inMicroseconds;
    final t = DateTime.now().microsecondsSinceEpoch % period / period;
    return quantizeLiveDashOffset(
      -VineGeometry.liveDashTravel * t,
      step: VineGeometry.liveDashStep,
    );
  }

  @override
  Widget build(BuildContext context) {
    _next?.cancel();
    final moving = _motionAllowed(context) &&
        (ModalRoute.isCurrentOf(context) ?? true);
    if (moving) {
      _next = Timer(VineGeometry.liveDashTick, () => setState(() {}));
    }
    return RepaintBoundary(child: widget.builder(_offset));
  }
}

bool _motionAllowed(BuildContext context) =>
    TickerMode.valuesOf(context).enabled && !AppMotion.reduced(context);

// ── NOW row ───────────────────────────────────────────────────────────────

class _NowRow extends StatelessWidget {
  const _NowRow({
    required this.nodeIndex,
    required this.nowPitch,
    required this.gapStrip,
    required this.reveal,
    required this.beat,
    required this.lastColor,
  });

  final int nodeIndex;
  final double nowPitch;

  /// Height of the gap above, whose dashes this row's stem continues.
  final double gapStrip;
  final Animation<double>? reveal;
  final _Beat beat;
  final Color? lastColor;

  @override
  Widget build(BuildContext context) {
    final xOff = VineGeometry.offsetFor(nodeIndex);
    final tipColor = context.c.accent;
    final empty = lastColor == null;
    final fromColor = lastColor ?? tipColor;

    final dashLead = empty
        ? 0.0
        : VineGapStemPainter.lengthOf(
            Size(VineGeometry.vineBand, gapStrip),
            VineGeometry.offsetFor(nodeIndex - 1),
            xOff,
          );
    CustomPaint paintStem({double dashOffset = 0, double? sprout}) =>
        CustomPaint(
          painter: VineNowStemPainter(
            xOffset: xOff,
            fromColor: fromColor,
            tipColor: tipColor,
            hasPrior: !empty,
            live: true,
            dashOffset: dashOffset,
            sproutPhase: sprout,
          ),
        );

    // On an empty today the row is handed the whole body height; the shoot
    // itself stays its designed length and sits centred in it.
    final band = math.min(nowPitch, VineRhythm.baseNow);

    return SizedBox(
      height: nowPitch,
      child: Center(
        child: SizedBox(
          height: band,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(width: VineGeometry.timeGutter),
              SizedBox(
                width: VineGeometry.vineBand,
                height: band,
                // Final segment into NOW is always the live dashed tail today.
                child: empty
                    ? _SproutStem(builder: paintStem)
                    : _Grow(
                        reveal: reveal,
                        start: beat.enter(nodeIndex),
                        end: math.min(1, beat.leave(nodeIndex)),
                        child: _LiveTail(
                          // The dashes carry on from the gap above rather
                          // than starting a pattern of their own.
                          builder: (offset) =>
                              paintStem(dashOffset: offset + dashLead),
                        ),
                      ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: _Entrance(
                    reveal: reveal,
                    start: beat.reach(nodeIndex),
                    // The band is a fixed height; at a very large system font
                    // the two lines shrink to fit rather than clip.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            empty ? 'NO DOSES YET' : 'NOW',
                            style: TextStyle(
                              color: context.c.textSecondary,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.4,
                            ),
                          ),
                          // Mirrors the dose row's sub-line, so the empty
                          // state sits on the same grid as a real one.
                          if (empty) ...[
                            const SizedBox(height: 5),
                            Text(
                              'tap + to log the first',
                              style: TextStyle(
                                color: context.c.textTertiary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The empty day's only motion. With no dose yet the shoot has nothing to
/// grow from, so it sprouts on a loop into the NOW disc.
class _SproutStem extends StatefulWidget {
  const _SproutStem({required this.builder});

  final Widget Function({double dashOffset, double? sprout}) builder;

  @override
  State<_SproutStem> createState() => _SproutStemState();
}

class _SproutStemState extends State<_SproutStem>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: VineGeometry.sproutPeriod,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_motionAllowed(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Reduced motion gets the shoot fully grown, not mid-sprout.
    if (!_motionAllowed(context)) {
      return RepaintBoundary(child: widget.builder());
    }
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => widget.builder(
          dashOffset: quantizeLiveDashOffset(
            -VineGeometry.liveDashTravel * _controller.value,
            step: VineGeometry.liveDashStep,
          ),
          sprout: _controller.value,
        ),
      ),
    );
  }
}
