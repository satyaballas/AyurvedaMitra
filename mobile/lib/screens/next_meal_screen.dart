import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../store.dart';

class NextMealScreen extends StatefulWidget {
  const NextMealScreen({super.key, required this.store});
  final Store store;

  @override
  State<NextMealScreen> createState() => _NextMealScreenState();
}

class _NextMealScreenState extends State<NextMealScreen> {
  Map<String, dynamic>? _result;
  String? _error;
  bool _loading = false;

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
      final r = await Api(widget.store.apiUrl).recommend(widget.store.profile, meals, now);
      if (mounted) setState(() => _result = r);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = _result;
    return Scaffold(
      appBar: AppBar(title: const Text('What should I eat next?'), actions: [
        IconButton(onPressed: _loading ? null : _ask, icon: const Icon(Icons.refresh), tooltip: 'Ask again'),
      ]),
      body: _loading
          ? const Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
              CircularProgressIndicator(), SizedBox(height: 12), Text('Checking today\'s meals and rules...')]))
          : _error != null
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.cloud_off, size: 48),
                    const SizedBox(height: 12),
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: _ask, child: const Text('Try again')),
                  ]),
                )
              : r == null
                  ? const SizedBox()
                  : ListView(padding: const EdgeInsets.all(16), children: [
                      Text('Next: ${pretty(r['slot'])} · season: ${pretty(r['season'])}',
                          style: theme.textTheme.titleMedium),
                      Text('About ${(r['slot_kcal_target'] as num).round()} kcal for this meal · '
                          '${(r['remaining']['kcal'] as num).round()} kcal left today'),
                      const SizedBox(height: 12),
                      for (final (i, rec) in (r['recommendations'] as List).indexed) _RecCard(rank: i + 1, rec: rec),
                      if ((r['excluded_count'] as num) > 0)
                        ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          title: Text('${r['excluded_count']} dishes left out by your constraints'),
                          children: [
                            for (final e in r['excluded_sample'] as List)
                              ListTile(
                                dense: true,
                                title: Text(widget.store.foods[e['food_id']]?.name ?? e['food_id']),
                                subtitle: Text(e['reason']),
                              ),
                          ],
                        ),
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: Text('How this was worked out'
                            '${(r['validation']['passed'] as bool) ? '' : ' (validator fixed issues)'}'),
                        children: [
                          for (final t in r['trace'] as List)
                            Align(alignment: Alignment.centerLeft, child: Text('• $t', style: theme.textTheme.bodySmall)),
                          for (final t in r['validation']['issues'] as List)
                            Align(alignment: Alignment.centerLeft, child: Text('! $t', style: theme.textTheme.bodySmall)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(r['disclaimer'],
                          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline)),
                    ]),
    );
  }
}

class _RecCard extends StatelessWidget {
  const _RecCard({required this.rank, required this.rec});
  final int rank;
  final Map<String, dynamic> rec;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final n = rec['nutrition'];
    final rules = rec['matched_rules'] as List;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            CircleAvatar(radius: 14, child: Text('$rank')),
            const SizedBox(width: 10),
            Expanded(child: Text(rec['name'], style: theme.textTheme.titleMedium)),
          ]),
          const SizedBox(height: 4),
          Text('${rec['serving']} · ${(n['kcal'] as num).round()} kcal · P ${(n['protein_g'] as num).round()} g · '
              'C ${(n['carbs_g'] as num).round()} g · F ${(n['fat_g'] as num).round()} g',
              style: theme.textTheme.bodySmall),
          const SizedBox(height: 8),
          Text(rec['explanation']),
          if (rec['explanation_source'] == 'template')
            Text('(standard explanation; AI explanation unavailable)', style: theme.textTheme.bodySmall),
          if (rules.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final rule in rules)
                ActionChip(
                  avatar: Icon((rule['weight'] as num) >= 0 ? Icons.thumb_up_alt_outlined : Icons.info_outline, size: 16),
                  label: Text(rule['id']),
                  onPressed: () => showDialog(
                    context: context,
                    builder: (_) => AlertDialog(
                      title: Text(rule['id']),
                      content: Text('${rule['text']}\n\nSource: ${rule['source']}\nStatus: ${rule['review_status']} '
                          '(pending practitioner review)'),
                      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
                    ),
                  ),
                ),
            ]),
          ],
        ]),
      ),
    );
  }
}
