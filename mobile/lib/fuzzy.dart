import 'models.dart';

/// Offline meal parser, used when Claude is not available: splits "2 rotis, dal and a bowl of curd"
/// into parts, reads the quantity and fuzzy-matches each part to the catalogue and your own dishes.

final _split = RegExp(r',|;|\n|\+|&|\balong with\b|\band\b|\bwith\b|\bplus\b', caseSensitive: false);
final _qty = RegExp(r'^(\d+(?:\.\d+)?|\d+/\d+|half|one|two|three|four|five|six|a|an|some|few)\b\s*', caseSensitive: false);
final _unit = RegExp(
    r'^(cups?|bowls?|katoris?|plates?|pieces?|pcs|glass(?:es)?|slices?|servings?|handfuls?|nos?|tbsp|tsp|spoons?)\b\s*(?:of\s+)?',
    caseSensitive: false);
const _words = {'half': 0.5, 'one': 1.0, 'two': 2.0, 'three': 3.0, 'four': 4.0, 'five': 5.0, 'six': 6.0, 'a': 1.0, 'an': 1.0, 'some': 1.0, 'few': 2.0};
const _pieceUnits = {'piece', 'pieces', 'pcs', 'slice', 'slices', 'no', 'nos'};

String _norm(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z ]'), ' ')
    .split(RegExp(r'\s+'))
    .where((w) => w.isNotEmpty && !{'of', 'the', 'some', 'plain', 'homemade', 'little', 'small', 'big', 'large'}.contains(w))
    .map((w) => w.length > 3 && w.endsWith('es') && !w.endsWith('ies') ? w.substring(0, w.length - 2)
        : w.length > 3 && w.endsWith('s') ? w.substring(0, w.length - 1) : w)
    .join(' ');

Set<String> _bigrams(String s) {
  final t = s.replaceAll(' ', '');
  return {for (var i = 0; i < t.length - 1; i++) t.substring(i, i + 2)};
}

double _similarity(String a, String b) {
  if (a.isEmpty || b.isEmpty) return 0;
  if (a == b) return 1;
  final ta = a.split(' ').toSet(), tb = b.split(' ').toSet();
  final tokenOverlap = ta.intersection(tb).length / (ta.length > tb.length ? ta.length : tb.length);
  final ba = _bigrams(a), bb = _bigrams(b);
  final dice = (ba.isEmpty || bb.isEmpty) ? 0.0 : 2 * ba.intersection(bb).length / (ba.length + bb.length);
  final contained = (a.contains(b) || b.contains(a)) ? 0.75 : 0.0;
  return [tokenOverlap, dice, contained].reduce((x, y) => x > y ? x : y);
}

double _scoreFood(String query, Food f) {
  var best = _similarity(query, _norm(f.name));
  for (final a in f.aliases) {
    final s = _similarity(query, _norm(a));
    if (s > best) best = s;
  }
  return best;
}

/// Number of pieces in one serving, e.g. "2 chapatis (80 g)" -> 2, "1 cup (200 g)" -> null.
double? _piecesPerServing(String serving) {
  final m = RegExp(r'^(\d+)\s*(?!cups?|bowls?|glass|ml|g\b)').firstMatch(serving.toLowerCase());
  if (m == null) return null;
  final n = double.parse(m.group(1)!);
  return n > 1 ? n : null;
}

List<DraftItem> fuzzyParse(String text, List<Food> foods) {
  final items = <DraftItem>[];
  for (var part in text.split(_split)) {
    part = part.trim();
    if (part.isEmpty) continue;
    var rest = part;
    double? qty;
    final q = _qty.firstMatch(rest);
    if (q != null) {
      final t = q.group(1)!.toLowerCase();
      qty = t.contains('/') ? double.parse(t.split('/')[0]) / double.parse(t.split('/')[1]) : (_words[t] ?? double.tryParse(t));
      rest = rest.substring(q.end);
    }
    String? unit;
    final u = _unit.firstMatch(rest);
    if (u != null) {
      unit = u.group(1)!.toLowerCase();
      rest = rest.substring(u.end);
    }
    final query = _norm(rest);
    if (query.isEmpty) continue;
    final ranked = [for (final f in foods) (f, _scoreFood(query, f))]..sort((a, b) => b.$2.compareTo(a.$2));
    final best = ranked.first;
    final alternatives = ranked.take(4).where((r) => r.$2 > 0.25).map((r) => r.$1).toList();
    if (best.$2 < 0.45) {
      items.add(DraftItem(text: part, kind: 'unmatched', confidence: 'low', alternatives: alternatives));
      continue;
    }
    var servings = qty ?? 1;
    final pieces = _piecesPerServing(best.$1.serving);
    if (qty != null && pieces != null && (unit == null || _pieceUnits.contains(unit))) servings = qty / pieces;
    servings = ((servings * 4).round() / 4).clamp(0.25, 10).toDouble();
    items.add(DraftItem(
      text: part,
      food: best.$1,
      servings: servings,
      kind: 'fuzzy',
      confidence: best.$2 >= 0.8 ? 'high' : best.$2 >= 0.6 ? 'medium' : 'low',
      alternatives: alternatives.where((f) => f.id != best.$1.id).toList(),
    ));
  }
  return items;
}
