import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Shared layout constants for the vine band. Kept here so the list rows and
/// their stem painters agree on the same geometry without a third file.
class VineGeometry {
  const VineGeometry._();

  static const double timeGutter = 64;
  static const double vineBand = 72;
  static const double leafSize = 40;
  static const double stroke = 2.4;

  /// Centreline distance from band centre to stem so the stem (incl. aura)
  /// never runs under the 40px mark. leafRadius (20) + half aura (4) +
  /// air gap (3) ≈ 27. Stem is always on the LEFT of the centred leaf.
  static const double stemClearance = 27;

  /// Slow organic meander around [stemClearance] (≈2–3 px). No side flips.
  static const double stemMeander = 2.5;

  /// Stem is painted as three solid strokes back-to-front.
  static const double auraWidth = 8;
  static const double coreWidth = 2.4;
  static const double hairlineWidth = 0.8;
  static const double auraOpacity = 0.07;
  static const double coreOpacity = 0.62;
  static const double hairlineOpacity = 0.22;

  /// Warm off-white used for the hairline that keeps the stem legible on
  /// near-black surfaces. Fixed colour — not theme-derived — so the stem
  /// material stays consistent in light and dark.
  static const Color hairlineColor = Color(0xFFEDE6DC);

  /// Live tail (last dose → NOW) stroke craft.
  static const double liveWidth = 1.7;
  static const double liveOpacity = 0.72;
  static const List<double> liveDash = [2, 7];
  static const double liveDashTravel = 36;
  static const Duration livePeriod = Duration(milliseconds: 2800);

  /// The tail moves in thirds of a logical pixel: one physical pixel on a
  /// 3x phone, so the drift reads as continuous.
  static const double liveDashStep = 1 / 3;

  /// How long the tail takes to cover one [liveDashStep]. Nothing on the tail
  /// changes between steps, so nothing needs drawing between them either.
  static final Duration liveDashTick =
      livePeriod * (liveDashStep / liveDashTravel);

  /// Where the stem crosses the edge between a row and a gap, as a fraction
  /// of its offset beside the leaf. Rows, gaps and NOW all meet here.
  static const double seamEase = 0.7;

  /// How far the vine runs past its first and last leaf before it fades out.
  static const double stubLength = 30;

  /// Empty-day sprout cycle: the shoot draws itself, buds, holds, fades.
  static const Duration sproutPeriod = Duration(milliseconds: 3400);

  /// Horizontal offset of the continuous stem from the vine-band centre at
  /// node [index]. Always negative (LEFT of the centred leaf) with only a
  /// slow 2–3 px meander — every leaf reads as growing right from the stem.
  /// No full side flips, no herringbone diagonals, no stem under the mark.
  static double offsetFor(int index) {
    final meander = stemMeander * math.sin(index * 0.95 + 0.4) +
        0.5 * math.sin(index * 1.7 + 1.1);
    // Hard floor: leaf radius + half aura. Hard ceiling: band edge − aura.
    final minClear = leafSize / 2 + auraWidth / 2; // 24
    final maxOff = vineBand / 2 - auraWidth / 2 - 2; // ≈ 30
    final magnitude = (stemClearance + meander).clamp(minClear, maxOff);
    return -magnitude;
  }

  /// How far along the stretch between two leaves the edge of a row falls:
  /// the colour there is this much of the way to the next leaf's. Rows and
  /// gaps both take their edge colours from it, so the ramp runs unbroken
  /// from one leaf to the next however tall the gap is.
  static double seamFraction({required double row, required double gap}) =>
      (row / 2) / (row + gap);

  /// A stem from [from] to [to] that leaves and arrives vertical, so any two
  /// segments sharing a point join without a corner.
  static void curve(Path path, Offset from, Offset to) {
    final half = (to.dy - from.dy) / 2;
    path.cubicTo(from.dx, from.dy + half, to.dx, to.dy - half, to.dx, to.dy);
  }

  /// True when [offset] places the stem fully outside the leaf body
  /// (accounting for half the aura width). Used by tests and assertions.
  static bool stemClearsLeaf(double offset) {
    return offset.abs() >= leafSize / 2 + auraWidth / 2;
  }
}

