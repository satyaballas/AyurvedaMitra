import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../api.dart';
import '../fuzzy.dart';
import '../models.dart';
import '../store.dart';
import '../widgets/food_avatar.dart';
import '../widgets/guna.dart';
import 'review_meal_screen.dart';

/// Log what you ate: type it in your own words, take/choose a photo, or tap dishes in the picture grid.
class LogMealScreen extends StatefulWidget {
  const LogMealScreen({super.key, required this.store, required this.onSaved});
  final Store store;
  final VoidCallback onSaved;

  @override
  State<LogMealScreen> createState() => _LogMealScreenState();
}

class _LogMealScreenState extends State<LogMealScreen> {
  final _text = TextEditingController();
  String _category = 'all';
  bool? _llm; // null = unknown / server unreachable
  bool _busy = false;
  String? _photo;

  static const _categories = [
    ('all', 'All', '🍽️'), ('breakfast', 'Breakfast', '🌅'), ('main', 'Rice & mains', '🍚'), ('staple', 'Breads', '🫓'),
    ('dal', 'Dal', '🥘'), ('curry', 'Curries', '🍛'), ('protein', 'Eggs', '🥚'), ('snack', 'Snacks', '🥟'),
    ('fruit', 'Fruit', '🍎'), ('drink', 'Drinks', '☕'), ('mine', 'My dishes', '⭐'),
  ];

  @override
  void initState() {
    super.initState();
    Api(widget.store.apiUrl, widget.store.apiToken).capabilities().then((c) {
      if (mounted) setState(() => _llm = c == null ? null : c['llm'] == true);
    });
  }

  Api get _api => Api(widget.store.apiUrl, widget.store.apiToken);

