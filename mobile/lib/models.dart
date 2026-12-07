import 'dart:convert';

const slots = ['breakfast', 'lunch', 'snack', 'dinner'];
const allergenOptions = [
  'dairy', 'gluten', 'peanut', 'tree_nut', 'sesame', 'soy', 'egg', 'fish', 'shellfish', 'mustard'
];
const dietOptions = ['none', 'vegetarian', 'eggetarian', 'vegan', 'jain'];
const goalOptions = ['general_wellness', 'maintain', 'lose', 'gain'];
const doshaOptions = ['vata', 'pitta', 'kapha'];

String slotForTime(DateTime t) {
  final h = t.hour + t.minute / 60;
  if (h < 10.5) return 'breakfast';
  if (h < 15) return 'lunch';
  if (h < 18.5) return 'snack';
  return 'dinner';
}

String pretty(String s) => s.isEmpty ? s : (s[0].toUpperCase() + s.substring(1)).replaceAll('_', ' ');

class Food {
  final String id, name, serving, category, nutritionSource;
  final List<String> aliases, slots, allergens, contains;
  final double kcal, protein, carbs, fat, fiber;

  Food.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        name = j['name'],
        serving = j['serving'],
        category = j['category'],
        nutritionSource = j['nutrition_source'] ?? 'approx-unverified',
        aliases = List<String>.from(j['aliases'] ?? []),
        slots = List<String>.from(j['slots'] ?? []),
        allergens = List<String>.from(j['allergens'] ?? []),
        contains = List<String>.from(j['contains'] ?? []),
        kcal = (j['kcal'] as num).toDouble(),
        protein = (j['protein_g'] as num).toDouble(),
        carbs = (j['carbs_g'] as num).toDouble(),
        fat = (j['fat_g'] as num).toDouble(),
        fiber = (j['fiber_g'] as num).toDouble();

  bool matches(String q) {
    final s = q.toLowerCase();
    return name.toLowerCase().contains(s) || aliases.any((a) => a.toLowerCase().contains(s));
  }
}

class MealLog {
  final int? id;
  final String foodId, slot;
  final double servings;
  final DateTime eatenAt;

  MealLog({this.id, required this.foodId, required this.slot, required this.servings, required this.eatenAt});

  Map<String, dynamic> toDb() =>
      {'food_id': foodId, 'slot': slot, 'servings': servings, 'eaten_at': eatenAt.toIso8601String()};

  factory MealLog.fromDb(Map<String, dynamic> r) => MealLog(
      id: r['id'] as int,
      foodId: r['food_id'] as String,
      slot: r['slot'] as String,
      servings: (r['servings'] as num).toDouble(),
      eatenAt: DateTime.parse(r['eaten_at'] as String));

  Map<String, dynamic> toApi() =>
      {'food_id': foodId, 'servings': servings, 'slot': slot, 'eaten_at': _localIso(eatenAt)};
}

/// Local time without offset: the backend treats times as the user's local clock.
String _localIso(DateTime t) => t.toIso8601String().split('.').first;
String localIso(DateTime t) => _localIso(t);

class Nutrients {
  double kcal = 0, protein = 0, carbs = 0, fat = 0, fiber = 0;
  Nutrients();
  Nutrients.fromJson(Map<String, dynamic> j)
      : kcal = (j['kcal'] as num).toDouble(),
        protein = (j['protein_g'] as num).toDouble(),
        carbs = (j['carbs_g'] as num).toDouble(),
        fat = (j['fat_g'] as num).toDouble(),
        fiber = (j['fiber_g'] as num).toDouble();

  void add(Food f, double servings) {
    kcal += f.kcal * servings;
    protein += f.protein * servings;
    carbs += f.carbs * servings;
    fat += f.fat * servings;
    fiber += f.fiber * servings;
  }
}

class Profile {
  String name;
  String goal;
  int dailyKcal;
  int proteinG;
  List<String> allergies;
  String diet;
  List<String> prakriti;
  List<String> avoidFoods;

  Profile({
    this.name = '',
    this.goal = 'general_wellness',
    this.dailyKcal = 2000,
    this.proteinG = 60,
    List<String>? allergies,
    this.diet = 'none',
    List<String>? prakriti,
    List<String>? avoidFoods,
  })  : allergies = allergies ?? [],
        prakriti = prakriti ?? [],
        avoidFoods = avoidFoods ?? [];

  Map<String, dynamic> toJson() => {
        'name': name,
        'goal': goal,
        'daily_kcal_target': dailyKcal,
        'protein_g_target': proteinG,
        'allergies': allergies,
        'diet': diet,
        'prakriti': prakriti,
        'avoid_foods': avoidFoods,
      };

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
        name: j['name'] ?? '',
        goal: j['goal'] ?? 'general_wellness',
        dailyKcal: j['daily_kcal_target'] ?? 2000,
        proteinG: j['protein_g_target'] ?? 60,
        allergies: List<String>.from(j['allergies'] ?? []),
        diet: j['diet'] ?? 'none',
        prakriti: List<String>.from(j['prakriti'] ?? []),
        avoidFoods: List<String>.from(j['avoid_foods'] ?? []),
      );

  String encode() => jsonEncode(toJson());
}
