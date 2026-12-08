import 'dart:convert';
import 'dart:io';

import 'package:ayurvedamitra/fuzzy.dart';
import 'package:ayurvedamitra/models.dart';
import 'package:ayurvedamitra/prakriti.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final raw = jsonDecode(File('assets/foods.json').readAsStringSync()) as Map<String, dynamic>;
  final foods = [for (final f in raw['foods'] as List) Food.fromJson(f as Map<String, dynamic>)];

  test('slot follows time of day', () {
    expect(slotForTime(DateTime(2026, 12, 7, 8)), 'breakfast');
    expect(slotForTime(DateTime(2026, 12, 7, 13)), 'lunch');
    expect(slotForTime(DateTime(2026, 12, 7, 17)), 'snack');
    expect(slotForTime(DateTime(2026, 12, 7, 20)), 'dinner');
  });

  test('profile round-trips through JSON', () {
    final p = Profile(name: 'A', allergies: ['dairy'], diet: 'jain', prakriti: ['pitta']);
    final q = Profile.fromJson(p.toJson());
    expect(q.allergies, ['dairy']);
    expect(q.diet, 'jain');
    expect(q.prakriti, ['pitta']);
  });

  test('offline parser reads quantities, aliases and pieces', () {
    final items = fuzzyParse('4 rotis, a bowl of dal and 3 idlis with sambar', foods);
    final byId = {for (final i in items) i.food?.id: i};
    expect(byId['chapati']!.servings, 2); // serving is 2 chapatis
    expect(byId.keys, containsAll(['chapati', 'idli', 'sambar']));
    expect(byId['idli']!.servings, 1.5); // serving is 2 pieces
    expect(items.any((i) => i.food?.id == 'toor_dal' || i.food?.id == 'moong_dal'), isTrue);
  });

  test('offline parser handles typos and flags unknown dishes', () {
    final items = fuzzyParse('chiken curry and paneer butter masala, xyzzy', foods);
    expect(items[0].food?.id, 'chicken_curry');
    expect(items.last.kind, 'unmatched');
  });

  test('every dish has a guna and a fried snack day leans tamasic', () {
    expect(foods.every((f) => gunas.contains(f.triguna)), isTrue);
    final byId = {for (final f in foods) f.id: f};
    final t = DateTime(2026, 12, 7, 17);
    final b = GunaBalance.of([
      MealLog(foodId: 'samosa', slot: 'snack', servings: 2, eatenAt: t),
      MealLog(foodId: 'masala_chai', slot: 'snack', servings: 1, eatenAt: t),
    ], byId);
    expect(b.lean, 'tamasic');
    final s = GunaBalance.of([MealLog(foodId: 'veg_khichdi', slot: 'lunch', servings: 1, eatenAt: t)], byId);
    expect(s.lean, 'sattvic');
    expect(GunaBalance.of([], byId).lean, 'none');
  });

  test('prakriti needs enough answers and picks a dual type when close', () {
    expect(prakritiScores({'0': 'vata', '1': 'pitta'}), isNull);
    final answers = {for (var i = 0; i < 10; i++) '$i': i < 5 ? 'vata' : (i < 9 ? 'pitta' : 'kapha')};
    final scores = prakritiScores(answers)!;
    expect(scores['vata'], 50);
    expect(dominantDoshas(scores), ['vata', 'pitta']);
    expect(prakritiLabel(dominantDoshas(scores)), 'Vata-Pitta');
    expect(dominantDoshas({'vata': 70, 'pitta': 20, 'kapha': 10}), ['vata']);
  });

  test('daily targets come from age, height, weight and activity', () {
    final p = Profile(age: 30, sex: 'male', heightCm: 175, weightKg: 70, activity: 'moderate');
    expect(p.computeTargets(), isTrue);
    // BMR 10*70 + 6.25*175 - 5*30 + 5 = 1648.75; x1.55 = 2555.6 -> nearest 50
    expect(p.dailyKcal, 2550);
    expect(p.proteinG, 70);
    expect(Profile().computeTargets(), isFalse);
    final round = Profile.fromJson(p.toJson());
    expect(round.heightCm, 175);
    expect(round.activity, 'moderate');
  });
}
