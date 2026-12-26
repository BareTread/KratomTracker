import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kratom_tracker_plus/domain/date_utils.dart';
import 'package:kratom_tracker_plus/providers/kratom_provider.dart';
import 'package:kratom_tracker_plus/providers/theme_provider.dart';
import 'package:kratom_tracker_plus/screens/report_screen.dart';
import 'package:kratom_tracker_plus/screens/stats/stats_change.dart';
import 'package:kratom_tracker_plus/screens/stats/stats_herbarium.dart';
import 'package:kratom_tracker_plus/screens/stats/stats_ordinary.dart';
import 'package:kratom_tracker_plus/screens/stats/stats_rotation.dart';
import 'package:kratom_tracker_plus/screens/stats/stats_trajectory.dart';
import 'package:kratom_tracker_plus/screens/stats/stats_when.dart';
import 'package:kratom_tracker_plus/screens/stats_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _harness(KratomProvider provider) {
  return ChangeNotifierProvider<KratomProvider>.value(
    value: provider,
    child: MaterialApp(
      theme: ThemeProvider.darkTheme,
      home: const Scaffold(body: StatsScreen()),
    ),
  );
}

/// Seeded through mock preferences rather than [KratomProvider.addDosage] —
/// a month of realistic history is 120 doses, and the page only says anything
/// interesting once it has that much.
Future<KratomProvider> _provider(List<Map<String, dynamic>> dosages) async {
  SharedPreferences.setMockInitialValues({
    'strains': jsonEncode([
      {
        'id': 'strain-1',
        'name': 'Maeng Da',
        'code': 'MD',
        'color': 0xFF00ACC1,
        'icon': 'Leaf',
      },
      {
        'id': 'strain-2',
        'name': 'Bali',
        'code': 'BALI',
        'color': 0xFFB388FF,
        'icon': 'Leaf',
      },
    ]),
    'dosages': jsonEncode(dosages),
  });
  return KratomProvider.create(await SharedPreferences.getInstance());
}

/// [perDay] doses of [size] on each of the days [from]..[to] days ago. Today
/// is never seeded: an unfinished today is excluded from closed-day metrics,
/// so leaving it empty keeps every expectation below independent of the hour
/// the suite happens to run at.
List<Map<String, dynamic>> _days({
  required int from,
  required int to,
  required int Function(int daysAgo) perDay,
  double size = 2.5,
  String strainId = 'strain-1',
}) {
  final today = startOfDay(DateTime.now());
  final result = <Map<String, dynamic>>[];
  for (var daysAgo = from; daysAgo <= to; daysAgo++) {
    final day = addDays(today, -daysAgo);
    for (var n = 0; n < perDay(daysAgo); n++) {
      result.add({
        'id': '$strainId-$daysAgo-$n',
        'strainId': strainId,
        'amount': size,
        'timestamp':
            DateTime(day.year, day.month, day.day, 8 + n * 3).toIso8601String(),
      });
    }
  }
  return result;
}

Future<void> _show(WidgetTester tester, KratomProvider provider) async {
  await tester.pumpWidget(_harness(provider));
  await tester.pumpAndSettle();
}

({List<Invocation> calls, Size size}) _vine(WidgetTester tester) {
  final paint = tester.widget<CustomPaint>(
    find
        .descendant(
          of: find.byType(LevelVine),
          matching: find.byType(CustomPaint),
        )
        .first,
  );
  final canvas = TestRecordingCanvas();
  paint.painter!.paint(canvas, paint.size);
  return (
    calls: [for (final call in canvas.invocations) call.invocation],
    size: paint.size,
  );
}

