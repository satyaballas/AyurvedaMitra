import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

class ApiException implements Exception {
  ApiException(this.message);
  final String message;
  @override
  String toString() => message;
}

class Api {
  Api(this.baseUrl);
  final String baseUrl;

  Future<bool> health() async {
    try {
      final r = await http.get(Uri.parse('$baseUrl/health')).timeout(const Duration(seconds: 5));
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> recommend(Profile profile, List<MealLog> meals, DateTime now) async {
    final http.Response r;
    try {
      r = await http
          .post(Uri.parse('$baseUrl/recommend'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'profile': profile.toJson(),
                'meals_today': meals.map((m) => m.toApi()).toList(),
                'now': localIso(now),
                'top_k': 3,
              }))
          .timeout(const Duration(seconds: 90));
    } catch (e) {
      throw ApiException('Could not reach the AyurvedaMitra server at $baseUrl ($e). '
          'Start the backend, or change the server address in Profile.');
    }
    if (r.statusCode != 200) {
      throw ApiException('Server error ${r.statusCode}: ${r.body}');
    }
    return jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
  }
}
