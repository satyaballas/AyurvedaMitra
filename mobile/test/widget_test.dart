import 'dart:convert';
import 'dart:io';

import 'package:ayurvedamitra/fuzzy.dart';
import 'package:ayurvedamitra/models.dart';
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
}