/// Where the vine paints its level figures: all its text above the months.
List<Offset> _figures(WidgetTester tester) {
  final vine = _vine(tester);
  return [
    for (final call in vine.calls)
      if (call.memberName == #drawParagraph)
        call.positionalArguments[1] as Offset,
  ].where((at) => at.dy < vine.size.height - 24).toList();
}

void main() {
  // Tall enough for the whole page: sections below the fold are only built
  // once they are scrolled near.
  setUp(() {
    final view = TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .views
        .first
      ..devicePixelRatio = 1
      ..physicalSize = const Size(800, 5000);
    addTearDown(view.reset);
  });

  testWidgets('a sprig opens its own day with exact amounts and notes',
      (tester) async {
    final doses = [
      ..._days(from: 2, to: 2, perDay: (_) => 1, size: 2.25),
      ..._days(from: 5, to: 5, perDay: (_) => 1),
    ];
    doses.first['notes'] = 'journal note';
    await tester.pumpWidget(_harness(await _provider(doses)));
    await tester.pumpAndSettle();
    Future<void> open(int daysAgo) async {
      final day = addDays(DateTime.now(), -daysAgo);
      final sprig = find.byKey(ValueKey(
        'stats-sprig-${day.year}-${day.month}-${day.day}',
      ),);
      await tester.ensureVisible(sprig);
      await tester.pumpAndSettle();
      await tester.tap(sprig);
      await tester.pumpAndSettle();
    }

    await open(2);
    expect(find.text('2.25g · 1 dose'), findsOneWidget);
    expect(find.text('journal note'), findsOneWidget);
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    await open(1);
    expect(find.text('No doses recorded'), findsOneWidget);
    expect(find.text('journal note'), findsNothing);
  });

  testWidgets('a fresh install says so and nothing else', (tester) async {
    await tester.pumpWidget(_harness(await _provider(const [])));
    await tester.pumpAndSettle();

    expect(find.text('Nothing logged yet'), findsOneWidget);
    // The link is gone with no history behind it — a link to an empty
    // report only promises a page that has nothing to show.
    expect(find.text('Dosage history'), findsNothing);
    expect(
      find.textContaining('After two weeks of doses'),
      findsOneWidget,
    );
    // No section survives an empty install — there is nothing to say.
    expect(find.byType(LevelVine), findsNothing);
    expect(find.byType(RotationSection), findsNothing);
    expect(find.text('30d'), findsNothing);
    expect(find.textContaining('NaN'), findsNothing);
  });

  testWidgets('a young log is not told what is usual', (tester) async {
    await tester.pumpWidget(
      _harness(await _provider(_days(from: 1, to: 9, perDay: (_) => 3))),
    );
    await tester.pumpAndSettle();

    expect(find.text('Nine days in'), findsOneWidget);
    expect(find.byType(LevelVine), findsNothing);
    expect(find.byType(OrdinarySection), findsNothing);
    expect(find.textContaining('earlier days'), findsNothing);
    // Every range would show the same nine days.
    expect(find.text('90d'), findsNothing);
    expect(find.textContaining('NaN'), findsNothing);
  });

  testWidgets('a level log says its level and that nothing changed',
      (tester) async {
    await tester.pumpWidget(
      _harness(await _provider(_days(from: 1, to: 60, perDay: (_) => 4))),
    );
    await tester.pumpAndSettle();

    expect(find.text('Four doses a day'), findsOneWidget);
    expect(
      find.textContaining('Lately 10 g a day, 2.5 g at a time.'),
      findsOneWidget,
    );
    expect(find.textContaining('No lasting change in doses a day since'), findsOneWidget);
    expect(find.byType(LevelVine), findsOneWidget);
    expect(find.byType(ChangeSection), findsNothing);
    expect(find.text('Four doses on 28 of the last 28 days'), findsOneWidget);
  });

  testWidgets('a rise and a fall are told the same way', (tester) async {
    for (final (before, now, title) in [
      (3, 4, 'Four doses a day,\nsince '),
      (4, 3, 'Three doses a day,\nsince '),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        _harness(
          await _provider(
            _days(
              from: 1,
              to: 120,
              perDay: (ago) => ago > 60 ? before : now,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining(title), findsOneWidget);
      // The fourth dose is the 5 pm one.
      expect(
        find.text('The difference is mostly in the afternoon'),
        findsOneWidget,
      );
      expect(find.byType(ChangeSection), findsOneWidget);
    }
  });

  testWidgets('a change half a year old is no longer news', (tester) async {
    await tester.pumpWidget(
      _harness(
        await _provider(
          _days(from: 1, to: 300, perDay: (ago) => ago > 200 ? 2 : 4),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Four doses a day,\nsince'), findsOneWidget);
    expect(find.byType(ChangeSection), findsNothing);
  });

  testWidgets('a silent log is reported as silent, never as progress',
      (tester) async {
    await tester.pumpWidget(
      _harness(await _provider(_days(from: 8, to: 60, perDay: (_) => 4))),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Nothing logged since'), findsOneWidget);
    expect(find.text('Four doses a day before that.'), findsOneWidget);
    // Nothing to hold today against, and the 28 days are not the last ones.
    expect(find.byType(TodaySection), findsOneWidget);
    expect(find.textContaining('Nothing yet at'), findsNothing);
    expect(find.text('Four doses on 28 of 28 days'), findsOneWidget);
  });

  testWidgets('the range moves the record and leaves the readings alone',
      (tester) async {
    await tester.pumpWidget(
      _harness(
        await _provider(
          _days(from: 1, to: 120, perDay: (ago) => ago > 60 ? 3 : 4),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('29 of 30'), findsOneWidget);
    expect(find.byType(DosePlate), findsNothing);

    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(find.text('120 of 121'), findsOneWidget);
    expect(find.byType(DosePlate), findsOneWidget);
    expect(find.textContaining('Four doses a day,\nsince'), findsOneWidget);
    expect(find.text('Four doses on 28 of the last 28 days'), findsOneWidget);
  });

  testWidgets('the totals add up to the range, both ends included',
      (tester) async {
    final today = startOfDay(DateTime.now());
    Map<String, dynamic> dose(String id, DateTime at, double amount) => {
          'id': id,
          'strainId': 'strain-1',
          'amount': amount,
          'timestamp': at.toIso8601String(),
        };
    await tester.pumpWidget(
      _harness(
        await _provider([
          dose('before', addDays(today, -30).copyWith(hour: 23), 100),
          // The first minute of the range, stored the way old backups do.
          dose('first', addDays(today, -29).toUtc(), 2.5),
          dose('a', addDays(today, -10).copyWith(hour: 9), 3.5),
          dose('b', addDays(today, -10).copyWith(hour: 23, minute: 59), 4),
          dose('today', today, 1.5),
        ]),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('11.5 g'), findsOneWidget);
    expect(find.text('4 doses'), findsOneWidget);
    expect(find.text('3 of 30'), findsOneWidget);
  });

  testWidgets('a log that shrinks goes back to the thirty-day view',
      (tester) async {
    final provider =
        await _provider(_days(from: 1, to: 60, perDay: (_) => 3));
    await tester.pumpWidget(_harness(provider));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(find.byType(DosePlate), findsOneWidget);

    for (final dose in provider.dosages.toList()) {
      if (daysBetween(dose.timestamp, DateTime.now()) > 9) {
        await provider.deleteDosage(dose.id);
      }
    }
    await tester.pumpAndSettle();
    expect(find.text('All'), findsNothing);
    expect(find.byType(DosePlate), findsNothing);
    expect(find.byType(StatsHerbarium), findsOneWidget);
  });

  testWidgets('thirty empty days have no longest dose', (tester) async {
    await tester.pumpWidget(
      _harness(await _provider(_days(from: 40, to: 80, perDay: (_) => 3))),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('The longest is'), findsNothing);
    expect(find.textContaining('Nothing logged in these days.'), findsOneWidget);
  });

  testWidgets('doses dated ahead can still be reached and corrected',
      (tester) async {
    await tester.pumpWidget(
      _harness(await _provider(_days(from: -1, to: -1, perDay: (_) => 1))),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('stats-history')), findsOneWidget);
  });

  testWidgets('under two weeks there is no level to draw', (tester) async {
    // Three weeks on the calendar, one day in the log.
    await _show(
      tester,
      await _provider(_days(from: 20, to: 20, perDay: (_) => 3)),
    );
    expect(find.byType(LevelVine), findsNothing);
  });

  testWidgets('a few days back are drawn but not given a level',
      (tester) async {
    await _show(
      tester,
      await _provider([
        ..._days(from: 1, to: 10, perDay: (_) => 1),
        ..._days(from: 32, to: 61, perDay: (_) => 3),
      ]),
    );
    expect(_figures(tester), hasLength(1));
    expect(
      tester.getSemantics(find.byType(LevelVine)).label,
      allOf(contains('about 3'), isNot(contains('about 1'))),
    );
  });

  testWidgets('a busy first day back stays inside the chart', (tester) async {
    // One line per four weeks on a phone: the last one averages the busy day
    // away.
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _show(
      tester,
      await _provider([
        ..._days(from: 1, to: 1, perDay: (_) => 4),
        ..._days(from: 23, to: 1222, perDay: (_) => 1),
      ]),
    );
    for (final call in _vine(tester).calls) {
      if (call.memberName != #drawPath) continue;
      final path = call.positionalArguments[0] as Path;
      expect(path.getBounds().top, greaterThanOrEqualTo(0));
    }
  });

  testWidgets('a level that ended is named over its own days', (tester) async {
    // Thirty days, then sixty empty ones.
    await _show(
      tester,
      await _provider(_days(from: 61, to: 90, perDay: (_) => 3)),
    );
    final width = tester.getSize(find.byType(LevelVine)).width;
    expect(_figures(tester).single.dx, lessThan(width / 3));
  });

  testWidgets('touching the vine reads out one week', (tester) async {
    await tester.pumpWidget(
      _harness(await _provider(_days(from: 1, to: 700, perDay: (_) => 4))),
    );
    await tester.pumpAndSettle();
    expect(find.text('Doses a day, one line per week'), findsOneWidget);
    await tester.tapAt(tester.getCenter(find.byType(LevelVine)));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('4 doses a day, 10 g a day'),
      findsOneWidget,
    );
  });

  testWidgets('a week cut by a break says which days its average left out',
      (tester) async {
    await tester.pumpWidget(
      _harness(
        await _provider(
          // The newest week: one day of four doses, then six empty ones.
          _days(from: 7, to: 700, perDay: (_) => 4),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final vine = tester.getRect(find.byType(LevelVine));
    await tester.tapAt(Offset(vine.right - 2, vine.center.dy));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('10 g a day, leaving out 6 empty days'),
      findsOneWidget,
    );
  });

  testWidgets('rings that skip a break say so', (tester) async {
    await tester.pumpWidget(
      _harness(
        await _provider([
          ..._days(from: 1, to: 28, perDay: (_) => 4),
          ..._days(from: 36, to: 80, perDay: (_) => 4),
        ]),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Four doses on 28 of the last 28 days'), findsOneWidget);
    expect(find.textContaining('28 days before those, breaks left out.'), findsOneWidget);
  });

  testWidgets('the oldest line owns up to being longer than a week',
      (tester) async {
    // 367 days: 52 weeks counted back from yesterday, and three days over.
    await tester.pumpWidget(
      _harness(await _provider(_days(from: 1, to: 367, perDay: (_) => 4))),
    );
    await tester.pumpAndSettle();
    expect(find.text('Doses a day, one line per week'), findsOneWidget);
    final vine = tester.getRect(find.byType(LevelVine));
    await tester.tapAt(Offset(vine.left + 4, vine.center.dy));
    await tester.pumpAndSettle();
    expect(find.textContaining('10 days from'), findsOneWidget);
  });

  testWidgets('the history link opens the history', (tester) async {
    await tester.pumpWidget(
      _harness(await _provider(_days(from: 1, to: 20, perDay: (_) => 2))),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('stats-history')));
    await tester.pumpAndSettle();
    expect(find.byType(ReportScreen), findsOneWidget);
  });

  testWidgets('one strain carrying the month is named', (tester) async {
    final provider = await _provider([
      ..._days(from: 1, to: 29, perDay: (_) => 4),
      ..._days(from: 1, to: 29, perDay: (_) => 1, strainId: 'strain-2'),
    ]);
    await tester.pumpWidget(_harness(provider));
    await tester.pumpAndSettle();

    expect(find.text('MD'), findsOneWidget);
    expect(find.text('BALI'), findsOneWidget);
    expect(find.text('Two strains, mostly MD'), findsOneWidget);
  });

  testWidgets('every range option owns a 48dp tap target', (tester) async {
    final provider = await _provider(
      _days(from: 1, to: 40, perDay: (_) => 4),
    );
    await tester.pumpWidget(_harness(provider));
    await tester.pumpAndSettle();

    for (final label in ['30d', '90d', 'All']) {
      final target = find.ancestor(
        of: find.text(label),
        matching: find.byType(InkWell),
      );
      expect(target, findsOneWidget, reason: '$label has no InkWell target');
      final size = tester.getSize(target);
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    }
  });

  testWidgets('rotation bars fill their share of a 0-100% track',
      (tester) async {
    final provider = await _provider([
      ..._days(from: 1, to: 29, perDay: (_) => 4),
      ..._days(from: 1, to: 29, perDay: (_) => 1, strainId: 'strain-2'),
    ]);
    await tester.pumpWidget(_harness(provider));
    await tester.pumpAndSettle();

    // MD logged 4x the grams of BALI across the same days: 80% vs 20%.
    // The painter's input IS the share — a bar scaled to the heaviest
    // strain would hand it 1.0 here.
    final painters = tester
        .widgetList<CustomPaint>(
          find.byWidgetPredicate(
            (w) => w is CustomPaint && w.painter is ShareBarPainter,
          ),
        )
        .map((w) => w.painter! as ShareBarPainter)
        .toList();
    expect(painters, hasLength(2));
    expect(
      painters.map((p) => p.share),
      [closeTo(0.8, 1e-6), closeTo(0.2, 1e-6)],
    );
  });
}
