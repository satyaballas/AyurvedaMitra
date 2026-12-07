import 'package:ayurvedamitra/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
}
