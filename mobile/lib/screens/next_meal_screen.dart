import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../store.dart';
import '../widgets/charts.dart';
import '../widgets/food_avatar.dart';
import '../widgets/guna.dart';
import '../widgets/slide.dart';

/// "What next": one suggestion per card; swipe to see the others. Details are one tap away, not on screen.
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
  final _cards = PageController(viewportFraction: 0.9);
  int _card = 0;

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
      final r = await Api.of(widget.store).recommend(widget.store.profile, meals, widget.store.foods, now);
      if (mounted) {
        setState(() {
          _result = r;
          _card = 0;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on LlmUnavailable {
      if (mounted) setState(() => _error = 'Suggestions are not available right now. Please try again in a little while.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _logThis(Map<String, dynamic> rec, String slot) async {
    await widget.store.addMeal(MealLog(foodId: rec['food_id'], slot: slot, servings: 1, eatenAt: DateTime.now()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Added ${rec['name']} to your ${pretty(slot)}')));
    widget.onLogged();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) {
      return const Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        CircularProgressIndicator(),
        SizedBox(height: 16),
        Text('Finding good choices for you...', style: TextStyle(fontSize: 17)),
      ]));
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('📡', style: TextStyle(fontSize: 48)),
            const SizedBox(height: 12),
            Text(_error!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17)),
            const SizedBox(height: 16),
            FilledButton(onPressed: _ask, child: const Text('Try again')),
          ]),
        ),
      );
    }
    final r = _result;
    if (r == null) return const SizedBox();
    final recs = r['recommendations'] as List;
    final slot = r['slot'] as String;
    final balance = r['triguna_today'] == null ? null : GunaBalance.fromApi(Map<String, dynamic>.from(r['triguna_today']));
    final remaining = (r['remaining']['kcal'] as num).round();

    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
        child: Row(children: [
          Text(slotEmoji[slot]!, style: const TextStyle(fontSize: 36)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Ideas for your ${pretty(slot)}', style: theme.textTheme.headlineSmall),
              Text('About ${(r['slot_kcal_target'] as num).round()} calories would be right. '
                  '${remaining > 0 ? '$remaining left today.' : ''}', style: theme.textTheme.bodyMedium),
            ]),
          ),
          IconButton(onPressed: _ask, icon: const Icon(Icons.refresh), tooltip: 'Ask again'),
          IconButton(onPressed: () => _howSheet(r), icon: const Icon(Icons.info_outline), tooltip: 'How we chose'),
        ]),
      ),
      if (balance != null && balance.lean != 'none')
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: _BalanceTip(balance: balance),
        ),
      const SizedBox(height: 8),
      Expanded(
        child: recs.isEmpty
            ? const Center(child: Text('No dishes fit right now. Check your food habits in "Me".'))
            : PageView(
                controller: _cards,
                onPageChanged: (i) => setState(() => _card = i),
                children: [
                  for (final (i, rec) in recs.indexed)
                    _SuggestionCard(
                      rank: i + 1,
                      rec: rec,
                      food: widget.store.foods[rec['food_id']],
                      onLog: () => _logThis(rec, slot),
                    ),
                ],
              ),
      ),
      if (recs.length > 1) ...[
        StepDots(count: recs.length, index: _card),
        Text('Swipe to see other ideas', style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline)),
      ],
      const SizedBox(height: 8),
    ]);
  }

  void _howSheet(Map<String, dynamic> r) => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (ctx) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.6,
          builder: (ctx, scroll) => ListView(controller: scroll, padding: const EdgeInsets.all(16), children: [
            Text('How we chose', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 8),
            const Text('We look at what you have eaten today, how much you still need, your body type, the season '
                'and your food habits. Foods you are allergic to or do not eat are never suggested.'),
            if ((r['excluded_count'] as num) > 0) ...[
              const SizedBox(height: 12),
              Text('Left out for you (${r['excluded_count']})', style: Theme.of(ctx).textTheme.titleMedium),
              for (final e in r['excluded_sample'] as List)
                ListTile(
                  dense: true,
                  leading: FoodAvatar(food: widget.store.foods[e['food_id']], size: 32),
                  title: Text(widget.store.foods[e['food_id']]?.name ?? e['food_id']),
                  subtitle: Text(e['reason']),
                ),
            ],
            const SizedBox(height: 12),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Step by step (technical)'),
              children: [for (final t in r['trace'] as List) ListTile(dense: true, title: Text(t))],
            ),
            const SizedBox(height: 8),
            Text(r['disclaimer'], style: Theme.of(ctx).textTheme.bodySmall),
          ]),
        ),
      );
}