/// Adaptive vertical rhythm for the dose ledger. On low-dose days the rows
/// and gaps expand (within min/max) so the story fills the available
/// viewport; at 6+ doses the base pitches are kept and the list scrolls.
///
/// Expansion is **not** time-proportional — every gap grows equally. Uses
/// real [viewportHeight] from a [LayoutBuilder], not a hard-coded phone.
class VineRhythm {
  const VineRhythm({
    required this.rowPitch,
    required this.gapStrip,
    required this.nowPitch,
  });

  final double rowPitch;
  final double gapStrip;
  final double nowPitch;

  /// Comfortable base sizes (4–5 dose days, and the floor for expansion).
  static const double baseRow = 92;
  static const double baseGap = 28;
  static const double baseNow = 72;

  static const double minRow = 80;
  static const double maxRow = 148;
  static const double minGap = 22;

  /// High enough that 1–3 dose days can stretch the vine through a phone
  /// body without looking like a sparse stick figure.
  static const double maxGap = 120;
  static const double minNow = 64;
  static const double maxNow = 108;

  /// ListView padding — must match [HomeDosageList].
  /// [listBottomPad] is scroll/FAB safety, not the composition target.
  static const double listTopPad = 4;
  static const double listBottomPad = 88;

  /// TODAY composition clearance: NOW sits near the body bottom with only
  /// a small air gap before the FAB zone. Scroll padding is separate.
  static const double todayClearance = 20;

  /// PAST composition clearance: last row carries a right-side amount that
  /// must stay clear of the circular FAB — keep the conservative pad.
  static const double pastClearance = 88;

  static const VineRhythm base = VineRhythm(
    rowPitch: baseRow,
    gapStrip: baseGap,
    nowPitch: baseNow,
  );

  /// Compute pitches for [doseCount] nodes inside a viewport of
  /// [viewportHeight] logical pixels. [showNow] adds the terminal NOW row.
  ///
  /// Composition target ≠ scroll padding: for TODAY the story is allowed
  /// to occupy almost the full list body (only [todayClearance] remains);
  /// for PAST days the conservative [pastClearance] keeps amounts off the
  /// FAB. Gaps are not time-proportional — every gap grows equally.
  factory VineRhythm.compute({
    required double viewportHeight,
    required int doseCount,
    required bool showNow,
  }) {
    // Unbounded / unknown height → base (safe for tests without constraints).
    if (!viewportHeight.isFinite || viewportHeight <= 0) {
      return base;
    }

    final rows = doseCount;
    final nows = showNow ? 1 : 0;
    // Gaps sit between consecutive nodes on the vine.
    final gaps = () {
      final nodes = rows + nows;
      if (nodes <= 1) return 0;
      return nodes - 1;
    }();

    // Empty today: the NOW node is the only thing on the vine, so let its
    // row own the whole body and centre itself in it (see _NowRow). Anchored
    // at the top it reads as a broken first row rather than an empty page.
    if (rows == 0 && showNow) {
      final body = viewportHeight - listTopPad - todayClearance;
      return VineRhythm(
        rowPitch: baseRow,
        gapStrip: baseGap,
        nowPitch: math.max(baseNow, body),
      );
    }

    // Empty past — nothing to lay out.
    if (rows == 0) return base;

    // 6+ doses: scroll at base rhythm; do not compress into the viewport.
    if (rows >= 6) return base;

    // Visible composition target — do NOT subtract listBottomPad here.
    // That pad is retained on the ListView for scroll/FAB safety and may
    // leave a small scroll extent after content; that is acceptable.
    final clearance = showNow ? todayClearance : pastClearance;
    final available = viewportHeight - listTopPad - clearance;
    if (available <= 0) return base;

    var row = baseRow;
    var gap = baseGap;
    var now = baseNow;

    double total() => rows * row + gaps * gap + nows * now;

    // Already fills or overflows — keep base (list scrolls if needed).
    if (total() >= available) {
      return VineRhythm(rowPitch: row, gapStrip: gap, nowPitch: now);
    }

    // Cap how far we expand by dose count so 4–5 stay "comfortable"
    // rather than sparse, while 1–3 may fill the screen.
    // Very low counts get higher ceilings so a single leaf + NOW can still
    // walk the body of a phone without clustering under the day card.
    final double maxRowCap;
    final double maxGapCap;
    if (rows == 1) {
      // A lone dose has one node and one strip. Stretching the row just
      // drops the leaf ~50px below where it sits on every other day, so the
      // row stays at base and the strip — one continuous line — takes the
      // slack. Without this the day reads as broken rather than sparse.
      maxRowCap = baseRow;
      maxGapCap = 420;
    } else if (rows == 2) {
      maxRowCap = 200;
      maxGapCap = 160;
    } else if (rows <= 3) {
      maxRowCap = maxRow;
      maxGapCap = maxGap;
    } else {
      maxRowCap = baseRow * 1.18;
      maxGapCap = baseGap * 1.45;
    }

    var leftover = available - total();

    // Prefer breathing the gaps (botanical spacing) before stretching rows.
    if (gaps > 0 && leftover > 0) {
      final roomPer = (maxGapCap - gap).clamp(0.0, double.infinity);
      final room = roomPer * gaps;
      final take = math.min(leftover, room);
      gap += take / gaps;
      leftover -= take;
    }

    if (rows > 0 && leftover > 0) {
      final roomPer = (maxRowCap - row).clamp(0.0, double.infinity);
      final room = roomPer * rows;
      final take = math.min(leftover, room);
      row += take / rows;
      leftover -= take;
    }

    // NOW keeps its base band. _NowRow centres a [baseNow]-tall band inside
    // whatever pitch it is given, so surplus here is unpainted space that
    // severs the vine just above the node — visible as a broken dash run on
    // a 1-dose day. Every path that reaches this point has a dose above NOW.
    return VineRhythm(
      rowPitch: row.clamp(minRow, maxRowCap),
      gapStrip: gap.clamp(minGap, maxGapCap),
      nowPitch: now,
    );
  }

