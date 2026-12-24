import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'providers/kratom_provider.dart';
import 'providers/theme_provider.dart';
import 'theme/app_theme.dart';
import 'screens/home_screen.dart';
import 'screens/manage_screen.dart';
import 'screens/stats_screen.dart';
import 'screens/strains_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  // Prefs are loaded after [runApp] so a platform failure can render
  // [_ErrorScreen] instead of dying on a pre-widget exception.
  runApp(const AppBootstrap());
}

/// Shown when startup prefs or [KratomProvider.create] fails.
/// Without this the [FutureBuilder] would spin forever.
class _ErrorScreen extends StatelessWidget {
  const _ErrorScreen({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Herbal Tracker+',
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 48),
                const SizedBox(height: 16),
                Text(
                  'Failed to start',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  '$error',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class AppBootstrap extends StatefulWidget {
  const AppBootstrap({super.key, this.prefs, this.loadPrefs});

  /// Test seam: skip [SharedPreferences.getInstance] when already loaded.
  final SharedPreferences? prefs;

  /// Test seam: force a failing prefs load without going through the plugin.
  @visibleForTesting
  final Future<SharedPreferences> Function()? loadPrefs;

  @override
  State<AppBootstrap> createState() => _AppBootstrapState();
}

class _AppBootstrapState extends State<AppBootstrap> {
  late final Future<({ThemeProvider theme, KratomProvider kratom})> _boot =
      _load();

  Future<({ThemeProvider theme, KratomProvider kratom})> _load() async {
    final prefs = widget.prefs ??
        await (widget.loadPrefs ?? SharedPreferences.getInstance)();
    return (
      theme: ThemeProvider(prefs),
      kratom: await KratomProvider.create(prefs),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<({ThemeProvider theme, KratomProvider kratom})>(
      future: _boot,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _ErrorScreen(error: snapshot.error!);
        }
        if (!snapshot.hasData) {
          return MaterialApp(
            title: 'Herbal Tracker+',
            theme: ThemeProvider.darkTheme,
            home: const _LoadingScreen(),
          );
        }
        final boot = snapshot.requireData;
        return MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: boot.theme),
            ChangeNotifierProvider.value(value: boot.kratom),
          ],
          child: const MyApp(),
        );
      },
    );
  }
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: CircularProgressIndicator()),
    );
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Select only isReady: listening to the whole KratomProvider rebuilt
    // MaterialApp on every dose, edit and Home page swipe.
    final isReady = context.select<KratomProvider, bool>((p) => p.isReady);
    return Consumer<ThemeProvider>(
      builder: (context, themeProvider, child) {
        return MaterialApp(
          title: 'Herbal Tracker+',
          theme: ThemeProvider.lightTheme,
          darkTheme: ThemeProvider.darkTheme,
          themeMode: themeProvider.themeMode,
          builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
            value: _systemBars(context),
            child: child!,
          ),
          home: isReady ? const MainScreen() : const _LoadingScreen(),
        );
      },
    );
  }
}