class _BalanceTip extends StatelessWidget {
  const _BalanceTip({required this.balance});
  final GunaBalance balance;

  @override
  Widget build(BuildContext context) {
    final color = gunaInfo[balance.lean]?.color ?? Colors.green;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        border: Border.all(color: color.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(children: [
        Text(gunaInfo[balance.lean]?.emoji ?? '🌿', style: const TextStyle(fontSize: 24)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(balance.status, style: TextStyle(fontWeight: FontWeight.w600, color: color)),
            Text(balance.nextAim),
          ]),
        ),
      ]),
    );
  }
}

class _SuggestionCard extends StatelessWidget {
  const _SuggestionCard({required this.rank, required this.rec, required this.food, required this.onLog});
  final int rank;
  final Map<String, dynamic> rec;
  final Food? food;
  final VoidCallback onLog;

  /// Short, plain reasons from the numbers and rules the backend actually used.
  List<String> _reasons() {
    final parts = Map<String, dynamic>.from(rec['score_parts']);
    final rules = (rec['matched_rules'] as List).cast<Map>();
    return [
      if ((parts['nutrition_fit'] as num) >= 1.2) 'The right amount of food for this meal.',
      if ((parts['protein'] as num) >= 0.6) 'Gives you good protein.',
      if (rec['triguna'] == 'sattvic') 'A calming (sattvic) choice.',
      for (final r in rules.where((r) => (r['weight'] as num) > 0).take(2)) r['text'] as String,
      if ((parts['already_eaten_today'] as num) < 0) 'You already had this today, so it is lower on the list.',
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final n = rec['nutrition'];
    final rules = (rec['matched_rules'] as List).cast<Map>();
    final cautions = rules.where((r) => (r['weight'] as num) < 0).map((r) => r['text'] as String).take(2).toList();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Card(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Pill(rank == 1 ? 'Best choice' : 'Idea $rank', color: theme.colorScheme.primary),
              const Spacer(),
              GunaBadge(rec['triguna'] as String?, reason: rec['triguna_reason'] ?? ''),
            ]),
            const SizedBox(height: 12),
            Center(child: FoodAvatar(food: food, size: 110)),
            const SizedBox(height: 12),
            Text(rec['name'], textAlign: TextAlign.center, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
            Text(rec['serving'], textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 6),
            Text('🔥 ${(n['kcal'] as num).round()} calories   💪 ${(n['protein_g'] as num).round()} g protein',
                textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 14),
            Text('Why this is good for you', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            for (final reason in _reasons())
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('✅ '),
                  Expanded(child: Text(reason, style: const TextStyle(fontSize: 15))),
                ]),
              ),
            for (final c in cautions)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('💡 '),
                  Expanded(child: Text(c, style: const TextStyle(fontSize: 15))),
                ]),
              ),
            const SizedBox(height: 14),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: onLog,
              icon: const Icon(Icons.check),
              label: const Text('I ate this', style: TextStyle(fontSize: 17)),
            ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('More details'),
              children: [
                MacroStrip(
                    protein: (n['protein_g'] as num).toDouble(),
                    carbs: (n['carbs_g'] as num).toDouble(),
                    fat: (n['fat_g'] as num).toDouble()),
                const SizedBox(height: 10),
                ScoreBreakdown(parts: Map<String, dynamic>.from(rec['score_parts'])),
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final rule in rules)
                    ActionChip(
                      label: Text(rule['id']),
                      onPressed: () => showDialog(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: Text(rule['id']),
                          content: Text('${rule['text']}\n\n📖 ${rule['source']}\n\n'
                              'Still being checked by an Ayurvedic practitioner.'),
                          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
                        ),
                      ),
                    ),
                ]),
              ],
            ),
          ]),
        ),
      ),
    );
  }
}