  /// Total content height (rows + gaps + optional NOW), excluding list pads.
  double contentHeight({required int doseCount, required bool showNow}) {
    final rows = doseCount;
    final nows = showNow ? 1 : 0;
    final nodes = rows + nows;
    final gaps = nodes <= 1 ? 0 : nodes - 1;
    return rows * rowPitch + gaps * gapStrip + nows * nowPitch;
  }

  @override
  bool operator ==(Object other) =>
      other is VineRhythm &&
      other.rowPitch == rowPitch &&
      other.gapStrip == gapStrip &&
      other.nowPitch == nowPitch;

  @override
  int get hashCode => Object.hash(rowPitch, gapStrip, nowPitch);
}

/// Paint a cubic stem three times: wide low-opacity aura, core, hairline.
/// Solid strokes only — no MaskFilter blur (expensive on real Android GPUs).
void paintVinePath(
  Canvas canvas,
  Path path, {
  required Offset gradientStart,
  required Offset gradientEnd,
  required Color fromColor,
  required Color toColor,
  double coreWidth = VineGeometry.coreWidth,
}) {
  final auraFrom = fromColor.withValues(alpha: VineGeometry.auraOpacity);
  final auraTo = toColor.withValues(alpha: VineGeometry.auraOpacity);
  final coreFrom = fromColor.withValues(alpha: VineGeometry.coreOpacity);
  final coreTo = toColor.withValues(alpha: VineGeometry.coreOpacity);

  canvas.drawPath(
    path,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = VineGeometry.auraWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true
      ..shader = ui.Gradient.linear(gradientStart, gradientEnd, [
        auraFrom,
        auraTo,
      ]),
  );

  canvas.drawPath(
    path,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = coreWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true
      ..shader = ui.Gradient.linear(gradientStart, gradientEnd, [
        coreFrom,
        coreTo,
      ]),
  );

  canvas.drawPath(
    path,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = VineGeometry.hairlineWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true
      ..color = VineGeometry.hairlineColor.withValues(
        alpha: VineGeometry.hairlineOpacity,
      ),
  );
}

/// Dash [source] with [pattern] (on, off, on, off…) and a phase [offset].
/// Positive offset advances the pattern along the path (i.e. animating offset
/// negative makes dashes travel toward the tip).
Path dashPath(Path source, {required List<double> pattern, double offset = 0}) {
  assert(pattern.isNotEmpty);
  final dashed = Path();
  final cycle = pattern.fold<double>(0, (a, b) => a + b);
  for (final metric in source.computeMetrics()) {
    final length = metric.length;
    // Convert offset into a positive phase within one full pattern cycle.
    var phase = cycle == 0 ? 0.0 : offset % cycle;
    if (phase < 0) phase += cycle;

    // Skip [phase] into the pattern before emitting.
    var patternIndex = 0;
    var intoSegment = phase;
    while (intoSegment >= pattern[patternIndex % pattern.length]) {
      intoSegment -= pattern[patternIndex % pattern.length];
      patternIndex++;
    }

    var distance = 0.0;
    var drawOn = patternIndex.isEven;
    var segmentLeft = pattern[patternIndex % pattern.length] - intoSegment;

    while (distance < length) {
      final take = math.min(segmentLeft, length - distance);
      if (drawOn) {
        dashed.addPath(
          metric.extractPath(distance, distance + take),
          Offset.zero,
        );
      }
      distance += take;
      segmentLeft -= take;
      if (segmentLeft <= 0) {
        patternIndex++;
        drawOn = patternIndex.isEven;
        segmentLeft = pattern[patternIndex % pattern.length];
      }
    }
  }
  return dashed;
}

