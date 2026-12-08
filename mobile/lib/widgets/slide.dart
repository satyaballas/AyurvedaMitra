import 'package:flutter/material.dart';

/// One full-screen step in a slide flow: big heading, short explanation, content, and one clear button.
class Slide extends StatelessWidget {
  const Slide({
    super.key,
    this.emoji,
    this.image,
    required this.title,
    this.subtitle,
    required this.child,
    this.nextLabel = 'Next',
    this.onNext,
    this.secondary,
  });
  final String? emoji;
  final Widget? image;
  final String title;
  final String? subtitle;
  final Widget child;
  final String nextLabel;
  final VoidCallback? onNext; // null = button disabled
  final Widget? secondary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(children: [
      Expanded(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (image != null) Center(child: image!),
            if (emoji != null) Text(emoji!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 56)),
            const SizedBox(height: 12),
            Text(title, textAlign: TextAlign.center, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
            if (subtitle != null) ...[
              const SizedBox(height: 8),
              Text(subtitle!, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ],
            const SizedBox(height: 24),
            child,
          ]),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56), textStyle: const TextStyle(fontSize: 18)),
            onPressed: onNext,
            child: Text(nextLabel),
          ),
          if (secondary != null) ...[const SizedBox(height: 4), secondary!],
        ]),
      ),
    ]);
  }
}

/// Large tappable answer card (used for single-choice questions).
class ChoiceCard extends StatelessWidget {
  const ChoiceCard({super.key, required this.label, this.emoji, required this.selected, required this.onTap});
  final String label;
  final String? emoji;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Material(
        color: selected ? scheme.primaryContainer : scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: selected ? scheme.primary : scheme.outlineVariant, width: selected ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: Row(children: [
              if (emoji != null) ...[Text(emoji!, style: const TextStyle(fontSize: 26)), const SizedBox(width: 12)],
              Expanded(child: Text(label, style: const TextStyle(fontSize: 17))),
              Icon(selected ? Icons.check_circle : Icons.circle_outlined, color: selected ? scheme.primary : scheme.outline),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Dots showing where you are in a slide flow.
class StepDots extends StatelessWidget {
  const StepDots({super.key, required this.count, required this.index});
  final int count, index;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      for (var i = 0; i < count; i++)
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.symmetric(horizontal: 3),
          width: i == index ? 18 : 7,
          height: 7,
          decoration: BoxDecoration(
            color: i == index ? scheme.primary : scheme.outlineVariant,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
    ]);
  }
}