/// Status and navigation bar ink that follows the app's theme rather than the
/// phone's. Only screens with a Material app bar set this for themselves, so
/// Home and Strains could show white icons on paper.
SystemUiOverlayStyle _systemBars(BuildContext context) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  final ink = dark ? Brightness.light : Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: ink,
    statusBarBrightness: dark ? Brightness.dark : Brightness.light,
    systemNavigationBarColor: context.c.surfaceRaised,
    systemNavigationBarIconBrightness: ink,
    systemNavigationBarContrastEnforced: false,
  );
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen>
    with SingleTickerProviderStateMixin {
  int _selectedIndex = 0;

  static const List<Widget> _screens = [
    HomeScreen(),
    StrainsScreen(),
    StatsScreen(),
    ManageScreen(),
  ];

  /// Tabs built so far. Each is built on its first visit and then kept, so
  /// coming back finds the same scroll position, day and range, with nothing
  /// to rebuild.
  final _visited = <int>{0};

  /// The arriving tab fades up from the page they all share.
  late final AnimationController _arrival = AnimationController(
    vsync: this,
    duration: AppMotion.fast,
    value: 1,
  );

  void _onItemTapped(int index) {
    if (index == _selectedIndex) return;
    HapticFeedback.selectionClick();
    setState(() {
      _selectedIndex = index;
      _visited.add(index);
    });
    if (AppMotion.reduced(context)) {
      _arrival.value = 1;
    } else {
      _arrival.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _arrival.dispose();
    super.dispose();
  }

  Widget _tab(int index) {
    if (!_visited.contains(index)) return const SizedBox.shrink();
    final shown = index == _selectedIndex;
    return Offstage(
      offstage: !shown,
      child: TickerMode(
        enabled: shown,
        child: ExcludeFocus(
          excluding: !shown,
          child: FadeTransition(
            opacity: shown ? _arrival : kAlwaysCompleteAnimation,
            child: RepaintBoundary(child: _screens[index]),
          ),
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    // Once per launch: if storage reported load problems, say so where the
    // person is, before they log a day of doses without knowing.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final warnings = context.read<KratomProvider>().loadWarnings;
      if (warnings.isEmpty) return;
      // A banner, not a snackbar: it stays until acknowledged, and it sits
      // outside the snackbar queue, so logging a dose neither dismisses it
      // nor waits behind it.
      final messenger = ScaffoldMessenger.of(context);
      final c = context.c;
      messenger.showMaterialBanner(
        MaterialBanner(
          backgroundColor: c.surfaceRaised,
          dividerColor: c.hairline,
          leading: Icon(Icons.warning_amber_rounded, color: c.caution),
          content: Text(
            'Some saved data could not be loaded. Details in Manage.',
            style: TextStyle(fontFamily: AppType.sans, color: c.textPrimary),
          ),
          actions: [
            TextButton(
              onPressed: messenger.hideCurrentMaterialBanner,
              child: const Text('Dismiss'),
            ),
            TextButton(
              onPressed: () {
                messenger.hideCurrentMaterialBanner();
                _onItemTapped(3);
              },
              child: const Text('Open'),
            ),
          ],
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return _BehindKeyboard(
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [for (var i = 0; i < _screens.length; i++) _tab(i)],
        ),
        bottomNavigationBar: _TabBar(
          selectedIndex: _selectedIndex,
          onSelected: _onItemTapped,
        ),
      ),
    );
  }
}

/// Every text field in the app is in a sheet, which makes its own room for
/// the keyboard. The screens underneath are dimmed and out of reach, so they
/// are told nothing about it: otherwise the whole of Home is squeezed and
/// laid out again on each frame of the keyboard's slide.
class _BehindKeyboard extends StatelessWidget {
  const _BehindKeyboard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(
        viewInsets: media.viewInsets.copyWith(bottom: 0),
        // The keyboard also swallows the bottom inset; put it back.
        padding: media.padding.copyWith(bottom: media.viewPadding.bottom),
      ),
      child: child,
    );
  }
}

/// The tab bar, drawn rather than Material's: no pill. The active tab is ink
/// with a short rule under its label; the others are muted.
class _TabBar extends StatelessWidget {
  const _TabBar({required this.selectedIndex, required this.onSelected});

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static const _tabs = [
    (icon: Icons.home_outlined, active: Icons.home, label: 'Home'),
    (icon: Icons.spa_outlined, active: Icons.spa, label: 'Strains'),
    (icon: Icons.bar_chart_outlined, active: Icons.bar_chart, label: 'Stats'),
    (icon: Icons.tune_outlined, active: Icons.tune, label: 'Manage'),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        border: Border(top: BorderSide(color: c.hairline)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 66,
          child: Row(
            children: [
              for (var i = 0; i < _tabs.length; i++)
                Expanded(
                  child: _TabItem(
                    icon: _tabs[i].icon,
                    active: _tabs[i].active,
                    label: _tabs[i].label,
                    selected: i == selectedIndex,
                    onTap: () => onSelected(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({
    required this.icon,
    required this.active,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData active;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final ink = selected ? c.textPrimary : c.textTertiary;
    final duration =
        AppMotion.reduced(context) ? Duration.zero : AppMotion.fast;
    return Semantics(
      button: true,
      selected: selected,
      child: InkResponse(
        onTap: onTap,
        radius: 32,
        // The bar is a fixed 66px; past 1.5x a label pushes the dot out.
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.5,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedSwitcher(
                duration: duration,
                child: Icon(
                  selected ? active : icon,
                  key: ValueKey(selected),
                  size: 23,
                  color: selected ? c.accent : ink,
                ),
              ),
              const SizedBox(height: 3),
              AnimatedDefaultTextStyle(
                duration: duration,
                style: TextStyle(
                  fontFamily: AppType.sans,
                  fontSize: 12,
                  letterSpacing: 0.2,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: ink,
                ),
                child: Text(label),
              ),
              const SizedBox(height: 4),
              AnimatedContainer(
                duration: duration,
                curve: AppMotion.emphasized,
                width: selected ? 16 : 4,
                height: 3,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(2),
                  color: selected ? c.accent : Colors.transparent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