/// Wraps [offset] into one dash cycle and rounds it to a multiple of [step].
/// The live pattern [2, 7] repeats every 9px, so the tail only ever shows a
/// small fixed set of phases, each dashed once and then served from a cache.
double quantizeLiveDashOffset(double offset, {double step = 1}) {
  final cycle =
      VineGeometry.liveDash.fold<double>(0, (a, b) => a + b); // 9.0
  var phase = offset % cycle;
  if (phase < 0) phase += cycle;
  return ((phase / step).round() % (cycle / step).round()) * step;
}

/// Pre-dashed live-tail paths, keyed by geometry + dash phase, so
/// `computeMetrics`/`extractPath` run once per phase instead of on every
/// step of an endless animation. Bounded; a full cache is simply cleared and
/// the next loop rebuilds it.
const int _liveDashCacheLimit = 512;
final Map<Object, Path> _liveDashCache = {};

Path _cachedLiveDash(Path source, double phase, Object geometryKey) {
  final key = (geometryKey, phase);
  final cached = _liveDashCache[key];
  if (cached != null) return cached;
  if (_liveDashCache.length >= _liveDashCacheLimit) _liveDashCache.clear();
  return _liveDashCache[key] =
      dashPath(source, pattern: VineGeometry.liveDash, offset: phase);
}

/// The vine's three strokes over one row or gap, inked by a vertical ramp of
/// [colors] at [stops] between [top] and [bottom].
///
/// Ends are cut square, never capped: the strokes are translucent, so round
/// caps overlapping at a join would show as a darker dot. The vine's true
/// ends fade out through [fade] instead.
void _paintStem(
  Canvas canvas,
  Path stem, {
  Path? petiole,
  required double top,
  required double bottom,
  required List<Color> colors,
  required List<double> stops,
  required List<double> fade,
  List<double>? auraFade,
}) {
  final ends = (Offset(0, top), Offset(0, bottom));
  void stroke(
    Path path,
    double width,
    double opacity, {
    Color? ink,
    List<double>? fades,
  }) {
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeJoin = StrokeJoin.round
        ..isAntiAlias = true
        ..shader = ui.Gradient.linear(
          ends.$1,
          ends.$2,
          [
            for (var i = 0; i < colors.length; i++)
              (ink ?? colors[i]).withValues(alpha: opacity * (fades ?? fade)[i]),
          ],
          stops,
        ),
    );
  }

  // The petiole shares the core's path, not a stroke of its own, so the
  // fork is one shape rather than two translucent strokes stacked up.
  final body =
      petiole == null ? stem : (Path.from(stem)..addPath(petiole, Offset.zero));
  stroke(
    stem,
    VineGeometry.auraWidth,
    VineGeometry.auraOpacity,
    fades: auraFade,
  );
  stroke(body, VineGeometry.coreWidth, VineGeometry.coreOpacity);
  stroke(
    body,
    VineGeometry.hairlineWidth,
    VineGeometry.hairlineOpacity,
    ink: VineGeometry.hairlineColor,
  );
}

void paintLiveTail(
  Canvas canvas,
  Path path, {
  required Color color,
  required double dashOffset,
  required Object cacheKey,
}) {
  final dashed = _cachedLiveDash(path, dashOffset, cacheKey);
  canvas.drawPath(
    dashed,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = VineGeometry.liveWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true
      ..color = color.withValues(alpha: VineGeometry.liveOpacity),
  );
}

