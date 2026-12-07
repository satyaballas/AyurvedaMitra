import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../widgets/charts.dart';
import '../widgets/food_avatar.dart';
import '../widgets/guna.dart';

/// Check what was understood, fix servings or matches, then save everything in one go.
class ReviewMealScreen extends StatefulWidget {
  const ReviewMealScreen({super.key, required this.store, required this.items, this.photoPath, this.note});
  final Store store;
  final List<DraftItem> items;
  final String? photoPath;
  final String? note;

  @override
  State<ReviewMealScreen> createState() => _ReviewMealScreenState();
}

class _ReviewMealScreenState extends State<ReviewMealScreen> {
  late final List<DraftItem> _items = widget.items;
  late String _slot = slotForTime(DateTime.now());

  Nutrients get _total {
    final n = Nutrients();
    for (final i in _items) {
      if (i.food != null) n.add(i.food!, i.servings);
    }
    return n;
  }

  GunaBalance _mealGuna() {
    final foods = <String, Food>{};
    final logs = <MealLog>[];
    for (final (i, it) in _items.indexed) {
      if (it.food == null) continue;
      foods['d$i'] = it.food!;
      logs.add(MealLog(foodId: 'd$i', slot: _slot, servings: it.servings, eatenAt: DateTime.now()));
    }
    return GunaBalance.of(logs, foods);
  }

  bool get _canSave => _items.isNotEmpty && _items.every((i) => i.food != null);

