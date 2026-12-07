import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'models.dart';

/// On-device storage: the food catalogue, your own dishes and meal logs live in SQLite, so logging
/// and daily totals work offline. The profile and settings live in shared preferences.
class Store {
  Store._(this._db, this._prefs, this.foods);

  final Database _db;
  final SharedPreferences _prefs;
  final Map<String, Food> foods;

  // Reaches the PC's backend through `adb reverse tcp:8000 tcp:8000` (USB, wireless debugging or emulator).
  // Without adb, set the PC's LAN address in Profile -> Server.
  static const defaultApiUrl = 'http://127.0.0.1:8000';

  static Future<Store> open() async {
    final db = await openDatabase(
      p.join(await getDatabasesPath(), 'ayurvedamitra.db'),
      version: 2,
      onCreate: (db, _) async {
        await db.execute('CREATE TABLE foods (id TEXT PRIMARY KEY, json TEXT NOT NULL)');
        await db.execute('CREATE TABLE meals (id INTEGER PRIMARY KEY AUTOINCREMENT, food_id TEXT NOT NULL, '
            'slot TEXT NOT NULL, servings REAL NOT NULL, eaten_at TEXT NOT NULL, photo_path TEXT)');
        await db.execute('CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT)');
        await db.execute('CREATE TABLE custom_foods (id TEXT PRIMARY KEY, json TEXT NOT NULL)');
      },
      onUpgrade: (db, oldVersion, _) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE meals ADD COLUMN photo_path TEXT');
          await db.execute('CREATE TABLE custom_foods (id TEXT PRIMARY KEY, json TEXT NOT NULL)');
        }
      },
    );
    await _seedCatalogue(db);
    final foods = <String, Food>{};
    for (final r in await db.query('foods')) {
      foods[r['id'] as String] = Food.fromJson(jsonDecode(r['json'] as String) as Map<String, dynamic>);
    }
    for (final r in await db.query('custom_foods')) {
      foods[r['id'] as String] = Food.fromJson(jsonDecode(r['json'] as String) as Map<String, dynamic>);
    }
    return Store._(db, await SharedPreferences.getInstance(), foods);
  }

  /// Load the bundled catalogue into SQLite when it is new or its version changed.
  static Future<void> _seedCatalogue(Database db) async {
    final raw = jsonDecode(await rootBundle.loadString('assets/foods.json')) as Map<String, dynamic>;
    final version = '${raw['catalogue_version']}';
    final current = await db.query('meta', where: 'key = ?', whereArgs: ['catalogue_version']);
    if (current.isNotEmpty && current.first['value'] == version) return;
    await db.transaction((txn) async {
      await txn.delete('foods');
      for (final f in raw['foods'] as List) {
        await txn.insert('foods', {'id': f['id'], 'json': jsonEncode(f)});
      }
      await txn.insert('meta', {'key': 'catalogue_version', 'value': version},
          conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  List<Food> get catalogue => foods.values.where((f) => !f.isCustom).toList()..sort((a, b) => a.name.compareTo(b.name));

  List<Food> get customFoods => foods.values.where((f) => f.isCustom).toList()..sort((a, b) => a.name.compareTo(b.name));

  List<Food> get foodList => foods.values.toList()..sort((a, b) => a.name.compareTo(b.name));

  Future<Food> saveCustomFood(Food f) async {
    await _db.insert('custom_foods', {'id': f.id, 'json': jsonEncode(f.toCustomJson())},
        conflictAlgorithm: ConflictAlgorithm.replace);
    foods[f.id] = f;
    return f;
  }

  Future<void> addMeal(MealLog m) => _db.insert('meals', m.toDb());

  Future<void> deleteMeal(int id) => _db.delete('meals', where: 'id = ?', whereArgs: [id]);

  Future<List<MealLog>> mealsBetween(DateTime start, DateTime end) async {
    final rows = await _db.query('meals',
        where: 'eaten_at >= ? AND eaten_at < ?',
        whereArgs: [start.toIso8601String(), end.toIso8601String()],
        orderBy: 'eaten_at');
    return rows.map(MealLog.fromDb).toList();
  }

  Future<List<MealLog>> mealsOn(DateTime day) {
    final start = DateTime(day.year, day.month, day.day);
    return mealsBetween(start, start.add(const Duration(days: 1)));
  }

  Nutrients totals(List<MealLog> meals) {
    final n = Nutrients();
    for (final m in meals) {
      final f = foods[m.foodId];
      if (f != null) n.add(f, m.servings);
    }
    return n;
  }

  /// Copy a picked photo into app storage so it survives cache clean-up.
  Future<String> keepPhoto(String path) async {
    final dir = Directory(p.join((await getApplicationDocumentsDirectory()).path, 'meal_photos'));
    await dir.create(recursive: true);
    final dest = p.join(dir.path, '${DateTime.now().millisecondsSinceEpoch}${p.extension(path)}');
    await File(path).copy(dest);
    return dest;
  }

  Profile get profile {
    final s = _prefs.getString('profile');
    return s == null ? Profile() : Profile.fromJson(jsonDecode(s) as Map<String, dynamic>);
  }

  Future<void> saveProfile(Profile p) => _prefs.setString('profile', p.encode());

  bool get hasProfile => _prefs.containsKey('profile');

  String get apiUrl => _prefs.getString('api_url') ?? defaultApiUrl;

  Future<void> setApiUrl(String url) => _prefs.setString('api_url', url.trim().replaceAll(RegExp(r'/+$'), ''));

  /// Shared secret sent as X-App-Token; must match AYURVEDAMITRA_APP_TOKEN on the server (empty = none).
  String get apiToken => _prefs.getString('api_token') ?? '';
  Future<void> setApiToken(String t) => _prefs.setString('api_token', t.trim());
}
