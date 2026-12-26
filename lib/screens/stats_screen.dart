import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../domain/date_utils.dart';
import '../domain/habit_service.dart';
import '../providers/kratom_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/when_visible.dart';
import 'report_screen.dart';
import 'stats/stats_bundle.dart';
import 'stats/stats_change.dart';
import 'stats/stats_common.dart';
import 'stats/stats_headline.dart';
import 'stats/stats_herbarium.dart';
import 'stats/stats_ordinary.dart';
import 'stats/stats_rotation.dart';
import 'stats/stats_totals.dart';
import 'stats/stats_trajectory.dart';
import 'stats/stats_when.dart';
import 'stats/stats_words.dart';

/// A mirror, not a coach. The page answers, in the order they matter:
///
///   * what is ordinary for me now, and since when — the headline and the
///     vine of the whole log under it;
///   * where in the day the latest change sits, while it is still news;
///   * how today compares with ordinary days at this same hour;
///   * how alike my days are;
///   * and then the record itself, for one range or all of it.
///
/// Each part is silent until the log can support it. Rises and falls get the
/// same words and the same ink: the page cannot know which one is wanted.
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> with WidgetsBindingObserver {
  /// Half a year on, a change is simply how things are; the vine keeps it.
  static const _changeIsNews = 180;

  StatsRange _range = StatsRange.thirty;

  // One bundle per range, kept until the data or the calendar day changes, so
  // going back to a range is free. Without the day, an overnight session
  // keeps yesterday's 30d/90d windows until a dose is logged.
  final _bundles = <StatsRange, StatsBundle>{};
  ({int revision, DateTime day})? _bundlesKey;
  Timer? _midnightTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _armMidnightTimer();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _midnightTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      setState(() {});
      _armMidnightTimer();
    }
  }

  void _armMidnightTimer() {
    _midnightTimer?.cancel();
    final now = DateTime.now();
    final next = addDays(startOfDay(now), 1);
    _midnightTimer = Timer(next.difference(now), () {
      if (!mounted) return;
      setState(() {});
      _armMidnightTimer();
    });
  }

  @override
  Widget build(BuildContext context) {
    return WhenVisible(
      builder: (context) {
        context.select<KratomProvider, int>((p) => p.dataRevision);
        final provider = context.read<KratomProvider>();
        final bundle = _resolveBundle(provider);
        final c = context.c;
        final insets = MediaQuery.paddingOf(context);

        return CustomScrollView(
          // The same pull the other tabs have.
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          slivers: [
            SliverAppBar(
              expandedHeight: insets.top,
              backgroundColor: Theme.of(context).scaffoldBackgroundColor,
              pinned: true,
              elevation: 0,
              toolbarHeight: 0,
              collapsedHeight: 0,
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 10, 16, insets.bottom + 32),
              // A list, not one tall column: sections below the fold are
              // built as they are scrolled to, and each paints on its own.
              sliver: SliverList.list(
                children: [
                  Text(
                    'Stats',
                    style: AppType.display(size: 36, color: c.textPrimary),
                  ),
                  const SizedBox(height: 26),
                  ..._body(bundle),
                  // No history, nothing to report: the link only exists
                  // once there is a history to show. Doses dated ahead count:
                  // the history is where they can be corrected.
                  if (provider.dosages.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    const FadedRule(),
                    const _HistoryLink(),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  List<Widget> _body(StatsBundle bundle) {
    final reading = bundle.reading;
    if (reading.days.isEmpty && reading.todayDoses.isEmpty) {
      return const [_NothingYet()];
    }
    final change = reading.change;
    final ordinary = reading.ordinary;
    final rotation = bundle.rotation;
    final top = rotation.rows.firstOrNull;
    return [
      StatsHeadline(reading: reading),
      if (reading.chapters.any((chapter) => chapter.settled)) ...[
        const SizedBox(height: 26),
        LevelVine(reading: reading),
      ],
      if (change != null &&
          daysBetween(change.start, reading.now) <= _changeIsNews)
        StatsSection(
          title: changeTitle(change),
          child: ChangeSection(change: change, now: reading.now),
        ),
      TodaySection(reading: reading, strainsById: bundle.strainsById),
      if (ordinary != null)
        StatsSection(
          title: ordinaryTitle(ordinary, unbroken: reading.recentIsUnbroken),
          child: OrdinarySection(ordinary: ordinary),
        ),
      const SizedBox(height: 34),
      const FadedRule(),
      const SizedBox(height: 12),
      _RecordHead(
        range: bundle.range,
        whole: bundle.selected == StatsRange.all,
        picker: _isYoung(reading)
            ? null
            : _RangePicker(
                range: bundle.selected,
                onChanged: (range) {
                  if (range == _range) return;
                  HapticFeedback.selectionClick();
                  setState(() => _range = range);
                },
              ),
      ),
      const SizedBox(height: 14),
      // Thirty days fit as pressed sprigs, one a day; longer ranges would be
      // thirteen rows and up, so they go on one plate.
      if (bundle.selected == StatsRange.thirty)
        StatsHerbarium(bundle: bundle)
      else
        DosePlate(days: bundle.days, strainsById: bundle.strainsById),
      if (top != null) ...[
        const SizedBox(height: 34),
        SectionTitle(
          strainsTitle(
            rotation.strainCount,
            bundle.strainsById[top.strainId]?.code,
            top.share,
          ),
        ),
        const SizedBox(height: 10),
        RotationSection(rotation: rotation, strainsById: bundle.strainsById),
        const SizedBox(height: 20),
        TotalsSection(bundle: bundle),
      ],
    ];
  }

  StatsBundle _resolveBundle(KratomProvider provider) {
    final key = (
      revision: provider.dataRevision,
      day: startOfDay(DateTime.now()),
    );
    if (_bundlesKey != key) {
      _bundles.clear();
      _bundlesKey = key;
    }
    StatsBundle of(StatsRange range) =>
        _bundles[range] ??= StatsBundle.compute(
          provider,
          range,
          sibling: _bundles.values.firstOrNull,
        );
    final bundle = of(_range);
    // A log cut short by an import or a delete loses the switch, so it must
    // not be left on a range there is no way back from.
    if (_range != StatsRange.thirty && _isYoung(bundle.reading)) {
      _range = StatsRange.thirty;
      return of(_range);
    }
    return bundle;
  }

  /// Too short for the ranges to differ.
  static bool _isYoung(HabitReading reading) => reading.days.length < 30;
}

/// The dates the record covers, with the switch for them beside it.
class _RecordHead extends StatelessWidget {
  const _RecordHead({
    required this.range,
    required this.whole,
    required this.picker,
  });

  final DateTimeRange range;
  final bool whole;
  final Widget? picker;

  @override
  Widget build(BuildContext context) {
    final day = DateFormat('d MMM');
    final title = range.duration == Duration.zero
        ? day.format(range.end)
        : whole
            ? 'Since ${DateFormat('MMM yyyy').format(range.start)}'
            : '${day.format(range.start)} – ${day.format(range.end)}';
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      children: [
        SectionTitle(title),
        if (picker != null) picker!,
      ],
    );
  }
}

/// Three words, one of them lit. A segmented control would put a box and two
/// borders at the top of a page whose whole argument is that typography can
/// carry it. Each option still owns a real 48dp tap target; the selection
/// mark is a short accent rule under the lit word.
class _RangePicker extends StatelessWidget {
  const _RangePicker({required this.range, required this.onChanged});

  final StatsRange range;
  final ValueChanged<StatsRange> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final duration =
        AppMotion.reduced(context) ? Duration.zero : AppMotion.fast;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final option in StatsRange.values)
          InkWell(
            onTap: () => onChanged(option),
            borderRadius: BorderRadius.circular(8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedDefaultTextStyle(
                      duration: duration,
                      style: TextStyle(
                        fontFamily: AppType.sans,
                        color:
                            option == range ? c.textPrimary : c.textSecondary,
                        fontSize: 13.5,
                        height: 1.1,
                        fontWeight: option == range
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                      child: Text(option.label),
                    ),
                    const SizedBox(height: 5),
                    AnimatedContainer(
                      duration: duration,
                      curve: AppMotion.emphasized,
                      width: option == range ? 16 : 4,
                      height: 2,
                      decoration: BoxDecoration(
                        color:
                            option == range ? c.accent : Colors.transparent,
                        borderRadius: BorderRadius.circular(1),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _NothingYet extends StatelessWidget {
  const _NothingYet();

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Nothing logged yet',
          style: AppType.display(size: 26, color: c.textPrimary),
        ),
        const SizedBox(height: 6),
        Text(
          'After two weeks of doses this page shows what an ordinary day is '
          'for you, and later when that changes. '
          'Log doses from Home with the + button.',
          style: quietStyle(context),
        ),
      ],
    );
  }
}

class _HistoryLink extends StatelessWidget {
  const _HistoryLink();

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return InkWell(
      key: const Key('stats-history'),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ReportScreen()),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            children: [
              Text(
                'Dosage history',
                style: TextStyle(
                  color: c.textSecondary,
                  fontSize: 14,
                  height: 1.2,
                ),
              ),
              const Spacer(),
              Icon(Icons.chevron_right, size: 18, color: c.textTertiary),
            ],
          ),
        ),
      ),
    );
  }
}
