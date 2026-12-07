import 'dart:io';

import 'package:flutter/material.dart';

import '../models.dart';

/// Illustrated dish picture: the meal photo if there is one, else the dish's emoji on its category colour.
class FoodAvatar extends StatelessWidget {
  const FoodAvatar({super.key, this.food, this.emoji, this.photoPath, this.size = 48});
  final Food? food;
  final String? emoji;
  final String? photoPath;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (photoPath != null && File(photoPath!).existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.28),
        child: Image.file(File(photoPath!), width: size, height: size, fit: BoxFit.cover, cacheWidth: (size * 3).round()),
      );
    }
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: categoryColor(food?.category ?? 'custom'),
        borderRadius: BorderRadius.circular(size * 0.28),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 4, offset: const Offset(0, 2))],
      ),
      child: Text(emoji ?? food?.emoji ?? '🍽️', style: TextStyle(fontSize: size * 0.55)),
    );
  }
}

/// Small coloured label, e.g. "AI estimate" or "Catalogue".
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, required this.color, this.icon});
  final String text;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 12, color: color), const SizedBox(width: 3)],
          Text(text, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600)),
        ]),
      );
}

Widget sourcePill(Food f) {
  if (f.isAiEstimate) return const Pill('AI estimate · unverified', color: Colors.deepOrange, icon: Icons.auto_awesome);
  if (f.isCustom) return const Pill('Your entry', color: Colors.indigo, icon: Icons.edit);
  return const Pill('Catalogue', color: Colors.green, icon: Icons.menu_book);
}
