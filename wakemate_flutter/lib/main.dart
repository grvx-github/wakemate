import 'package:flutter/material.dart';
import 'data/app_state.dart';
import 'data/puzzle.dart';
import 'services/alarm_service.dart';
import 'services/chesscom.dart';
import 'ui/app_env.dart';
import 'ui/home_screen.dart';
import 'ui/history_screen.dart';
import 'ui/onboarding_screen.dart';
import 'ui/progress_screen.dart';
import 'ui/settings_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState();
  await state.load();
  final alarms = AlarmService();
  await alarms.init();
  final env = AppEnv(state: state, alarms: alarms, puzzles: AssetPuzzleSource(), chessCom: ChessComClient());
  alarms.listen(env.handleRing);
  runApp(AppScope(env: env, child: WakeMateApp(env: env)));
}

class WakeMateApp extends StatefulWidget {
  final AppEnv env;
  const WakeMateApp({super.key, required this.env});
  @override
  State<WakeMateApp> createState() => _WakeMateAppState();
}

class _WakeMateAppState extends State<WakeMateApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onForeground());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _onForeground();
  }

  Future<void> _onForeground() async {
    final env = widget.env;
    await env.checkRinging();
    if (env.state.profile != null) {
      await env.alarms.syncAll(env.state.alarms); // keeps the 7-day look-ahead full
      await env.refreshChessCom();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'WakeMate',
      navigatorKey: widget.env.navigatorKey,
      theme: WM.light(),
      darkTheme: WM.dark(),
      debugShowCheckedModeBanner: false,
      home: ListenableBuilder(
        listenable: widget.env.state,
        builder: (context, _) => widget.env.state.profile == null ? const OnboardingScreen() : const MainTabs(),
      ),
    );
  }
}

class MainTabs extends StatefulWidget {
  const MainTabs({super.key});
  @override
  State<MainTabs> createState() => _MainTabsState();
}

class _MainTabsState extends State<MainTabs> {
  int _tab = 0;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _tab, children: const [
        HomeScreen(),
        ProgressScreen(),
        HistoryScreen(),
        SettingsScreen(),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.wb_sunny_outlined), selectedIcon: Icon(Icons.wb_sunny), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.show_chart), label: 'Progress'),
          NavigationDestination(icon: Icon(Icons.history), label: 'History'),
          NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Settings'),
        ],
      ),
    );
  }
}
