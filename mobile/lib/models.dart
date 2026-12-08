import 'dart:convert';
import 'dart:math';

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
  /// Stable id shared with the online copy of this row.
  final String uid;
  final String foodId, slot;
  final double servings;
  final DateTime eatenAt;
  final String? photoPath;

  MealLog({this.id, String? uid, required this.foodId, required this.slot, required this.servings, required this.eatenAt, this.photoPath})
      : uid = uid ?? newUid();

  Map<String, dynamic> toDb() => {
        'uid': uid,
        'food_id': foodId, 'slot': slot, 'servings': servings, 'eaten_at': eatenAt.toIso8601String(),
        'photo_path': photoPath,
      };

  factory MealLog.fromDb(Map<String, dynamic> r) => MealLog(
      id: r['id'] as int,
      uid: r['uid'] as String?,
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

final _rand = Random();

/// Unique id made on the phone (time + random), used to match rows online.
String newUid() => '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}-${_rand.nextInt(1 << 32).toRadixString(36)}';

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

const activityOptions = ['low', 'moderate', 'high'];
const sexOptions = ['female', 'male', 'other'];

class Profile {
  String name;
  String goal;
  int dailyKcal;
  int proteinG;
  List<String> allergies;
  String diet;
  List<String> prakriti; // dominant doshas sent to the backend
  List<String> avoidFoods;
  // About you (used to set energy and protein targets).
  int? age;
  String? sex;
  double? heightCm, weightKg;
  String activity;
  // Prakriti self-assessment: question index -> 'vata' | 'pitta' | 'kapha'.
  Map<String, String> prakritiAnswers;
  bool onboarded;
  String updatedAt;

  Profile({
    this.name = '',
    this.goal = 'general_wellness',
    this.dailyKcal = 2000,
    this.proteinG = 60,
    List<String>? allergies,
    this.diet = 'none',
    List<String>? prakriti,
    List<String>? avoidFoods,
    this.age,
    this.sex,
    this.heightCm,
    this.weightKg,
    this.activity = 'moderate',
    Map<String, String>? prakritiAnswers,
    this.onboarded = false,
    this.updatedAt = '',
  })  : allergies = allergies ?? [],
        prakriti = prakriti ?? [],
        avoidFoods = avoidFoods ?? [],
        prakritiAnswers = prakritiAnswers ?? {};

  double get carbsTarget => dailyKcal * 0.55 / 4;
  double get fatTarget => dailyKcal * 0.25 / 9;

  bool get hasVitals => age != null && heightCm != null && weightKg != null;

  /// Energy from the Mifflin-St Jeor equation times an activity factor, adjusted for the goal;
  /// protein about 1 g per kg body weight. Returns false if the vitals are missing.
  bool computeTargets() {
    if (!hasVitals) return false;
    final base = 10 * weightKg! + 6.25 * heightCm! - 5 * age!;
    final bmr = base + switch (sex) { 'male' => 5, 'female' => -161, _ => -78 };
    final factor = switch (activity) { 'low' => 1.375, 'high' => 1.725, _ => 1.55 };
    final goalFactor = switch (goal) { 'lose' => 0.85, 'gain' => 1.1, _ => 1.0 };
    dailyKcal = ((bmr * factor * goalFactor) / 50).round().clamp(24, 100) * 50;
    proteinG = weightKg!.round().clamp(30, 200);
    return true;
  }

  double? get bmi => hasVitals ? weightKg! / ((heightCm! / 100) * (heightCm! / 100)) : null;

  Map<String, dynamic> toApiJson() => {
        'name': name,
        'goal': goal,
        'daily_kcal_target': dailyKcal,
        'protein_g_target': proteinG,
        'allergies': allergies,
        'diet': diet,
        'prakriti': prakriti,
        'avoid_foods': avoidFoods,
      };

  Map<String, dynamic> toJson() => {
        ...toApiJson(),
        'age': age,
        'sex': sex,
        'height_cm': heightCm,
        'weight_kg': weightKg,
        'activity': activity,
        'prakriti_answers': prakritiAnswers,
        'onboarded': onboarded,
        'updated_at': updatedAt,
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
        age: j['age'],
        sex: j['sex'],
        heightCm: (j['height_cm'] as num?)?.toDouble(),
        weightKg: (j['weight_kg'] as num?)?.toDouble(),
        activity: j['activity'] ?? 'moderate',
        prakritiAnswers: Map<String, String>.from(j['prakriti_answers'] ?? {}),
        // Profiles saved before onboarding existed count as onboarded.
        onboarded: j['onboarded'] ?? true,
        updatedAt: j['updated_at'] ?? '',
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
  const GunaInfo(this.label, this.sanskrit, this.emoji, this.color, this.meaning);
  final String label, sanskrit, emoji, meaning;
  final Color color;
}

const gunaInfo = {
  'sattvic': GunaInfo('Calming', 'Sattvic', '🌿', Color(0xFF2E7D32),
      'Fresh, mild and simple food. Traditionally said to bring a clear and calm mind'),
  'rajasic': GunaInfo('Stimulating', 'Rajasic', '🔥', Color(0xFFE65100),
      'Spicy, sour, salty or strong food, tea and coffee. Traditionally said to bring energy but also restlessness'),
  'tamasic': GunaInfo('Heavy', 'Tamasic', '🌑', Color(0xFF4527A0),
      'Fried, stale, very heavy food, meat, fish and egg. Traditionally said to make you feel slow and dull'),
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
      return GunaBalance(share, 'none', 'Nothing added yet today.',
          'Start with something calming (sattvic): fresh, simple and lightly spiced.');
    }
    final s = kcal['sattvic']! / known, r = kcal['rajasic']! / known, t = kcal['tamasic']! / known;
    String pct(double v) => '${(v * 100).round()}%';
    if (s >= sattvicMin && t < tamasicMax) {
      return GunaBalance(share, 'sattvic', "Nicely balanced: ${pct(s)} of today's food was calming (sattvic).",
          'Keep it calming and fresh. A little spicy food is fine.');
    }
    if (t >= tamasicMax) {
      return GunaBalance(share, 'tamasic', 'Today has been heavy (tamasic): ${pct(t)} was fried, heavy or meat-based.',
          'Eat light next: fresh, warm, simple food. Skip fried and heavy dishes.');
    }
    return GunaBalance(share, 'rajasic', 'Today has been stimulating (rajasic): ${pct(r)} was spicy, sour or strong.',
        'Pick something calming next: mild and fresh, with less spice, onion and garlic.');
  }

  factory GunaBalance.fromApi(Map<String, dynamic> j) => GunaBalance(
        {for (final k in ['sattvic', 'rajasic', 'tamasic', 'unknown']) k: ((j[k] ?? 0) as num).toDouble()},
        j['lean'] ?? 'none', j['status'] ?? '', j['next_meal_aim'] ?? '');
}
