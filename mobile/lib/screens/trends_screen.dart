import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../widgets/charts.dart';
import '../widgets/food_avatar.dart';
import '../widgets/guna.dart';

/// The last 7 days: energy bars against the target (tap a day), protein line, and that day's meals.
class TrendsScreen extends StatefulWidget {
  const TrendsScreen({super.key, required this.store});
  final Store store;

  @override
  State<TrendsScreen> createState() => _TrendsScreenState();
}

class _TrendsScreenState extends State<TrendsScreen> {
  late final List<DateTime> _days;
  List<List<MealLog>> _meals = List.generate(7, (_) => []);
  int _selected = 6;

  @override
  void initState() {
    super.initState();
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day).subtract(const Duration(days: 6));
    _days = [for (var i = 0; i < 7; i++) start.add(Duration(days: i))];
    _load();
  }

  Future<void> _load() async {
    final all = await widget.store.mealsBetween(_days.first, _days.last.add(const Duration(days: 1)));
    final byDay = List.generate(7, (_) => <MealLog>[]);
    for (final m in all) {
      final i = DateTime(m.eatenAt.year, m.eatenAt.month, m.eatenAt.day).difference(_days.first).inDays;
      if (i >= 0 && i < 7) byDay[i].add(m);
    }
    if (mounted) setState(() => _meals = byDay);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final store = widget.store;
    final profile = store.profile;
    final totals = [for (final d in _meals) store.totals(d)];
    final kcal = [for (final t in totals) t.kcal];
    final logged = kcal.where((k) => k > 0).toList();
    final avg = logged.isEmpty ? 0 : logged.reduce((a, b) => a + b) / logged.length;
    final daysOnTarget = logged.where((k) => (k - profile.dailyKcal).abs() <= profile.dailyKcal * 0.1).length;
    final sel = totals[_selected];
    final selDay = _days[_selected];

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Your week', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 8),
        Row(children: [
          _StatTile(emoji: '🔥', value: '${avg.round()}', label: 'avg kcal / logged day'),
          const SizedBox(width: 8),
          _StatTile(emoji: '🎯', value: '$daysOnTarget/${logged.length}', label: 'days within 10% of target'),
          const SizedBox(width: 8),
          _StatTile(emoji: '📅', value: '${logged.length}', label: 'days logged'),
        ]),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Energy per day (tap a bar)', style: theme.textTheme.titleMedium),
              const SizedBox(height: 12),
              WeeklyBars(
                days: _days,
                kcal: kcal,
                target: profile.dailyKcal.toDouble(),
                selected: _selected,
                onSelect: (i) => setState(() => _selected = i),
              ),
            ]),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Protein per day (target dashed)', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              ProteinLine(protein: [for (final t in totals) t.protein], target: profile.proteinG.toDouble()),
            ]),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_label(selDay), style: theme.textTheme.titleMedium),
              Text('${sel.kcal.round()} kcal · P ${sel.protein.round()} g · C ${sel.carbs.round()} g · F ${sel.fat.round()} g'),
              const SizedBox(height: 6),
              MacroStrip(protein: sel.protein, carbs: sel.carbs, fat: sel.fat),
              const SizedBox(height: 10),
              GunaBar(balance: GunaBalance.of(_meals[_selected], store.foods)),
              if (_meals[_selected].isEmpty)
                const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Nothing logged this day.')),
              for (final m in _meals[_selected])
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: FoodAvatar(food: store.foods[m.foodId], photoPath: m.photoPath, size: 40),
                  title: Text(store.foods[m.foodId]?.name ?? m.foodId),
                  subtitle: Text('${slotEmoji[m.slot]} ${pretty(m.slot)} · ${m.servings} serving'),
                  trailing: Text('${((store.foods[m.foodId]?.kcal ?? 0) * m.servings).round()} kcal'),
                ),
            ]),
          ),
        ),
      ]),
    );
  }

  String _label(DateTime d) {
    final today = DateTime.now();
    if (d.year == today.year && d.month == today.month && d.day == today.day) return 'Today';
    const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    return '${days[d.weekday - 1]} ${d.day}/${d.month}';
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.emoji, required this.value, required this.label});
  final String emoji, value, label;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(children: [
              Text(emoji, style: const TextStyle(fontSize: 22)),
              Text(value, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
              Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10)),
            ]),
          ),
        ),
      );
}
