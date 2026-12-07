import 'dart:convert';

import 'package:flutter/material.dart';

const slots = ['breakfast', 'lunch', 'snack', 'dinner'];
const allergenOptions = [
  'dairy', 'gluten', 'peanut', 'tree_nut', 'sesame', 'soy', 'egg', 'fish', 'shellfish', 'mustard'
];
const dietOptions = ['none', 'vegetarian', 'eggetarian', 'vegan', 'jain'];
const goalOptions = ['general_wellness', 'maintain', 'lose', 'gain'];
const doshaOptions = ['vata', 'pitta', 'kapha'];
const rasas = ['sweet', 'sour', 'salty', 'pungent', 'bitter', 'astringent'];

const slotEmoji = {'breakfast': '🌅', 'lunch': '☀️', 'snack': '🍵', 'dinner': '🌙'};

String slotForTime(DateTime t) {
  final h = t.hour + t.minute / 60;
  if (h < 10.5) return 'breakfast';
  if (h < 15) return 'lunch';
  if (h < 18.5) return 'snack';
  return 'dinner';
}

String pretty(String s) => s.isEmpty ? s : (s[0].toUpperCase() + s.substring(1)).replaceAll('_', ' ');

/// Category colours for the illustrated dish avatars.
Color categoryColor(String category) => switch (category) {
      'breakfast' => const Color(0xFFFFE0B2),
      'main' || 'staple' => const Color(0xFFFFF3C4),
      'dal' => const Color(0xFFFFE9A8),
      'curry' => const Color(0xFFFFD6C9),
      'protein' => const Color(0xFFF8D9E6),
      'side' || 'drink' => const Color(0xFFDDEFFF),
      'fruit' => const Color(0xFFDDF4D3),
      'snack' => const Color(0xFFF1E3FF),
      'light' => const Color(0xFFD9F2EE),
      _ => const Color(0xFFECEFF1),
    };

class Food {
  final String id, name, serving, category, nutritionSource, emoji;
  final List<String> aliases, slots, allergens, contains, rasa;
  final String virya;
  /// sattvic | rajasic | tamasic, or null when unknown (e.g. a dish the user typed in).
  final String? triguna;
  final String trigunaReason;
  final double kcal, protein, carbs, fat, fiber;

  Food.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        name = j['name'],
        serving = j['serving'] ?? '1 serving',
        category = j['category'] ?? 'custom',
        nutritionSource = j['nutrition_source'] ?? 'approx-unverified',
        emoji = j['emoji'] ?? '🍽️',
        aliases = List<String>.from(j['aliases'] ?? []),
        slots = List<String>.from(j['slots'] ?? slotsAll),
        allergens = List<String>.from(j['allergens'] ?? []),
        contains = List<String>.from(j['contains'] ?? []),
        rasa = List<String>.from((j['ayurveda'] ?? {})['rasa'] ?? []),
        virya = (j['ayurveda'] ?? {})['virya'] ?? 'unknown',
        triguna = (j['ayurveda'] ?? {})['triguna'] ?? j['triguna'],
        trigunaReason = (j['ayurveda'] ?? {})['triguna_reason'] ?? j['triguna_reason'] ?? '',
        kcal = (j['kcal'] as num).toDouble(),
        protein = ((j['protein_g'] ?? 0) as num).toDouble(),
        carbs = ((j['carbs_g'] ?? 0) as num).toDouble(),
        fat = ((j['fat_g'] ?? 0) as num).toDouble(),
        fiber = ((j['fiber_g'] ?? 0) as num).toDouble();

  static const slotsAll = ['breakfast', 'lunch', 'snack', 'dinner'];

  /// A dish outside the catalogue: AI estimate or numbers the user typed.
  static Food custom({
    required String id,
    required String name,
    String serving = '1 serving',
    required double kcal,
    double protein = 0,
    double carbs = 0,
    double fat = 0,
    double fiber = 0,
    String source = 'user',
    String emoji = '🍽️',
    String? triguna,
  }) =>
      Food.fromJson({
        'id': id, 'name': name, 'serving': serving, 'category': 'custom', 'kcal': kcal, 'protein_g': protein,
        'carbs_g': carbs, 'fat_g': fat, 'fiber_g': fiber, 'nutrition_source': source, 'emoji': emoji,
        'triguna': triguna, 'triguna_reason': triguna == null ? '' : (source == 'ai-estimate' ? 'AI estimate' : 'your choice'),
      });

  bool get isCustom => category == 'custom';
  bool get isAiEstimate => nutritionSource == 'ai-estimate';

  Map<String, dynamic> toCustomJson() => {
        'id': id, 'name': name, 'serving': serving, 'category': 'custom', 'kcal': kcal, 'protein_g': protein,
        'carbs_g': carbs, 'fat_g': fat, 'fiber_g': fiber, 'nutrition_source': nutritionSource, 'emoji': emoji,
        'triguna': triguna, 'triguna_reason': trigunaReason,
      };

  /// Shape the backend expects in MealEntry.custom.
  Map<String, dynamic> toApiCustom() => {
        'name': name, 'serving': serving, 'kcal': kcal, 'protein_g': protein, 'carbs_g': carbs, 'fat_g': fat,
        'fiber_g': fiber, 'nutrition_source': nutritionSource == 'ai-estimate' ? 'ai-estimate' : 'user',
        'triguna': triguna,
      };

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
  final String? photoPath;