/// Stem segment inside a single dose row. The continuous vine runs
/// **beside** the leaf (at [xOffset] from band centre) and a short petiole
/// forks from it to the leaf's near edge. [colorAbove] and [colorBelow] are
/// the ramp's colours at the row's edges (see [VineGeometry.seamFraction]),
/// not the neighbours' own.
class VineRowStemPainter extends CustomPainter {
  const VineRowStemPainter({
    required this.xOffset,
    required this.colorAbove,
    required this.colorMid,
    required this.colorBelow,
    required this.extendUp,
    required this.extendDown,
    this.intoTail = false,
  });

  final double xOffset;
  final Color colorAbove;
  final Color colorMid;
  final Color colorBelow;
  final bool extendUp;
  final bool extendDown;

  /// The live tail takes over below. It has no halo, so this row's thins out
  /// before the seam instead of being cut square at it.
  final bool intoTail;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final midY = size.height / 2;
    final topY = extendUp ? 0.0 : midY - VineGeometry.stubLength;
    final botY = extendDown ? size.height : midY + VineGeometry.stubLength;

    // Stem x at the row mid: beside the leaf, never through it. Joined ends
    // ease toward the shared seam; the vine's own two ends stay
    // near-vertical, since easing them in hung a hook off each.
    final node = Offset(cx + xOffset, midY);
    double endX(bool joined) =>
        cx + xOffset * (joined ? VineGeometry.seamEase : 0.95);
    final top = Offset(endX(extendUp), topY);
    final bottom = Offset(endX(extendDown), botY);

    final stem = Path()..moveTo(top.dx, top.dy);
    VineGeometry.curve(stem, top, node);
    VineGeometry.curve(stem, node, bottom);

    // The petiole leaves along the stem and bends out to the leaf's near
    // edge, the way a stalk forks, rather than meeting it as a T.
    final petiole = Path()
      ..moveTo(node.dx, midY + 7)
      ..quadraticBezierTo(
        node.dx,
        midY - 0.5,
        cx - (VineGeometry.leafSize / 2 - 1),
        midY - 1,
      );

    _paintStem(
      canvas,
      stem,
      petiole: petiole,
      top: topY,
      bottom: botY,
      colors: [colorAbove, colorMid, colorBelow],
      stops: [0, (midY - topY) / (botY - topY), 1],
      fade: [extendUp ? 1 : 0, 1, extendDown ? 1 : 0],
      auraFade: [extendUp ? 1 : 0, 1, extendDown && !intoTail ? 1 : 0],
    );
  }

  @override
  bool shouldRepaint(covariant VineRowStemPainter old) =>
      old.xOffset != xOffset ||
      old.colorAbove != colorAbove ||
      old.colorMid != colorMid ||
      old.colorBelow != colorBelow ||
      old.extendUp != extendUp ||
      old.extendDown != extendDown ||
      old.intoTail != intoTail;
}

/// Stem segment across an inter-row gap strip, colour-lerping between the
/// leaves it joins. When [live] is true the segment is the animated dashed
/// tail into NOW instead of the solid three-stroke stem.
class VineGapStemPainter extends CustomPainter {
  const VineGapStemPainter({
    required this.fromOffset,
    required this.toOffset,
    required this.fromColor,
    required this.toColor,
    this.live = false,
    this.dashOffset = 0,
    this.liveColor,
  });

  final double fromOffset;
  final double toOffset;
  final Color fromColor;
  final Color toColor;
  final bool live;
  final double dashOffset;
  final Color? liveColor;

  static Path _path(Size size, double fromOffset, double toOffset) {
    final cx = size.width / 2;
    final from = Offset(cx + fromOffset * VineGeometry.seamEase, 0);
    final to = Offset(cx + toOffset * VineGeometry.seamEase, size.height);
    final path = Path()..moveTo(from.dx, from.dy);
    VineGeometry.curve(path, from, to);
    return path;
  }

  /// How far the stem runs across a gap: where in the dash pattern whatever
  /// continues it must pick up.
  static double lengthOf(Size size, double fromOffset, double toOffset) =>
      _path(size, fromOffset, toOffset).computeMetrics().single.length;

  @override
  void paint(Canvas canvas, Size size) {
    final path = _path(size, fromOffset, toOffset);
    if (live) {
      paintLiveTail(
        canvas,
        path,
        color: liveColor ?? toColor,
        dashOffset: dashOffset,
        // Geometry fully determines the source path; same layout → same key.
        cacheKey: ('gap', size.width, size.height, fromOffset, toOffset),
      );
      return;
    }
    _paintStem(
      canvas,
      path,
      top: 0,
      bottom: size.height,
      colors: [fromColor, toColor],
      stops: const [0, 1],
      fade: const [1, 1],
    );
  }