  Future<void> _save() async {
    final now = DateTime.now();
    for (final i in _items) {
      var f = i.food!;
      if (f.isCustom) f = await widget.store.saveCustomFood(f);
      await widget.store.addMeal(
          MealLog(foodId: f.id, slot: _slot, servings: i.servings, eatenAt: now, photoPath: widget.photoPath));
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Added ${_items.length} item${_items.length == 1 ? '' : 's'} to ${pretty(_slot)}')));
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = _total;
    return Scaffold(
      appBar: AppBar(title: const Text('Check your meal')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            key: const Key('save_meal_button'),
            onPressed: _canSave ? _save : null,
            icon: const Icon(Icons.check),
            label: Text(_canSave ? 'Add ${t.kcal.round()} kcal to ${pretty(_slot)}' : 'Resolve the items marked in red'),
          ),
        ),
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (widget.photoPath != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AspectRatio(aspectRatio: 16 / 9, child: FoodAvatar(photoPath: widget.photoPath, size: 600)),
          ),
        if (widget.note != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              const Icon(Icons.info_outline, size: 18),
              const SizedBox(width: 6),
              Expanded(child: Text(widget.note!, style: theme.textTheme.bodySmall)),
            ]),
          ),
        SegmentedButton<String>(
          segments: [for (final s in slots) ButtonSegment(value: s, label: Text(slotEmoji[s]!), tooltip: pretty(s))],
          selected: {_slot},
          onSelectionChanged: (v) => setState(() => _slot = v.first),
          showSelectedIcon: false,
        ),
        Center(child: Text(pretty(_slot), style: theme.textTheme.labelLarge)),
        const SizedBox(height: 8),
        for (final (idx, item) in _items.indexed) _itemCard(idx, item),
        TextButton.icon(onPressed: _addFromCatalogue, icon: const Icon(Icons.add), label: const Text('Add another dish')),
        if (t.kcal > 0) ...[
          const SizedBox(height: 8),
          Text('This meal: ${t.kcal.round()} kcal · P ${t.protein.round()} g · C ${t.carbs.round()} g · F ${t.fat.round()} g',
              style: theme.textTheme.titleSmall),
          const SizedBox(height: 6),
          MacroStrip(protein: t.protein, carbs: t.carbs, fat: t.fat),
          const SizedBox(height: 12),
          Text('Guna of this meal', style: theme.textTheme.titleSmall),
          const SizedBox(height: 6),
          GunaBar(balance: _mealGuna()),
        ],
      ]),
    );
  }

  Widget _itemCard(int idx, DraftItem item) {
    final theme = Theme.of(context);
    final f = item.food;
    final allergens = f?.allergens.where(widget.store.profile.allergies.contains).toList() ?? [];
    return Card(
      color: f == null ? Colors.red.shade50 : null,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            FoodAvatar(food: f, emoji: f?.emoji ?? '❓', size: 52),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(f?.name ?? 'Not recognised', style: theme.textTheme.titleMedium),
                Text('"${item.text}"', style: theme.textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 3),
                Wrap(spacing: 4, runSpacing: 2, children: [
                  if (f != null) GunaBadge(f.triguna, reason: f.trigunaReason),
                  if (f != null) sourcePill(f),
                  if (item.kind == 'fuzzy' && item.confidence != 'high')
                    const Pill('Best guess', color: Colors.orange, icon: Icons.help_outline),
                ]),
              ]),
            ),
            IconButton(onPressed: () => setState(() => _items.removeAt(idx)), icon: const Icon(Icons.delete_outline)),
          ]),
          if (allergens.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('⚠ Contains your allergen: ${allergens.join(', ')}', style: const TextStyle(color: Colors.red)),
            ),
          for (final w in item.warnings)
            Text('⚠ $w', style: theme.textTheme.bodySmall?.copyWith(color: Colors.deepOrange)),
          if (f != null) ...[
            const SizedBox(height: 6),
            Row(children: [
              IconButton.outlined(
                  onPressed: item.servings > 0.25 ? () => setState(() => item.servings -= 0.25) : null,
                  icon: const Icon(Icons.remove)),
              Expanded(
                child: Column(children: [
                  Text('${_fmt(item.servings)} × ${f.serving}', textAlign: TextAlign.center),
                  Text('${(f.kcal * item.servings).round()} kcal · P ${(f.protein * item.servings).round()} g',
                      style: theme.textTheme.titleSmall),
                ]),
              ),
              IconButton.outlined(
                  onPressed: item.servings < 10 ? () => setState(() => item.servings += 0.25) : null,
                  icon: const Icon(Icons.add)),
            ]),
          ],
          Wrap(spacing: 6, runSpacing: 4, children: [
            for (final alt in item.alternatives.take(3))
              ActionChip(
                avatar: Text(alt.emoji),
                label: Text(alt.name),
                onPressed: () => setState(() {
                  item.food = alt;
                  item.kind = alt.isCustom ? 'user' : 'catalogue';
                  item.alternatives = item.alternatives.where((a) => a.id != alt.id).toList();
                  item.warnings = [];
                }),
              ),
            ActionChip(
              avatar: const Icon(Icons.search, size: 16),
              label: const Text('Pick dish'),
              onPressed: () => _pickFor(item),
            ),
            ActionChip(
              avatar: const Icon(Icons.edit, size: 16),
              label: Text(f != null && f.isCustom ? 'Edit nutrition' : 'Enter my own'),
              onPressed: () => _editCustom(item),
            ),
          ]),
        ]),
      ),
    );
  }

  Future<Food?> _searchDish() => showModalBottomSheet<Food>(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => _DishSearchSheet(foods: widget.store.foodList),
      );

  Future<void> _pickFor(DraftItem item) async {
    final f = await _searchDish();
    if (f != null) {
      setState(() {
        item.food = f;
        item.kind = f.isCustom ? 'user' : 'catalogue';
        item.warnings = [];
      });
    }
  }

  Future<void> _addFromCatalogue() async {
    final f = await _searchDish();
    if (f != null) setState(() => _items.add(DraftItem(text: f.name, food: f, kind: f.isCustom ? 'user' : 'catalogue')));
  }

  Future<void> _editCustom(DraftItem item) async {
    final f = item.food;
    final name = TextEditingController(text: f?.name ?? _titleCase(item.text));
    final serving = TextEditingController(text: f?.serving ?? '1 serving');
    final kcal = TextEditingController(text: f == null ? '' : f.kcal.round().toString());
    final protein = TextEditingController(text: f == null ? '' : f.protein.round().toString());
    final carbs = TextEditingController(text: f == null ? '' : f.carbs.round().toString());
    final fat = TextEditingController(text: f == null ? '' : f.fat.round().toString());
    String? guna = f?.triguna;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setD) => AlertDialog(
        title: const Text('Your dish'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
            TextField(controller: serving, decoration: const InputDecoration(labelText: 'One serving is')),
            for (final (c, l) in [(kcal, 'Energy (kcal)'), (protein, 'Protein (g)'), (carbs, 'Carbs (g)'), (fat, 'Fat (g)')])
              TextField(controller: c, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: l)),
            const SizedBox(height: 12),
            const Align(alignment: Alignment.centerLeft, child: Text('Guna (if you know it)')),
            Wrap(spacing: 6, children: [
              for (final g in gunas)
                ChoiceChip(
                  label: Text('${gunaInfo[g]!.emoji} ${gunaInfo[g]!.label}'),
                  selected: guna == g,
                  onSelected: (on) => setD(() => guna = on ? g : null),
                ),
            ]),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Use')),
        ],
      )),
    );
    final k = double.tryParse(kcal.text);
    if (ok != true || k == null || name.text.trim().isEmpty) return;
    setState(() {
      item.food = Food.custom(
        id: f != null && f.isCustom ? f.id : 'custom_${DateTime.now().microsecondsSinceEpoch}',
        name: name.text.trim(),
        serving: serving.text.trim().isEmpty ? '1 serving' : serving.text.trim(),
        kcal: k,
        protein: double.tryParse(protein.text) ?? 0,
        carbs: double.tryParse(carbs.text) ?? 0,
        fat: double.tryParse(fat.text) ?? 0,
        source: 'user',
        emoji: f?.emoji ?? '🍽️',
        triguna: guna,
      );
      item.kind = 'user';
      item.warnings = [];
    });
  }
}

String _fmt(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();
String _titleCase(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

class _DishSearchSheet extends StatefulWidget {
  const _DishSearchSheet({required this.foods});
  final List<Food> foods;

  @override
  State<_DishSearchSheet> createState() => _DishSearchSheetState();
}

class _DishSearchSheetState extends State<_DishSearchSheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final list = widget.foods.where((f) => _q.isEmpty || f.matches(_q)).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              autofocus: true,
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search dishes'),
              onChanged: (v) => setState(() => _q = v.trim()),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: list.length,
              itemBuilder: (_, i) => ListTile(
                leading: FoodAvatar(food: list[i], size: 40),
                title: Text(list[i].name),
                subtitle: Text('${list[i].serving} · ${list[i].kcal.round()} kcal'),
                onTap: () => Navigator.pop(context, list[i]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
