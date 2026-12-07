import 'package:flutter/material.dart';

import 'screens/next_meal_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/today_screen.dart';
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
      theme: ThemeData(colorSchemeSeed: const Color(0xFF5B8C3A), useMaterial3: true),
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
  late int _tab = widget.store.hasProfile ? 0 : 2; // first run: start on Profile

  @override
  Widget build(BuildContext context) {
    final pages = [
      TodayScreen(store: widget.store, onSuggest: () => setState(() => _tab = 1)),
      NextMealScreen(store: widget.store),
      ProfileScreen(store: widget.store, onSaved: () => setState(() => _tab = 0)),
    ];
    return Scaffold(
      body: SafeArea(child: pages[_tab]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.today_outlined), selectedIcon: Icon(Icons.today), label: 'Today'),
          NavigationDestination(
              icon: Icon(Icons.restaurant_menu_outlined), selectedIcon: Icon(Icons.restaurant_menu), label: 'Next meal'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
    );
  }
}
