import 'dart:convert';

import 'package:http/http.dart' as http;

import 'auth_service.dart';
import 'models.dart';
import 'store.dart';

class ApiException implements Exception {
  ApiException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// The backend has no Claude credentials (HTTP 503 llm_unavailable) or Claude failed.
class LlmUnavailable implements Exception {
  LlmUnavailable(this.reason);
  final String reason;
}

class Api {
  Api(this.baseUrl, [this.token = '', this.bearer]);
  final String baseUrl;
  final String token;
  final String? bearer;

  /// The app's backend, signed in as the current user.
  factory Api.of(Store s) => Api(s.apiUrl, s.apiToken, AuthService.accessToken);

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (token.isNotEmpty) 'X-App-Token': token,
        if (bearer != null) 'Authorization': 'Bearer $bearer',
      };

  Future<Map<String, dynamic>?> capabilities() async {
    try {
      final r = await http.get(Uri.parse('$baseUrl/capabilities'), headers: _headers).timeout(const Duration(seconds: 15));
      if (r.statusCode == 401) return {'bad_token': true};
      return r.statusCode == 200 ? jsonDecode(r.body) as Map<String, dynamic> : null;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body, Duration timeout) async {
    final http.Response r;
    try {
      r = await http
          .post(Uri.parse('$baseUrl$path'), headers: _headers, body: jsonEncode(body))
          .timeout(timeout);
    } catch (e) {
      throw ApiException('Could not reach AyurvedaMitra. Please check your internet connection and try again.');
    }
    if (r.statusCode == 503 || r.statusCode == 502) {
      throw LlmUnavailable((jsonDecode(r.body) as Map)['detail']?.toString() ?? 'unavailable');
    }
    if (r.statusCode == 401) {
      throw ApiException('Please sign in again (Me → Account) to get suggestions.');
    }
    if (r.statusCode != 200) throw ApiException('Server error ${r.statusCode}: ${r.body}');
    return jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> recommend(
          Profile profile, List<MealLog> meals, Map<String, Food> foods, DateTime now) =>
      _post('/recommend', {
        'profile': profile.toApiJson(),
        'meals_today': meals.map((m) => m.toApi(foods[m.foodId])).toList(),
        'now': localIso(now),
        'top_k': 3,
      }, const Duration(seconds: 90));

  Future<Map<String, dynamic>> parseText(String text) =>
      _post('/parse-meal', {'text': text}, const Duration(seconds: 60));

  Future<Map<String, dynamic>> parsePhoto(List<int> jpegBytes, {String note = ''}) => _post(
      '/recognize-photo', {'image_base64': base64Encode(jpegBytes), 'media_type': 'image/jpeg', 'note': note},
      const Duration(seconds: 90));
}

/// Convert a backend parse response into draft items.
List<DraftItem> draftsFromParse(Map<String, dynamic> resp, Map<String, Food> foods) {
  final items = <DraftItem>[];
  for (final it in resp['items'] as List) {
    final warnings = List<String>.from(it['warnings'] ?? []);
    if (it['kind'] == 'catalogue' && foods.containsKey(it['food_id'])) {
      items.add(DraftItem(
          text: it['text'], food: foods[it['food_id']], servings: (it['servings'] as num).toDouble(),
          kind: 'catalogue', confidence: it['confidence'], warnings: warnings));
    } else if (it['custom'] != null) {
      final c = it['custom'] as Map<String, dynamic>;
      items.add(DraftItem(
        text: it['text'],
        food: Food.custom(
          id: 'custom_${DateTime.now().microsecondsSinceEpoch}_${items.length}',
          name: c['name'], serving: c['serving'], kcal: (c['kcal'] as num).toDouble(),
          protein: (c['protein_g'] as num).toDouble(), carbs: (c['carbs_g'] as num).toDouble(),
          fat: (c['fat_g'] as num).toDouble(), fiber: (c['fiber_g'] as num).toDouble(),
          source: 'ai-estimate', emoji: it['emoji'] ?? '🍽️', triguna: c['triguna'],
        ),
        servings: (it['servings'] as num).toDouble(),
        kind: 'ai-estimate',
        confidence: it['confidence'],
        warnings: warnings,
      ));
    }
  }
  return items;
}
