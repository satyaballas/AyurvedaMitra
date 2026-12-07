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
  }) =>
      Food.fromJson({
        'id': id, 'name': name, 'serving': serving, 'category': 'custom', 'kcal': kcal, 'protein_g': protein,
        'carbs_g': carbs, 'fat_g': fat, 'fiber_g': fiber, 'nutrition_source': source, 'emoji': emoji,
      });

  bool get isCustom => category == 'custom';
  bool get isAiEstimate => nutritionSource == 'ai-estimate';

  Map<String, dynamic> toCustomJson() => {
        'id': id, 'name': name, 'serving': serving, 'category': 'custom', 'kcal': kcal, 'protein_g': protein,
        'carbs_g': carbs, 'fat_g': fat, 'fiber_g': fiber, 'nutrition_source': nutritionSource, 'emoji': emoji,
      };

  /// Shape the backend expects in MealEntry.custom.
  Map<String, dynamic> toApiCustom() => {
        'name': name, 'serving': serving, 'kcal': kcal, 'protein_g': protein, 'carbs_g': carbs, 'fat_g': fat,
        'fiber_g': fiber, 'nutrition_source': nutritionSource == 'ai-estimate' ? 'ai-estimate' : 'user',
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
