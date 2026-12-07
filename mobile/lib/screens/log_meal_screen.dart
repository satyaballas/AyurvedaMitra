import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';

/// Text meal logging against the on-device catalogue. Works offline.
class LogMealScreen extends StatefulWidget {
  const LogMealScreen({super.key, required this.store});
  final Store store;

  @override
  State<LogMealScreen> createState() => _LogMealScreenState();
}

class _LogMealScreenState extends State<LogMealScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final foods = widget.store.foodList.where((f) => _query.isEmpty || f.matches(_query)).toList();
    final profile = widget.store.profile;
    return Scaffold(
      appBar: AppBar(title: const Text('Log a meal')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            key: const Key('food_search'),
            autofocus: true,
            decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search), hintText: 'Search dishes (e.g. idli, dal, roti)', border: OutlineInputBorder()),
            onChanged: (v) => setState(() => _query = v.trim()),
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: foods.length,
            itemBuilder: (_, i) {
              final f = foods[i];
              final clash = f.allergens.where(profile.allergies.contains).toList();
              return ListTile(
                key: Key('food_${f.id}'),
                title: Text(f.name),
                subtitle: Text('${f.serving} · ${f.kcal.round()} kcal · ${f.protein.round()} g protein'
                    '${clash.isEmpty ? '' : '\n⚠ contains ${clash.join(', ')}'}'),
                isThreeLine: clash.isNotEmpty,
                onTap: () => _confirm(f),
              );
            },
          ),
        ),
      ]),
    );
  }

  Future<void> _confirm(Food f) async {
    final now = DateTime.now();
    double servings = 1;
    String slot = slotForTime(now);
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(f.name, style: Theme.of(ctx).textTheme.titleLarge),
            Text('1 serving = ${f.serving}'),
            const SizedBox(height: 16),
            Row(children: [
              const Text('Servings'),
              const Spacer(),
              IconButton(
                  onPressed: servings > 0.5 ? () => setSheet(() => servings -= 0.5) : null,
                  icon: const Icon(Icons.remove_circle_outline)),
              Text(servings.toStringAsFixed(1)),
              IconButton(
                  onPressed: servings < 5 ? () => setSheet(() => servings += 0.5) : null,
                  icon: const Icon(Icons.add_circle_outline)),
            ]),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: [for (final s in slots) ButtonSegment(value: s, label: Text(pretty(s)))],
              selected: {slot},
              onSelectionChanged: (v) => setSheet(() => slot = v.first),
              showSelectedIcon: false,
            ),
            const SizedBox(height: 12),
            Text('≈ ${(f.kcal * servings).round()} kcal · ${(f.protein * servings).round()} g protein'),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('add_meal_button'),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Add to today'),
              ),
            ),
          ]),
        ),
      ),
    );
    if (ok != true) return;
    await widget.store.addMeal(MealLog(foodId: f.id, slot: slot, servings: servings, eatenAt: now));
    if (mounted) Navigator.of(context).pop(true);
  }
}
