import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../widgets/charts.dart';
import '../widgets/food_avatar.dart';
import '../widgets/guna.dart';
import '../widgets/slide.dart';

/// Today: a few swipeable cards (one idea each), then the list of what was eaten.
class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key, required this.store, required this.onLog, required this.onSuggest});
  final Store store;
  final VoidCallback onLog, onSuggest;

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  List<MealLog> _meals = [];
  final _cards = PageController(viewportFraction: 0.92);
  int _card = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final meals = await widget.store.mealsOn(DateTime.now());
    if (mounted) setState(() => _meals = meals);
  }

  /// Share of energy from dishes carrying each taste (a dish with two tastes counts for both).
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
    final greeting = now.hour < 12 ? 'Good morning' : now.hour < 17 ? 'Good afternoon' : 'Good evening';
    final cards = [
      _dayCard(t, profile),
      GunaCard(balance: GunaBalance.of(_meals, store.foods), onSuggest: widget.onSuggest),
      _infoCard('What your food was made of', 'Protein builds strength; carbs and fat give energy. Tap a slice.',
          MacroDonut(totals: t, profile: profile)),
      _tastesCard(),
    ];

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.only(top: 12, bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$greeting${profile.name.isEmpty ? '' : ', ${profile.name}'} 🙏', style: theme.textTheme.headlineSmall),
              Text(_dateLabel(now), style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.outline)),
            ]),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 470,
            child: PageView(
              controller: _cards,
              onPageChanged: (i) => setState(() => _card = i),
              children: [
                for (final c in cards)
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: SingleChildScrollView(child: c)),
              ],
            ),
          ),
          StepDots(count: cards.length, index: _card),
          Center(
            child: Text('Swipe for more', style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline)),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('What you ate today', style: theme.textTheme.titleLarge),
              if (_meals.isEmpty)
                Card(
                  child: InkWell(
                    onTap: widget.onLog,
                    child: const Padding(
                      padding: EdgeInsets.all(24),
                      child: Column(children: [
                        Text('🍽️', style: TextStyle(fontSize: 40)),
                        SizedBox(height: 8),
                        Text('Nothing added yet.\nTap here to add what you ate.', textAlign: TextAlign.center, style: TextStyle(fontSize: 16)),
                      ]),
                    ),
                  ),
                ),
              for (final slot in slots)
                if (_meals.any((m) => m.slot == slot)) _slotGroup(slot),
              const SizedBox(height: 8),
              Text('Calories are estimates. Swipe a dish left to remove it.',
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline)),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _infoCard(String title, String? subtitle, Widget child) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: theme.textTheme.titleLarge),
          if (subtitle != null) Text(subtitle, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 12),
          child,
        ]),
      ),
    );
  }

  Widget _dayCard(Nutrients t, Profile profile) {
    final theme = Theme.of(context);
    final left = (profile.dailyKcal - t.kcal).round();
    return _infoCard(
      'Your day so far',
      null,
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(child: CalorieRing(eaten: t.kcal, target: profile.dailyKcal.toDouble(), size: 170)),
        const SizedBox(height: 12),
        Text(
          left >= 0
              ? 'You have had about ${t.kcal.round()} calories.\nAbout $left left for today.'
              : 'You have had about ${t.kcal.round()} calories,\n${-left} more than your daily guide.',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          key: const Key('log_meal_button'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: widget.onLog,
          icon: const Icon(Icons.add_circle_outline),
          label: const Text('Add what I ate', style: TextStyle(fontSize: 17)),
        ),
        const SizedBox(height: 8),
        FilledButton.tonalIcon(
          key: const Key('suggest_button'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: widget.onSuggest,
          icon: const Icon(Icons.restaurant_menu),
          label: const Text('What should I eat next?', style: TextStyle(fontSize: 17)),
        ),
      ]),
    );
  }

  Widget _tastesCard() {
    final theme = Theme.of(context);
    final shares = _tasteShares();
    final missing = rasas.where((r) => (shares[r] ?? 0) == 0).toList();
    return _infoCard(
      'The six tastes',
      'Ayurveda suggests tasting all six over the day: sweet, sour, salty, spicy, bitter and astringent.',
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        TasteRadar(shares: shares),
        if (shares.isNotEmpty && missing.isNotEmpty)
          Wrap(spacing: 6, runSpacing: 4, children: [
            Text('Still missing:', style: theme.textTheme.bodyMedium),
            for (final r in missing) Pill(_tasteName(r), color: theme.colorScheme.tertiary),
          ]),
      ]),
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
            Text('${slotEmoji[slot]}  ${pretty(slot)}', style: Theme.of(context).textTheme.titleMedium),
            const Spacer(),
            Text('${kcal.round()} calories', style: Theme.of(context).textTheme.labelLarge),
          ]),
          for (final m in meals) _mealTile(m),
        ]),
      ),
    );
  }

  Widget _mealTile(MealLog m) {
    final f = widget.store.foods[m.foodId];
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
        leading: FoodAvatar(food: f, photoPath: m.photoPath, size: 48),
        title: Text(f?.name ?? m.foodId, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Wrap(spacing: 4, runSpacing: 2, children: [
            GunaBadge(f?.triguna, reason: f?.trigunaReason ?? ''),
            if (f != null && f.isCustom) sourcePill(f),
          ]),
        ),
        trailing: Text('${((f?.kcal ?? 0) * m.servings).round()}\ncal', textAlign: TextAlign.right),
      ),
    );
  }
}

String _tasteName(String r) => switch (r) {
      'pungent' => 'Spicy',
      'astringent' => 'Astringent (dry, like dal or tea)',
      _ => pretty(r),
    };

String _dateLabel(DateTime d) {
  const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${days[d.weekday - 1]}, ${d.day} ${months[d.month - 1]}';
}
