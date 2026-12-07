import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../store.dart';
import '../widgets/charts.dart';
import '../widgets/food_avatar.dart';
import '../widgets/guna.dart';

class NextMealScreen extends StatefulWidget {
  const NextMealScreen({super.key, required this.store, required this.onLogged});
  final Store store;
  final VoidCallback onLogged;

  @override
  State<NextMealScreen> createState() => _NextMealScreenState();
}

class _NextMealScreenState extends State<NextMealScreen> {
  Map<String, dynamic>? _result;
  String? _error;
  bool _loading = false;
  int _expanded = 0;

  @override
  void initState() {
    super.initState();
    _ask();
  }

  Future<void> _ask() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final now = DateTime.now();
      final meals = await widget.store.mealsOn(now);
      final r = await Api(widget.store.apiUrl, widget.store.apiToken).recommend(widget.store.profile, meals, widget.store.foods, now);
      if (mounted) setState(() => _result = r);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on LlmUnavailable catch (e) {
      if (mounted) setState(() => _error = 'Server error: ${e.reason}');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _logThis(Map<String, dynamic> rec, String slot) async {
    await widget.store.addMeal(MealLog(foodId: rec['food_id'], slot: slot, servings: 1, eatenAt: DateTime.now()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Logged ${rec['name']} for ${pretty(slot)}')));
    widget.onLogged();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) {
      return const Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        CircularProgressIndicator(),
        SizedBox(height: 12),
        Text('Balancing today\'s meals, your profile and the season...'),
      ]));
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('📡', style: TextStyle(fontSize: 48)),
            const SizedBox(height: 12),
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: _ask, child: const Text('Try again')),
          ]),
        ),
      );
    }
    final r = _result;
    if (r == null) return const SizedBox();
    final recs = r['recommendations'] as List;
    final slot = r['slot'] as String;
    final remaining = (r['remaining']['kcal'] as num).toDouble();
    final target = (r['targets']['kcal'] as num).toDouble();
    return RefreshIndicator(
      onRefresh: _ask,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          Text(slotEmoji[slot]!, style: const TextStyle(fontSize: 36)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('For your ${pretty(slot)}', style: theme.textTheme.headlineSmall),
              Text('Season: ${pretty(r['season'])} · aim for ~${(r['slot_kcal_target'] as num).round()} kcal',
                  style: theme.textTheme.bodyMedium),
            ]),
          ),
          IconButton(onPressed: _ask, icon: const Icon(Icons.refresh), tooltip: 'Ask again'),
        ]),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
              value: target <= 0 ? 0 : ((target - remaining) / target).clamp(0.0, 1.0), minHeight: 10),
        ),
        Text('${(target - remaining).round()} of ${target.round()} kcal eaten today · ${remaining.round()} left',
            style: theme.textTheme.bodySmall),
        const SizedBox(height: 12),
        if (r['triguna_today'] != null)
          GunaCard(balance: GunaBalance.fromApi(Map<String, dynamic>.from(r['triguna_today'])), title: 'Today so far'),
        const SizedBox(height: 4),
        for (final (i, rec) in recs.indexed)
          _RecCard(
            rank: i + 1,
            rec: rec,
            food: widget.store.foods[rec['food_id']],
            expanded: _expanded == i,
            onToggle: () => setState(() => _expanded = _expanded == i ? -1 : i),
            onLog: () => _logThis(rec, slot),
          ),
        if ((r['excluded_count'] as num) > 0)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            leading: const Icon(Icons.block, color: Colors.red),
            title: Text('${r['excluded_count']} dishes left out for you'),
            children: [
              for (final e in r['excluded_sample'] as List)
                ListTile(
                  dense: true,
                  leading: FoodAvatar(food: widget.store.foods[e['food_id']], size: 32),
                  title: Text(widget.store.foods[e['food_id']]?.name ?? e['food_id']),
                  subtitle: Text(e['reason']),
                ),
            ],
          ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          leading: const Icon(Icons.account_tree_outlined),
          title: Text('How this was worked out'
              '${(r['validation']['passed'] as bool) ? '' : ' (validator fixed issues)'}'),
          children: [
            for (final (i, t) in (r['trace'] as List).indexed)
              ListTile(
                dense: true,
                leading: CircleAvatar(radius: 12, child: Text('${i + 1}', style: const TextStyle(fontSize: 11))),
                title: Text(t, style: theme.textTheme.bodySmall),
              ),
            for (final t in r['validation']['issues'] as List)
              ListTile(dense: true, leading: const Icon(Icons.shield_outlined), title: Text(t)),
          ],
        ),
        const SizedBox(height: 8),
        Text(r['disclaimer'], style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline)),
      ]),
    );
  }
}