  @override
  bool shouldRepaint(covariant VineGapStemPainter old) =>
      old.fromOffset != fromOffset ||
      old.toOffset != toOffset ||
      old.fromColor != fromColor ||
      old.toColor != toColor ||
      old.live != live ||
      old.dashOffset != dashOffset ||
      old.liveColor != liveColor;
}

/// Terminal shoot into the NOW disc. On an empty today [hasPrior] is false
/// and a short young-shoot curve rises into the tip. When [live] is true the
/// stem is the animated dashed cyan tail.
class VineNowStemPainter extends CustomPainter {
  const VineNowStemPainter({
    required this.xOffset,
    required this.fromColor,
    required this.tipColor,
    required this.hasPrior,
    this.live = false,
    this.dashOffset = 0,
    this.liveColor,
    this.sproutPhase,
  });

  final double xOffset;
  final Color fromColor;
  final Color tipColor;
  final bool hasPrior;
  final bool live;
  final double dashOffset;
  final Color? liveColor;

  /// Empty-day sprout cycle position, 0→1. Null draws the shoot fully grown.
  final double? sproutPhase;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    // Tip sits on the stem path (small disc — no leaf to clear).
    final tip = Offset(cx + xOffset, size.height * 0.55);
    // With a prior dose the stem enters from the row above. With none, it
    // still descends — near-vertical with the same slight lean as a real
    // stem, so an empty day reads as the vine starting rather than as a
    // stray diagonal cut off from something above.
    final top = hasPrior
        ? Offset(cx + xOffset * VineGeometry.seamEase, 0)
        : Offset(cx + xOffset * 0.55, 4);

    final path = Path()..moveTo(top.dx, top.dy);
    VineGeometry.curve(path, top, tip);

    // Sprout choreography: stem draws to the tip, the bud pops open just
    // before it lands, both hold, then the whole thing fades so the loop
    // restarts on black instead of cutting.
    var grown = 1.0;
    var bud = 1.0;
    var alpha = 1.0;
    final phase = sproutPhase;
    if (phase != null) {
      grown = Curves.easeOutCubic.transform((phase / 0.50).clamp(0.0, 1.0));
      bud = Curves.easeOutBack.transform(
        ((phase - 0.42) / 0.22).clamp(0.0, 1.0),
      );
      alpha = 1 - ((phase - 0.90) / 0.10).clamp(0.0, 1.0);
    }

    final fading = alpha < 1;
    if (fading) {
      canvas.saveLayer(
        Offset.zero & size,
        Paint()..color = Color.fromRGBO(0, 0, 0, alpha),
      );
    }

    // The stem only ever travels down, so growing it is a clip that follows
    // the tip: every frame of growth lands exactly where it should.
    if (grown < 1) {
      canvas.save();
      canvas.clipRect(
        Rect.fromLTRB(0, 0, size.width, top.dy + (tip.dy - top.dy) * grown),
      );
    }
    if (live) {
      paintLiveTail(
        canvas,
        path,
        color: liveColor ?? tipColor,
        dashOffset: dashOffset,
        cacheKey: ('now', size.width, size.height, xOffset, hasPrior),
      );
    } else {
      paintVinePath(
        canvas,
        path,
        gradientStart: top,
        gradientEnd: tip,
        fromColor: fromColor,
        toColor: tipColor,
      );
    }
    if (grown < 1) canvas.restore();

    // Terminal disc.
    if (bud > 0) {
      final discColor = live ? (liveColor ?? tipColor) : tipColor;
      canvas.drawCircle(
        tip,
        5.5 * bud,
        Paint()
          ..color = discColor
          ..style = PaintingStyle.fill
          ..isAntiAlias = true,
      );
      canvas.drawCircle(
        tip,
        5.5 * bud,
        Paint()
          ..color = discColor.withValues(alpha: 0.3)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7 * bud
          ..isAntiAlias = true,
      );
    }

    if (fading) canvas.restore();
  }

  @override
  bool shouldRepaint(covariant VineNowStemPainter old) =>
      old.xOffset != xOffset ||
      old.fromColor != fromColor ||
      old.tipColor != tipColor ||
      old.hasPrior != hasPrior ||
      old.live != live ||
      old.dashOffset != dashOffset ||
      old.liveColor != liveColor ||
      old.sproutPhase != sproutPhase;
}
