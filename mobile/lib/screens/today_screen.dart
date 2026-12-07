import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../widgets/charts.dart';
import '../widgets/food_avatar.dart';
import '../widgets/guna.dart';

class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key, required this.store, required this.onLog, required this.onSuggest});
  final Store store;
  final VoidCallback onLog, onSuggest;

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

  /// Share of energy from catalogue dishes carrying each rasa (a dish with two rasas counts for both).
  Map<String, double> _tasteShares() {
    final kcalBy = <String, double>{};
    var total = 0.0;
    for (final m in _meals) {
      final f = widget.store.foods[m.foodId];
      if (f == null || f.rasa.isEmpty) continue;
      final k = f.kcal * m.servings;
      total += k;
      for (final r in f.rasa) {
        kcalBy[r] = (kcalBy[r] ?? 0) + k;
      }
    }
    return total == 0 ? {} : {for (final e in kcalBy.entries) e.key: e.value / total};
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final profile = store.profile;
    final t = store.totals(_meals);
    final theme = Theme.of(context);
    final now = DateTime.now();
    final hour = now.hour;
    final greeting = hour < 12 ? 'Good morning' : hour < 17 ? 'Good afternoon' : 'Good evening';
    final shares = _tasteShares();
    final missing = rasas.where((r) => (shares[r] ?? 0) == 0).toList();

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Text('$greeting${profile.name.isEmpty ? '' : ', ${profile.name}'} 🙏', style: theme.textTheme.headlineSmall),
          Text(_dateLabel(now), style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.outline)),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                CalorieRing(eaten: t.kcal, target: profile.dailyKcal.toDouble()),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text('${_meals.length} item${_meals.length == 1 ? '' : 's'} logged', style: theme.textTheme.titleSmall),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      key: const Key('log_meal_button'),
                      onPressed: widget.onLog,
                      icon: const Icon(Icons.add_a_photo),
                      label: const Text('Log a meal'),
                    ),
                    const SizedBox(height: 6),
                    FilledButton.tonalIcon(
                      key: const Key('suggest_button'),
                      onPressed: widget.onSuggest,
                      icon: const Icon(Icons.auto_awesome),
                      label: const Text('What next?'),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
          GunaCard(balance: GunaBalance.of(_meals, store.foods), onSuggest: widget.onSuggest),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Where your energy came from', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                MacroDonut(totals: t, profile: profile),
              ]),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Six tastes today (shad rasa)', style: theme.textTheme.titleMedium),
                Text('Ayurveda traditionally includes all six tastes across the day.',
                    style: theme.textTheme.bodySmall),
                const SizedBox(height: 8),
                TasteRadar(shares: shares),
                if (shares.isNotEmpty && missing.isNotEmpty)
                  Wrap(spacing: 6, children: [
                    Text('Not yet today:', style: theme.textTheme.bodySmall),
                    for (final r in missing) Pill(pretty(r), color: theme.colorScheme.tertiary),
                  ]),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          Text('Meals today', style: theme.textTheme.titleMedium),
          if (_meals.isEmpty)
            Card(
              child: InkWell(
                onTap: widget.onLog,
                child: const Padding(
                  padding: EdgeInsets.all(24),
                  child: Column(children: [
                    Text('🍽️', style: TextStyle(fontSize: 40)),
                    SizedBox(height: 8),
                    Text('Nothing logged yet. Tap to type, snap or pick what you ate.', textAlign: TextAlign.center),
                  ]),
                ),
              ),
            ),
          for (final slot in slots)
            if (_meals.any((m) => m.slot == slot)) _slotGroup(slot),
          const SizedBox(height: 8),
          Text('Nutrition is approximate (catalogue not yet IFCT 2017; AI estimates unverified).',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline)),
        ],
      ),
    );
  }

  Widget _slotGroup(String slot) {
    final meals = _meals.where((m) => m.slot == slot).toList();
    final kcal = meals.fold<double>(0, (s, m) => s + (widget.store.foods[m.foodId]?.kcal ?? 0) * m.servings);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        child: Column(children: [
          Row(children: [
            Text('${slotEmoji[slot]}  ${pretty(slot)}', style: Theme.of(context).textTheme.titleSmall),
            const Spacer(),
            Text('${kcal.round()} kcal', style: Theme.of(context).textTheme.labelLarge),
          ]),
          for (final m in meals) _mealTile(m),
        ]),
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
        leading: FoodAvatar(food: f, photoPath: m.photoPath, size: 44),
        title: Text(f?.name ?? m.foodId),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$time · ${_fmt(m.servings)} × ${f?.serving ?? ''}', overflow: TextOverflow.ellipsis),
          const SizedBox(height: 3),
          Wrap(spacing: 4, runSpacing: 2, children: [
            GunaBadge(f?.triguna, reason: f?.trigunaReason ?? ''),
            if (f != null && f.isCustom) sourcePill(f),
          ]),
        ]),
        trailing: Text('${((f?.kcal ?? 0) * m.servings).round()}\nkcal', textAlign: TextAlign.right),
      ),
    );
  }
}

String _fmt(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2).replaceAll(RegExp(r'0$'), '');

String _dateLabel(DateTime d) {
  const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${days[d.weekday - 1]}, ${d.day} ${months[d.month - 1]}';
}