  MealLog({this.id, required this.foodId, required this.slot, required this.servings, required this.eatenAt, this.photoPath});

  Map<String, dynamic> toDb() => {
        'food_id': foodId, 'slot': slot, 'servings': servings, 'eaten_at': eatenAt.toIso8601String(),
        'photo_path': photoPath,
      };

  factory MealLog.fromDb(Map<String, dynamic> r) => MealLog(
      id: r['id'] as int,
      foodId: r['food_id'] as String,
      slot: r['slot'] as String,
      servings: (r['servings'] as num).toDouble(),
      eatenAt: DateTime.parse(r['eaten_at'] as String),
      photoPath: r['photo_path'] as String?);

  Map<String, dynamic> toApi(Food? food) => {
        'food_id': foodId,
        'servings': servings,
        'slot': slot,
        'eaten_at': localIso(eatenAt),
        if (food != null && food.isCustom) 'custom': food.toApiCustom(),
      };
}

/// Local time without offset: the backend treats times as the user's local clock.
String localIso(DateTime t) => t.toIso8601String().split('.').first;

class Nutrients {
  double kcal = 0, protein = 0, carbs = 0, fat = 0, fiber = 0;
  Nutrients();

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

  double get carbsTarget => dailyKcal * 0.55 / 4;
  double get fatTarget => dailyKcal * 0.25 / 9;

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

/// One line of a meal being reviewed before it is saved.
class DraftItem {
  DraftItem({
    required this.text,
    this.food,
    this.servings = 1,
    this.kind = 'catalogue',
    this.confidence = 'high',
    List<String>? warnings,
    List<Food>? alternatives,
  })  : warnings = warnings ?? [],
        alternatives = alternatives ?? [];

  final String text;
  Food? food;
  double servings;
  String kind; // catalogue | ai-estimate | fuzzy | unmatched | user
  String confidence;
  List<String> warnings;
  List<Food> alternatives;
}

/// The three gunas of food (Bhagavad Gita 17.8-10 reading). Draft classification, pending practitioner review.
const gunas = ['sattvic', 'rajasic', 'tamasic'];

class GunaInfo {
  const GunaInfo(this.label, this.emoji, this.color, this.meaning);
  final String label, emoji, meaning;
  final Color color;
}

const gunaInfo = {
  'sattvic': GunaInfo('Sattvic', '🌿', Color(0xFF2E7D32), 'Fresh, mild, simple: said to bring clarity and calm'),
  'rajasic': GunaInfo('Rajasic', '🔥', Color(0xFFE65100), 'Spicy, sour, stimulating: said to bring activity and restlessness'),
  'tamasic': GunaInfo('Tamasic', '🌑', Color(0xFF4527A0), 'Heavy, fried, stale or meat: said to bring dullness'),
};

/// Energy-weighted triguna mix of a set of meals. Mirrors the backend's triguna_balance().
class GunaBalance {
  final Map<String, double> share; // sattvic, rajasic, tamasic, unknown (fractions of all energy)
  final String lean; // none | sattvic | rajasic | tamasic
  final String status, nextAim;
  GunaBalance(this.share, this.lean, this.status, this.nextAim);

  static const sattvicMin = 0.5, tamasicMax = 0.25;

  factory GunaBalance.of(Iterable<MealLog> meals, Map<String, Food> foods) {
    final kcal = {'sattvic': 0.0, 'rajasic': 0.0, 'tamasic': 0.0, 'unknown': 0.0};
    for (final m in meals) {
      final f = foods[m.foodId];
      if (f == null) continue;
      final g = f.triguna ?? 'unknown';
      kcal[g] = kcal[g]! + f.kcal * m.servings;
    }
    final total = kcal.values.fold(0.0, (a, b) => a + b);
    final share = {for (final e in kcal.entries) e.key: total == 0 ? 0.0 : e.value / total};
    final known = total - kcal['unknown']!;
    if (known <= 0) {
      return GunaBalance(share, 'none', 'Nothing classified yet today.',
          'Start with a sattvic meal: fresh, simple and mildly spiced.');
    }
    final s = kcal['sattvic']! / known, r = kcal['rajasic']! / known, t = kcal['tamasic']! / known;
    String pct(double v) => '${(v * 100).round()}%';
    if (s >= sattvicMin && t < tamasicMax) {
      return GunaBalance(share, 'sattvic', "Balanced: ${pct(s)} of today's food was sattvic.",
          'Keep it sattvic; a little rajasic food is fine.');
    }
    if (t >= tamasicMax) {
      return GunaBalance(share, 'tamasic', 'Leans tamasic: ${pct(t)} heavy, fried or meat-based.',
          'Go light and sattvic: fresh, warm, simple food; skip fried and heavy dishes.');
    }
    return GunaBalance(share, 'rajasic', 'Leans rajasic: ${pct(r)} spicy, sour or stimulating.',
        'Choose a calming sattvic meal: mild, fresh, less spice and onion-garlic.');
  }

  factory GunaBalance.fromApi(Map<String, dynamic> j) => GunaBalance(
        {for (final k in ['sattvic', 'rajasic', 'tamasic', 'unknown']) k: ((j[k] ?? 0) as num).toDouble()},
        j['lean'] ?? 'none', j['status'] ?? '', j['next_meal_aim'] ?? '');
}
