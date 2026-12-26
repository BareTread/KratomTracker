// Dev tool, not an assertion. Renders the whole Stats page, top to bottom, for
// the kinds of log it has to be honest about.
//
//   flutter test test/tools/render_stats_test.dart --dart-define=SHOTS_DIR=/abs/dir
//   -> <SHOTS_DIR>/stats_<dark|light>_<story>_<range>.png
//
// --dart-define=TEXT_SCALE=2.0 renders at that system font scale. An overflow
// fails the run.

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kratom_tracker_plus/providers/kratom_provider.dart';
import 'package:kratom_tracker_plus/providers/theme_provider.dart';
import 'package:kratom_tracker_plus/screens/stats_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tool_fonts.dart';

const _outDir = String.fromEnvironment('SHOTS_DIR', defaultValue: 'build/shots');
final _textScale =
    double.parse(const String.fromEnvironment('TEXT_SCALE', defaultValue: '1'));

const _shelf = [
  ('RMD', 'Red Malay', 0xFFC62828),
  ('YB', 'Yellow Borneo', 0xFFFFD54F),
  ('WH', 'White Horn', 0xFF90A4AE),
  ('GBG', 'Green Balance', 0xFF43A047),
  ('SR', 'Super Red', 0xFFE53935),
  ('RBoK', 'Red Borneo', 0xFFC94F4F),
  ('GMD', 'Green Maeng Da', 0xFF4CAF6A),
  ('WMDP', 'White Maeng Da', 0xFFBFC7CC),
  ('RI', 'Red Indo', 0xFFB71C1C),
  ('GTT', 'Gold Thai', 0xFFFFB300),
  ('GK', 'Green Kali', 0xFF2E7D32),
];

typedef _Story = ({
  int days,
  double Function(int ago) level,
  double Function(int ago) size,
  bool Function(int ago) empty,
  bool today,
});

bool _never(int _) => false;
double _full(int _) => 4;

final _stories = <String, _Story>{
  // Three a day, then four; a week away and a month away on the way.
  'rise': (
    days: 430,
    level: (ago) => ago > 150 ? 3.05 : 4.05,
    size: _full,
    empty: (ago) => (ago > 330 && ago <= 353) || (ago > 220 && ago <= 227),
    today: true,
  ),
  'fall': (
    days: 260,
    level: (ago) => ago > 60 ? 5.0 : 3.5,
    size: _full,
    empty: _never,
    today: true,
  ),
  // The count holds, the scale does not.
  'taper': (
    days: 120,
    level: (_) => 4,
    size: (ago) => ago > 60 ? 4 : 3 + ago / 60,
    empty: _never,
    today: true,
  ),
  'silent': (
    days: 200,
    level: (_) => 3,
    size: _full,
    empty: (ago) => ago <= 9,
    today: false,
  ),
  // Three weeks away, ten days back: too few to call a level.
  'back': (
    days: 90,
    level: (ago) => ago > 31 ? 3 : 1,
    size: _full,
    empty: (ago) => ago > 10 && ago <= 31,
    today: true,
  ),
  'new': (
    days: 9,
    level: (_) => 3,
    size: _full,
    empty: _never,
    today: true,
  ),
  'dayone': (
    days: 0,
    level: (_) => 3,
    size: _full,
    empty: _never,
    today: true,
  ),
};

void main() {
  for (final story in _stories.keys) {
    for (final dark in [true, false]) {
      testWidgets('$story ${dark ? 'dark' : 'light'}', (tester) async {
        await _shoot(tester, story, dark: dark);
      });
    }
  }
}

List<Map<String, Object>> _doses(_Story story) {
  final rng = Random(11);
  final now = DateTime.now();
  final doses = <Map<String, Object>>[];
  var carry = 0.0;
  for (var ago = story.days; ago >= 0; ago--) {
    if (ago == 0 && !story.today) continue;
    if (story.empty(ago)) continue;
    // Neighbouring days resemble each other a little, as real ones do.
    carry = 0.35 * carry + (rng.nextDouble() - 0.5) * 1.5;
    final count = max(1, (story.level(ago) + carry).round());
    final wake = 7.4 + (rng.nextDouble() - 0.5) * 1.6;
    final bed = 22.3 + (rng.nextDouble() - 0.5) * 2.4;
    for (var i = 0; i < count; i++) {
      final hour = count == 1
          ? wake + 3
          : wake + (bed - wake) * i / (count - 1) +
              (i == 0 || i == count - 1 ? 0 : (rng.nextDouble() - 0.5) * 1.8);
      final at = DateTime(now.year, now.month, now.day - ago)
          .add(Duration(minutes: (hour * 60).round()));
      if (at.isAfter(now)) continue;
      final strain =
          rng.nextDouble() < 0.5 ? rng.nextInt(4) : rng.nextInt(_shelf.length);
      doses.add({
        'id': 'd${doses.length}',
        'strainId': 's$strain',
        'amount':
            ((story.size(ago) + (rng.nextDouble() - 0.5) * 0.4) * 10).round() /
                10,
        'timestamp': at.toIso8601String(),
      });
    }
  }
  // Run in the small hours, a log that begins today would be empty.
  if (doses.isEmpty) {
    doses.add({
      'id': 'd0',
      'strainId': 's0',
      'amount': 4.0,
      'timestamp': now.toIso8601String(),
    });
  }
  return doses;
}

Future<void> _shoot(
  WidgetTester tester,
  String name, {
  required bool dark,
}) async {
  await loadToolFonts();
  SharedPreferences.setMockInitialValues({
    'strains': jsonEncode([
      for (final (i, strain) in _shelf.indexed)
        {
          'id': 's$i',
          'name': strain.$2,
          'code': strain.$1,
          'color': strain.$3,
          'icon': const ['plant', 'flower', 'leaf', 'natural', 'sprout'][i % 5],
        },
    ]),
    'dosages': jsonEncode(_doses(_stories[name]!)),
  });
  final provider =
      await KratomProvider.create(await SharedPreferences.getInstance());

  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = Size(780, 8000 * _textScale);
  addTearDown(tester.view.reset);

  final key = GlobalKey();
  await tester.pumpWidget(
    ChangeNotifierProvider<KratomProvider>.value(
      value: provider,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: dark ? ThemeProvider.darkTheme : ThemeProvider.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: true,
            textScaler: TextScaler.linear(_textScale),
          ),
          child: child!,
        ),
        home: RepaintBoundary(
          key: key,
          child: const Scaffold(body: StatsScreen()),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();

  Future<void> save(String range) async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final list = find.byKey(const Key('stats-history'));
    final height = tester.getBottomLeft(list).dy + 24;
    final bytes = await tester.runAsync(() async {
      final whole = await boundary.toImage(pixelRatio: 1.5);
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawImage(whole, Offset.zero, Paint());
      final cut = await recorder
          .endRecording()
          .toImage(whole.width, min(whole.height, (height * 1.5).ceil()));
      return cut.toByteData(format: ui.ImageByteFormat.png);
    });
    Directory(_outDir).createSync(recursive: true);
    File('$_outDir/stats_${dark ? 'dark' : 'light'}_${name}_$range.png')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  }

  await save('30d');
  if (name != 'rise') return;
  for (final range in ['90d', 'All']) {
    await tester.tap(find.text(range));
    await tester.pumpAndSettle();
    await save(range);
  }
}
