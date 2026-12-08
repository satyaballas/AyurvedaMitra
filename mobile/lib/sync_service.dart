import 'dart:async';

import 'auth_service.dart';
import 'models.dart';
import 'store.dart';

/// Copies the profile and a compact meal history to Supabase, and back onto a new phone.
/// The phone stays the main copy: everything works offline and syncs when it can. Photos are never uploaded.
class SyncService {
  SyncService(this.store) {
    store.onChanged = () => unawaited(pushMeals());
    store.onProfileChanged = () => unawaited(pushProfile());
  }

  final Store store;
  bool _busy = false;
  String? lastError;
  DateTime? lastSynced;

  bool get enabled => AuthService.signedIn;

  /// Full round trip: download what this phone is missing, then upload local changes.
  Future<void> syncAll() async {
    if (!enabled || _busy) return;
    _busy = true;
    try {
      await pullProfile();
      await pullMeals();
      await pushProfile();
      await pushMeals();
      lastSynced = DateTime.now();
      lastError = null;
    } catch (e) {
      lastError = '$e';
    } finally {
      _busy = false;
    }
  }

  Future<void> pushMeals() async {
    final client = AuthService.client;
    if (client == null || !enabled) return;
    try {
      final rows = await store.unsyncedMeals();
      if (rows.isEmpty) return;
      final payload = [
        for (final r in rows)
          {
            'id': r['uid'],
            'eaten_at': DateTime.parse(r['eaten_at'] as String).toUtc().toIso8601String(),
            'slot': r['slot'],
            'food_id': r['food_id'],
            'servings': r['servings'],
            'kcal': ((store.foods[r['food_id']]?.kcal ?? 0) * (r['servings'] as num)).roundToDouble(),
            'custom': (store.foods[r['food_id']]?.isCustom ?? false) ? store.foods[r['food_id']]!.toCustomJson() : null,
            'deleted': r['deleted'] == 1,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          }
      ];
      await client.from('meals').upsert(payload);
      await store.markSynced([for (final r in rows) r['uid'] as String]);
    } catch (e) {
      lastError = '$e'; // stays unsynced; retried next time
    }
  }

  /// Download the last year of meals this phone does not have yet.
  Future<void> pullMeals() async {
    final client = AuthService.client;
    if (client == null || !enabled) return;
    final since = DateTime.now().subtract(const Duration(days: 365)).toUtc().toIso8601String();
    final rows = await client.from('meals').select().eq('deleted', false).gte('eaten_at', since);
    final meals = <MealLog>[];
    for (final r in rows) {
      final foodId = r['food_id'] as String;
      if (!store.foods.containsKey(foodId) && r['custom'] != null) {
        await store.saveCustomFood(Food.fromJson(Map<String, dynamic>.from(r['custom'])));
      }
      meals.add(MealLog(
        uid: r['id'] as String,
        foodId: foodId,
        slot: r['slot'] as String,
        servings: (r['servings'] as num).toDouble(),
        eatenAt: DateTime.parse(r['eaten_at'] as String).toLocal(),
      ));
    }
    await store.importMeals(meals);
  }

  Future<void> pushProfile() async {
    final client = AuthService.client;
    if (client == null || !enabled || !store.hasProfile) return;
    try {
      final p = store.profile;
      await client.from('profiles').upsert({
        'user_id': AuthService.userId,
        'data': p.toJson(),
        'updated_at': p.updatedAt.isEmpty ? DateTime.now().toUtc().toIso8601String() : p.updatedAt,
      });
    } catch (e) {
      lastError = '$e';
    }
  }

  /// Use the online profile when this phone has none, or when the online one is newer.
  /// Returns true if the local profile was replaced.
  Future<bool> pullProfile() async {
    final client = AuthService.client;
    if (client == null || !enabled) return false;
    final row = await client.from('profiles').select().eq('user_id', AuthService.userId!).maybeSingle();
    if (row == null) return false;
    final remote = Profile.fromJson(Map<String, dynamic>.from(row['data'] as Map));
    final local = store.hasProfile ? store.profile : null;
    final remoteNewer = local == null || !local.onboarded || remote.updatedAt.compareTo(local.updatedAt) > 0;
    if (remoteNewer && remote.onboarded) {
      await store.saveProfile(remote, fromCloud: true);
      return true;
    }
    return false;
  }
}