class _RecCard extends StatelessWidget {
  const _RecCard({
    required this.rank,
    required this.rec,
    required this.food,
    required this.expanded,
    required this.onToggle,
    required this.onLog,
  });
  final int rank;
  final Map<String, dynamic> rec;
  final Food? food;
  final bool expanded;
  final VoidCallback onToggle, onLog;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final n = rec['nutrition'];
    final rules = rec['matched_rules'] as List;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onToggle,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Stack(clipBehavior: Clip.none, children: [
                FoodAvatar(food: food, size: 64),
                Positioned(
                  left: -6,
                  top: -6,
                  child: CircleAvatar(
                      radius: 11, backgroundColor: theme.colorScheme.primary,
                      child: Text('$rank', style: const TextStyle(fontSize: 11, color: Colors.white))),
                ),
              ]),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(rec['name'], style: theme.textTheme.titleMedium),
                  Text(rec['serving'], style: theme.textTheme.bodySmall),
                  const SizedBox(height: 4),
                  GunaBadge(rec['triguna'] as String?, reason: rec['triguna_reason'] ?? ''),
                  const SizedBox(height: 4),
                  Wrap(spacing: 10, children: [
                    _stat('🔥', '${(n['kcal'] as num).round()} kcal'),
                    _stat('💪', '${(n['protein_g'] as num).round()} g protein'),
                  ]),
                ]),
              ),
              Icon(expanded ? Icons.expand_less : Icons.expand_more),
            ]),
            const SizedBox(height: 8),
            MacroStrip(
                protein: (n['protein_g'] as num).toDouble(),
                carbs: (n['carbs_g'] as num).toDouble(),
                fat: (n['fat_g'] as num).toDouble()),
            if (expanded) ...[
              const SizedBox(height: 10),
              Text(rec['explanation']),
              if (rec['explanation_source'] == 'template')
                Text('Standard explanation (AI explanations need Claude on the server).', style: theme.textTheme.bodySmall),
              const SizedBox(height: 10),
              Text('Why it ranked here', style: theme.textTheme.labelLarge),
              const SizedBox(height: 4),
              ScoreBreakdown(parts: Map<String, dynamic>.from(rec['score_parts'])),
              if (rules.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('Ayurvedic rules (tap for source)', style: theme.textTheme.labelLarge),
                const SizedBox(height: 4),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final rule in rules)
                    ActionChip(
                      avatar: Icon(
                          (rule['weight'] as num) >= 0 ? Icons.thumb_up_alt_outlined : Icons.do_not_disturb_on_outlined,
                          size: 16, color: (rule['weight'] as num) >= 0 ? Colors.green : Colors.red),
                      label: Text(rule['id']),
                      onPressed: () => showDialog(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: Text(rule['id']),
                          content: Text('${rule['text']}\n\n📖 ${rule['source']}\n\nStatus: ${rule['review_status']} '
                              '(pending practitioner review)'),
                          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
                        ),
                      ),
                    ),
                ]),
              ],
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonalIcon(onPressed: onLog, icon: const Icon(Icons.check), label: const Text('I ate this')),
              ),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _stat(String emoji, String text) => Row(mainAxisSize: MainAxisSize.min, children: [
        Text(emoji),
        const SizedBox(width: 3),
        Text(text, style: const TextStyle(fontWeight: FontWeight.w600)),
      ]);
}
