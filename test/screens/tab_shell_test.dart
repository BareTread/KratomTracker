import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kratom_tracker_plus/domain/date_utils.dart';
import 'package:kratom_tracker_plus/main.dart';
import 'package:kratom_tracker_plus/providers/kratom_provider.dart';
import 'package:kratom_tracker_plus/providers/theme_provider.dart';
import 'package:kratom_tracker_plus/screens/home_screen.dart';
import 'package:kratom_tracker_plus/screens/stats/stats_when.dart';
import 'package:kratom_tracker_plus/theme/app_theme.dart';
import 'package:kratom_tracker_plus/widgets/when_visible.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('tabs keep their place when you come back', (tester) async {
    await _pumpApp(tester);

    await tester.tap(find.byTooltip('Previous week'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-today-pill')), findsOneWidget);
    final home = tester.state(find.byType(HomeScreen));

    await tester.tap(find.text('Stats'));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsNothing);
    expect(find.byKey(const Key('home-fab')), findsNothing);
    final ninety = find.text('90d');
    await tester.scrollUntilVisible(
      ninety,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(ninety);
    await tester.pumpAndSettle();
    // 90d draws the plate where 30d draws one sprig a day.
    expect(find.byType(DosePlate), findsOneWidget);
    final place = tester.getTopLeft(ninety);

    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(HomeScreen)), same(home));
    expect(find.byKey(const Key('home-today-pill')), findsOneWidget);

    await tester.tap(find.text('Stats'));
    await tester.pumpAndSettle();
    expect(find.byType(DosePlate), findsOneWidget, reason: 'still on 90d');
    expect(tester.getTopLeft(ninety), place, reason: 'still scrolled there');
  });

  testWidgets('one haptic per day change and per tab, none for a repeat',
      (tester) async {
    final haptics = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          haptics.add(call.arguments);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await _pumpApp(tester);
    haptics.clear();

    await tester.tap(find.byTooltip('Previous week'));
    await tester.pumpAndSettle();
    expect(haptics, ['HapticFeedbackType.selectionClick']);

    haptics.clear();
    await tester.tap(find.text('Strains'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(InkResponse),
        matching: find.text('Strains'),
      ),
    );
    await tester.pumpAndSettle();
    expect(haptics, ['HapticFeedbackType.selectionClick']);
  });

  testWidgets('status bar icons follow the app theme', (tester) async {
    for (final dark in [true, false]) {
      await _pumpApp(tester, dark: dark);
      final region = tester
          .widgetList<AnnotatedRegion<SystemUiOverlayStyle>>(
            find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
          )
          .first;
      expect(
        region.value.statusBarIconBrightness,
        dark ? Brightness.light : Brightness.dark,
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the FAB menu leaves as well as arrives', (tester) async {
    await _pumpApp(tester, still: false);
    final pill = find.byKey(const Key('home-fab-add-strain'));

    await tester.longPress(find.byKey(const Key('home-fab')));
    await tester.pump();
    await tester.pump(AppMotion.normal);
    expect(pill, findsOneWidget);

    await tester.tap(find.byKey(const Key('home-fab')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(pill, findsOneWidget, reason: 'still on its way out');
    // On its way out it can no longer be pressed.
    expect(pill.hitTestable(), findsNothing);
    await tester.pump(AppMotion.fast);
    await tester.pump();
    expect(pill, findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a hidden subtree waits, then catches up', (tester) async {
    final count = ValueNotifier(0);
    var builds = 0;
    Widget host({required bool shown}) => MaterialApp(
          home: ChangeNotifierProvider.value(
            value: count,
            child: TickerMode(
              enabled: shown,
              child: WhenVisible(
                builder: (context) {
                  builds++;
                  return Text('${context.watch<ValueNotifier<int>>().value}');
                },
              ),
            ),
          ),
        );
    await tester.pumpWidget(host(shown: true));
    await tester.pumpWidget(host(shown: false));
    final before = builds;
    count.value = 7;
    await tester.pump();
    expect(builds, before);
    await tester.pumpWidget(host(shown: true));
    expect(find.text('7'), findsOneWidget);
  });

  testWidgets('a swipe finds the next day already built', (tester) async {
    await _pumpApp(tester);
    for (var i = 0; i < 2; i++) {
      final shown = tester.elementList(_days).toSet();
      final drag = await tester.startGesture(const Offset(100, 500));
      await drag.moveBy(const Offset(30, 0));
      await tester.pump();
      await drag.moveBy(const Offset(30, 0));
      await tester.pump();
      expect(tester.elementList(_days).toSet().difference(shown), isEmpty);
      await drag.moveBy(const Offset(240, 0));
      await tester.pump();
      await drag.up();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('the keyboard moves the sheet, not the screen behind it',
      (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.byKey(const Key('home-fab')));
    await tester.pumpAndSettle();
    final home = tester.getRect(find.byType(HomeScreen));
    final fab = tester.getRect(find.byKey(const Key('home-fab')));
    final footer = find.byKey(const Key('add-dose-footer'));
    final before = tester.getRect(footer);

    // Rows untouched by the slide are the same widgets, not rebuilt copies.
    final row = find.byKey(const Key('dose-strain-strain-1'));
    var rebuilds = 0;
    final rowElement = tester.element(row);
    debugOnRebuildDirtyWidget = (element, _) {
      if (element == rowElement) rebuilds++;
    };
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    for (var inset = 40.0; inset <= 280; inset += 40) {
      tester.view.viewInsets = FakeViewPadding(bottom: inset);
      await tester.pump();
    }
    debugOnRebuildDirtyWidget = null;

    expect(tester.getRect(find.byType(HomeScreen)), home);
    expect(tester.getRect(find.byKey(const Key('home-fab'))), fab);
    expect(tester.getRect(footer).bottom, before.bottom - 280);
    expect(rebuilds, 0);
  });

  test('paging between days leaves the data revision alone', () async {
    SharedPreferences.setMockInitialValues(_seed());
    final provider =
        await KratomProvider.create(await SharedPreferences.getInstance());
    final revision = provider.dataRevision;
    provider.setSelectedDate(addDays(DateTime.now(), -3));
    expect(provider.dataRevision, revision);
    await provider.addDosage('strain-1', 2, DateTime.now());
    expect(provider.dataRevision, greaterThan(revision));
  });
}

final _days = find.byWidgetPredicate(
  (widget) => widget.runtimeType.toString() == '_HomeDayPage',
  skipOffstage: false,
);

Map<String, Object> _seed() {
  final now = DateTime.now();
  return {
    'strains': jsonEncode([
      {
        'id': 'strain-1',
        'name': 'Test Strain',
        'code': 'TEST',
        'color': 0xFF4CAF50,
        'icon': 'Leaf',
      },
    ]),
    'dosages': jsonEncode([
      for (var i = 1; i < 40; i++)
        {
          'id': 'd$i',
          'strainId': 'strain-1',
          'amount': 2.5,
          'timestamp': DateTime(now.year, now.month, now.day - i, 9)
              .toIso8601String(),
        },
    ]),
  };
}

Future<void> _pumpApp(
  WidgetTester tester, {
  bool still = true,
  bool dark = true,
}) async {
  tester.view.physicalSize = const Size(400, 860);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  if (still) {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }
  SharedPreferences.setMockInitialValues({..._seed(), 'darkMode': dark});
  final prefs = await SharedPreferences.getInstance();
  final provider = await KratomProvider.create(prefs);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: ThemeProvider(prefs)),
        ChangeNotifierProvider.value(value: provider),
      ],
      child: const MyApp(),
    ),
  );
  await tester.pump(const Duration(seconds: 1));
  await tester.pump();
}
