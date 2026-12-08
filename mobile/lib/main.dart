import 'dart:async';

import 'package:flutter/material.dart';

import 'auth_service.dart';
import 'config.dart';
import 'screens/log_meal_screen.dart';
import 'screens/next_meal_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/sign_in_screen.dart';
import 'screens/today_screen.dart';
import 'screens/trends_screen.dart';
import 'store.dart';
import 'sync_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AuthService.init();
  final store = await Store.open();
  runApp(AyurvedaMitraApp(store: store, sync: SyncService(store)));
}

class AyurvedaMitraApp extends StatelessWidget {
  const AyurvedaMitraApp({super.key, required this.store, required this.sync});
  final Store store;
  final SyncService sync;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AyurvedaMitra',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF5B8C3A),
        useMaterial3: true,
        cardTheme: const CardThemeData(elevation: 0, margin: EdgeInsets.symmetric(vertical: 6)),
        scaffoldBackgroundColor: const Color(0xFFF8F6EF),
      ),
      // Slightly larger text everywhere, on top of the phone's own text-size setting, for easy reading.
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: TextScaler.linear((mq.textScaler.scale(1) * 1.08).clamp(1.0, 1.6))),
          child: child!,
        );
      },
      home: AppGate(store: store, sync: sync),
    );
  }
}

/// Decides the first screen: sign in → set up (slides) → home.
class AppGate extends StatefulWidget {
  const AppGate({super.key, required this.store, required this.sync});
  final Store store;
  final SyncService sync;

  @override
  State<AppGate> createState() => _AppGateState();
}

class _AppGateState extends State<AppGate> {
  StreamSubscription<dynamic>? _auth;
  bool _wasSignedIn = AuthService.signedIn;

  @override
  void initState() {
    super.initState();
    if (AuthService.signedIn) unawaited(widget.sync.syncAll().then((_) => mounted ? setState(() {}) : null));
    // Tapping the link in the sign-in email opens the app and signs in here.
    _auth = AuthService.changes?.listen((_) {
      final now = AuthService.signedIn;
      if (now && !_wasSignedIn) unawaited(_afterSignIn());
      _wasSignedIn = now;
    });
  }

  @override
  void dispose() {
    _auth?.cancel();
    super.dispose();
  }

  Future<void> _afterSignIn() async {
    await widget.store.setSkippedSignIn(false);
    await widget.sync.syncAll(); // brings back the profile and history from a previous phone
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    if (AppConfig.hasSupabase && !AuthService.signedIn && !s.skippedSignIn) {
      return SignInScreen(
        onDone: _afterSignIn,
        onSkip: () async {
          await s.setSkippedSignIn(true);
          setState(() {});
        },
      );
    }
    if (!s.hasProfile || !s.profile.onboarded) {
      return OnboardingScreen(store: s, onDone: () => setState(() {}));
    }
    return HomeShell(store: s, sync: widget.sync, onSignedOut: () => setState(() {}));
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.store, required this.sync, required this.onSignedOut});
  final Store store;
  final SyncService sync;
  final VoidCallback onSignedOut;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  void _go(int i) => setState(() => _tab = i);

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    final pages = [
      TodayScreen(store: s, onLog: () => _go(1), onSuggest: () => _go(2)),
      LogMealScreen(store: s, onSaved: () => _go(0)),
      NextMealScreen(store: s, onLogged: () => _go(0)),
      TrendsScreen(store: s),
      ProfileScreen(store: s, sync: widget.sync, onSaved: () => _go(0), onSignedOut: widget.onSignedOut),
    ];
    return Scaffold(
      body: SafeArea(child: KeyedSubtree(key: ValueKey(_tab), child: pages[_tab])),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _go,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Today'),
          NavigationDestination(icon: Icon(Icons.add_circle_outline), selectedIcon: Icon(Icons.add_circle), label: 'Add meal'),
          NavigationDestination(icon: Icon(Icons.restaurant_menu_outlined), selectedIcon: Icon(Icons.restaurant_menu), label: 'What next'),
          NavigationDestination(icon: Icon(Icons.calendar_month_outlined), selectedIcon: Icon(Icons.calendar_month), label: 'My week'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Me'),
        ],
      ),
    );
  }
}
