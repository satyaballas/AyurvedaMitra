import 'package:flutter/material.dart';

import 'screens/log_meal_screen.dart';
import 'screens/next_meal_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/today_screen.dart';
import 'screens/trends_screen.dart';
import 'store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await Store.open();
  runApp(AyurvedaMitraApp(store: store));
}

class AyurvedaMitraApp extends StatelessWidget {
  const AyurvedaMitraApp({super.key, required this.store});
  final Store store;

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
      home: HomeShell(store: store),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.store});
  final Store store;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late int _tab = widget.store.hasProfile ? 0 : 4; // first run: start on Profile

  void _go(int i) => setState(() => _tab = i);

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    final pages = [
      TodayScreen(store: s, onLog: () => _go(1), onSuggest: () => _go(2)),
      LogMealScreen(store: s, onSaved: () => _go(0)),
      NextMealScreen(store: s, onLogged: () => _go(0)),
      TrendsScreen(store: s),
      ProfileScreen(store: s, onSaved: () => _go(0)),
    ];
    return Scaffold(
      body: SafeArea(child: KeyedSubtree(key: ValueKey(_tab), child: pages[_tab])),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _go,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.donut_large_outlined), selectedIcon: Icon(Icons.donut_large), label: 'Today'),
          NavigationDestination(icon: Icon(Icons.add_a_photo_outlined), selectedIcon: Icon(Icons.add_a_photo), label: 'Log'),
          NavigationDestination(icon: Icon(Icons.auto_awesome_outlined), selectedIcon: Icon(Icons.auto_awesome), label: 'Suggest'),
          NavigationDestination(icon: Icon(Icons.bar_chart_outlined), selectedIcon: Icon(Icons.bar_chart), label: 'Trends'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
    );
  }
}