  Future<void> _review(List<DraftItem> items, {String? note}) async {
    if (items.isEmpty) {
      _snack(note ?? 'I could not find any dishes in that. Try naming them, e.g. "2 idli and sambar".');
      return;
    }
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => ReviewMealScreen(store: widget.store, items: items, photoPath: _photo, note: note)));
    if (saved == true) {
      _text.clear();
      setState(() => _photo = null);
      widget.onSaved();
    }
  }

  Future<void> _parseText() async {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    List<DraftItem> items;
    String? note;
    try {
      final resp = await _api.parseText(text);
      items = draftsFromParse(resp, widget.store.foods);
      note = (resp['notes'] as String?)?.isNotEmpty == true ? resp['notes'] : null;
      if (mounted) setState(() => _llm = true);
    } on LlmUnavailable {
      items = fuzzyParse(text, widget.store.foodList);
      note = 'Matched offline (Claude is not available on the server). Check each match.';
      if (mounted) setState(() => _llm = false);
    } on ApiException {
      items = fuzzyParse(text, widget.store.foodList);
      note = 'Server not reachable — matched offline on your phone. Check each match.';
      if (mounted) setState(() => _llm = null);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) _review(items, note: note);
  }

  Future<void> _pickPhoto(ImageSource source) async {
    final x = await ImagePicker().pickImage(source: source, maxWidth: 768, maxHeight: 768, imageQuality: 70);
    if (x == null) return;
    final path = await widget.store.keepPhoto(x.path);
    setState(() {
      _photo = path;
      _busy = true;
    });
    try {
      final resp = await _api.parsePhoto(await File(path).readAsBytes(), note: _text.text.trim());
      if (!mounted) return;
      setState(() => _busy = false);
      await _review(draftsFromParse(resp, widget.store.foods),
          note: (resp['notes'] as String?)?.isNotEmpty == true ? resp['notes'] : 'Recognised from your photo. Check each dish.');
    } on LlmUnavailable {
      _photoFallback('Photo recognition needs Claude on the server, which is not set up yet.');
    } on ApiException {
      _photoFallback('The server is not reachable, so the photo cannot be recognised right now.');
    }
  }

  void _photoFallback(String why) {
    if (!mounted) return;
    setState(() => _busy = false);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.photo_camera_back_outlined),
        title: const Text('Photo saved'),
        content: Text('$why\n\nType what is in the photo above and tap the arrow — the picture will be attached to the meal.'),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
      ),
    );
  }

  void _snack(String s) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foods = _category == 'mine'
        ? widget.store.customFoods
        : widget.store.catalogue.where((f) => _category == 'all' || f.category == _category).toList();
    return Stack(children: [
      CustomScrollView(slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          sliver: SliverList.list(children: [
            Row(children: [
              Expanded(child: Text('What did you eat?', style: theme.textTheme.headlineSmall)),
              _modeChip(),
            ]),
            const SizedBox(height: 10),
            if (_photo != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  FoodAvatar(photoPath: _photo, size: 56),
                  const SizedBox(width: 8),
                  const Expanded(child: Text('Photo will be attached to this meal')),
                  IconButton(onPressed: () => setState(() => _photo = null), icon: const Icon(Icons.close)),
                ]),
              ),
            TextField(
              key: const Key('meal_text'),
              controller: _text,
              minLines: 2,
              maxLines: 4,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _parseText(),
              decoration: InputDecoration(
                hintText: 'In your own words, e.g. "3 idli with sambar and a cup of chai" or "paneer butter masala and 2 rotis"',
                filled: true,
                fillColor: theme.colorScheme.surface,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                suffixIcon: IconButton.filled(
                    key: const Key('parse_button'), onPressed: _busy ? null : _parseText, icon: const Icon(Icons.arrow_upward)),
              ),
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: _BigButton(
                    icon: Icons.photo_camera, label: 'Take a photo', onTap: _busy ? null : () => _pickPhoto(ImageSource.camera)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _BigButton(
                    icon: Icons.photo_library, label: 'From gallery', onTap: _busy ? null : () => _pickPhoto(ImageSource.gallery)),
              ),
            ]),
            const SizedBox(height: 18),
            Text('Or tap a dish', style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            SizedBox(
              height: 40,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final c in _categories)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text('${c.$3} ${c.$2}'),
                      selected: _category == c.$1,
                      onSelected: (_) => setState(() => _category = c.$1),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 8),
          ]),
        ),
        if (foods.isEmpty)
          const SliverToBoxAdapter(
              child: Padding(padding: EdgeInsets.all(24), child: Text('Dishes you add by typing or photo appear here.'))),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 120, mainAxisSpacing: 8, crossAxisSpacing: 8, childAspectRatio: 0.78),
            itemCount: foods.length,
            itemBuilder: (_, i) => _DishTile(
              food: foods[i],
              allergyClash: foods[i].allergens.any(widget.store.profile.allergies.contains),
              onTap: () => _review([DraftItem(text: foods[i].name, food: foods[i], kind: foods[i].isCustom ? 'user' : 'catalogue')]),
            ),
          ),
        ),
      ]),
      if (_busy)
        Container(
          color: Colors.black26,
          alignment: Alignment.center,
          child: const Card(
              child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              CircularProgressIndicator(),
              SizedBox(height: 12),
              Text('Working out what you ate...'),
            ]),
          )),
        ),
    ]);
  }

  Widget _modeChip() {
    final (label, color, icon) = switch (_llm) {
      true => ('Claude on', Colors.green, Icons.auto_awesome),
      false => ('Offline matching', Colors.orange, Icons.spellcheck),
      null => ('Server offline', Colors.grey, Icons.cloud_off),
    };
    return Pill(label, color: color, icon: icon);
  }
}

class _BigButton extends StatelessWidget {
  const _BigButton({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.primaryContainer,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(children: [
            Icon(icon, size: 30, color: scheme.onPrimaryContainer),
            const SizedBox(height: 4),
            Text(label, style: TextStyle(color: scheme.onPrimaryContainer, fontWeight: FontWeight.w600)),
          ]),
        ),
      ),
    );
  }
}

class _DishTile extends StatelessWidget {
  const _DishTile({required this.food, required this.onTap, required this.allergyClash});
  final Food food;
  final VoidCallback onTap;
  final bool allergyClash;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: Key('food_${food.id}'),
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Column(children: [
            Stack(children: [
              FoodAvatar(food: food, size: 60),
              if (allergyClash)
                const Positioned(right: 0, top: 0, child: Icon(Icons.warning_amber_rounded, color: Colors.red, size: 18)),
              Positioned(left: 0, bottom: 0, child: GunaDot(food.triguna)),
            ]),
            const SizedBox(height: 4),
            Text(food.name, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            Text('${food.kcal.round()} kcal', style: const TextStyle(fontSize: 11)),
          ]),
        ),
      ),
    );
  }
}
