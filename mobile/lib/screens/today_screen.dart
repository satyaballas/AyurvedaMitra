import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import 'log_meal_screen.dart';

class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key, required this.store, required this.onSuggest});
  final Store store;
  final VoidCallback onSuggest;

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  List<MealLog> _meals = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final meals = await widget.store.mealsOn(DateTime.now());
    if (mounted) setState(() => _meals = meals);
  }

  Future<void> _logMeal() async {
    final added = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => LogMealScreen(store: widget.store)));
    if (added == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final profile = store.profile;
    final t = store.totals(_meals);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(profile.name.isEmpty ? 'Today' : 'Today · ${profile.name}')),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('log_meal_fab'),
        onPressed: _logMeal,
        icon: const Icon(Icons.add),
        label: const Text('Log meal'),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Daily totals', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 12),
                  _Bar('Energy', t.kcal, profile.dailyKcal.toDouble(), 'kcal'),
                  _Bar('Protein', t.protein, profile.proteinG.toDouble(), 'g'),
                  _Bar('Carbs', t.carbs, profile.dailyKcal * 0.55 / 4, 'g'),
                  _Bar('Fat', t.fat, profile.dailyKcal * 0.25 / 9, 'g'),
                  _Bar('Fibre', t.fiber, 30, 'g'),
                  const SizedBox(height: 4),
                  Text('Nutrition values are approximate (not yet IFCT 2017).',
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline)),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              key: const Key('suggest_button'),
              onPressed: widget.onSuggest,
              icon: const Icon(Icons.auto_awesome),
              label: const Text('What should I eat next?'),
            ),
            const SizedBox(height: 16),
            Text('Meals today', style: theme.textTheme.titleMedium),
            if (_meals.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text('Nothing logged yet. Tap "Log meal" to add what you ate.'),
              ),
            for (final m in _meals) _mealTile(m),
          ],
        ),
      ),
    );
  }

  Widget _mealTile(MealLog m) {
    final f = widget.store.foods[m.foodId];
    final time = TimeOfDay.fromDateTime(m.eatenAt).format(context);
    return Dismissible(
      key: ValueKey(m.id),
      direction: DismissDirection.endToStart,
      background: Container(
          color: Colors.red.shade100,
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 16),
          child: const Icon(Icons.delete)),
      onDismissed: (_) async {
        await widget.store.deleteMeal(m.id!);
        _load();
      },
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(f?.name ?? m.foodId),
        subtitle: Text('${pretty(m.slot)} · $time · ${_fmt(m.servings)} × ${f?.serving ?? ''}'),
        trailing: Text('${((f?.kcal ?? 0) * m.servings).round()} kcal'),
      ),
    );
  }
}

String _fmt(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

class _Bar extends StatelessWidget {
  const _Bar(this.label, this.value, this.target, this.unit);
  final String label, unit;
  final double value, target;

  @override
  Widget build(BuildContext context) {
    final frac = target <= 0 ? 0.0 : (value / target).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(label)),
          Text('${value.round()} / ${target.round()} $unit'),
        ]),
        const SizedBox(height: 4),
        LinearProgressIndicator(
            value: frac, minHeight: 8, borderRadius: BorderRadius.circular(4),
            color: value > target * 1.05 ? Colors.orange : null),
      ]),
    );
  }
}
