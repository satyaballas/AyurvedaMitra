import 'package:flutter/material.dart';

import '../models.dart';

/// Highlighted sattvic / rajasic / tamasic label. Tap to see why the dish has that class.
class GunaBadge extends StatelessWidget {
  const GunaBadge(this.triguna, {super.key, this.reason = '', this.large = false});
  final String? triguna;
  final String reason;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final g = gunaInfo[triguna];
    if (g == null) {
      return _chip(context, '❔', 'Not sure', Colors.grey, 'We do not know yet whether this dish is calming, stimulating or heavy.');
    }
    return _chip(context, g.emoji, '${g.label} (${g.sanskrit})', g.color,
        '${g.meaning}.${reason.isEmpty ? '' : '\n\nWhy this dish: $reason.'}');
  }

  Widget _chip(BuildContext context, String emoji, String label, Color color, String detail) => GestureDetector(
        onTap: () => showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('$emoji $label'),
            content: Text('$detail\n\nAyurveda groups food into three kinds: calming (sattvic), stimulating (rajasic) '
                'and heavy (tamasic), as described in the Bhagavad Gita (17.8-10). Traditions differ on some foods; '
                'this list is still being checked by an Ayurvedic practitioner.'),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
          ),
        ),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: large ? 12 : 8, vertical: large ? 5 : 2),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            border: Border.all(color: color.withValues(alpha: 0.55)),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(emoji, style: TextStyle(fontSize: large ? 15 : 11)),
            const SizedBox(width: 4),
            Text(label,
                style: TextStyle(fontSize: large ? 14 : 11, color: color, fontWeight: FontWeight.w700)),
          ]),
        ),
      );
}

/// Small corner dot for dish tiles.
class GunaDot extends StatelessWidget {
  const GunaDot(this.triguna, {super.key});
  final String? triguna;

  @override
  Widget build(BuildContext context) {
    final g = gunaInfo[triguna];
    if (g == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: g.color, width: 1.5)),
      child: Text(g.emoji, style: const TextStyle(fontSize: 10)),
    );
  }
}

/// Stacked bar of the sattvic / rajasic / tamasic share, with a legend.
class GunaBar extends StatelessWidget {
  const GunaBar({super.key, required this.balance, this.height = 16});
  final GunaBalance balance;
  final double height;

  @override
  Widget build(BuildContext context) {
    final parts = [
      for (final g in [...gunas, 'unknown'])
        if ((balance.share[g] ?? 0) > 0) (g, balance.share[g]!),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(height / 2),
        child: SizedBox(
          height: height,
          child: parts.isEmpty
              ? Container(color: Colors.grey.shade200)
              : Row(children: [
                  for (final (g, v) in parts)
                    Expanded(
                      flex: (v * 1000).round().clamp(1, 1000),
                      child: Container(color: gunaInfo[g]?.color ?? Colors.grey.shade400),
                    ),
                ]),
        ),
      ),
      const SizedBox(height: 6),
      Wrap(spacing: 12, runSpacing: 4, children: [
        for (final g in gunas)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: gunaInfo[g]!.color, shape: BoxShape.circle)),
            const SizedBox(width: 4),
            Text('${gunaInfo[g]!.label} ${((balance.share[g] ?? 0) * 100).round()}%', style: const TextStyle(fontSize: 12)),
          ]),
        if ((balance.share['unknown'] ?? 0) > 0)
          Text('Unknown ${((balance.share['unknown']!) * 100).round()}%', style: const TextStyle(fontSize: 12)),
      ]),
    ]);
  }
}

/// Today's guna balance, highlighted, with what the next meal should lean toward.
class GunaCard extends StatelessWidget {
  const GunaCard({super.key, required this.balance, this.title = "Today's food balance", this.onSuggest});
  final GunaBalance balance;
  final String title;
  final VoidCallback? onSuggest;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lean = gunaInfo[balance.lean];
    final color = lean?.color ?? theme.colorScheme.primary;
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: color, width: 1.5)),
      color: color.withValues(alpha: 0.05),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(title, style: theme.textTheme.titleMedium)),
            if (lean != null) GunaBadge(balance.lean, large: true),
          ]),
          const SizedBox(height: 4),
          Text(balance.status, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600, color: color)),
          const SizedBox(height: 10),
          GunaBar(balance: balance),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: gunaInfo['sattvic']!.color.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(children: [
              const Text('🌿', style: TextStyle(fontSize: 22)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Next meal tip', style: theme.textTheme.labelLarge),
                  Text(balance.nextAim),
                ]),
              ),
              if (onSuggest != null)
                IconButton.filledTonal(onPressed: onSuggest, icon: const Icon(Icons.arrow_forward), tooltip: 'Suggest'),
            ]),
          ),
        ]),
      ),
    );
  }
}
