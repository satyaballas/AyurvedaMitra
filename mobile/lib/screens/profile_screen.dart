import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../store.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.store, required this.onSaved});
  final Store store;
  final VoidCallback onSaved;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final Profile _p = widget.store.profile;
  late final _name = TextEditingController(text: _p.name);
  late final _kcal = TextEditingController(text: '${_p.dailyKcal}');
  late final _protein = TextEditingController(text: '${_p.proteinG}');
  late final _api = TextEditingController(text: widget.store.apiUrl);
  late final _token = TextEditingController(text: widget.store.apiToken);
  bool _showToken = false;
  String? _serverStatus;

  Future<void> _save() async {
    _p
      ..name = _name.text.trim()
      ..dailyKcal = (int.tryParse(_kcal.text) ?? 2000).clamp(800, 5000)
      ..proteinG = (int.tryParse(_protein.text) ?? 60).clamp(10, 300);
    await widget.store.saveProfile(_p);
    await widget.store.setApiUrl(_api.text);
    await widget.store.setApiToken(_token.text);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile saved')));
    widget.onSaved();
  }

  Future<void> _testServer() async {
    setState(() => _serverStatus = 'Checking...');
    final caps = await Api(_api.text.trim().replaceAll(RegExp(r'/+$'), ''), _token.text.trim()).capabilities();
    setState(() => _serverStatus = caps == null
        ? '❌ Not reachable'
        : caps['bad_token'] == true
            ? '🔒 Reachable, but the app token is missing or wrong'
            : caps['llm'] == true
            ? '✅ Connected · Claude on (photo + smart typing)'
            : '✅ Connected · Claude off (offline matching, no photo recognition)');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: _name, decoration: const InputDecoration(labelText: 'Name (optional)')),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _p.goal,
          decoration: const InputDecoration(labelText: 'Goal'),
          items: [for (final g in goalOptions) DropdownMenuItem(value: g, child: Text(pretty(g)))],
          onChanged: (v) => setState(() => _p.goal = v!),
        ),
        Row(children: [
          Expanded(
              child: TextField(
                  controller: _kcal,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Daily energy target (kcal)'))),
          const SizedBox(width: 12),
          Expanded(
              child: TextField(
                  controller: _protein,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Daily protein (g)'))),
        ]),
        const SizedBox(height: 20),
        Text('Diet', style: theme.textTheme.titleSmall),
        Wrap(spacing: 6, children: [
          for (final d in dietOptions)
            ChoiceChip(label: Text(pretty(d)), selected: _p.diet == d, onSelected: (_) => setState(() => _p.diet = d)),
        ]),
        const SizedBox(height: 16),
        Text('Allergies (always excluded)', style: theme.textTheme.titleSmall),
        Wrap(spacing: 6, children: [
          for (final a in allergenOptions)
            FilterChip(
              label: Text(pretty(a)),
              selected: _p.allergies.contains(a),
              onSelected: (on) => setState(() => on ? _p.allergies.add(a) : _p.allergies.remove(a)),
            ),
        ]),
        const SizedBox(height: 16),
        Text('Prakriti (self-reported)', style: theme.textTheme.titleSmall),
        Text('Pick what you have been told or believe. The app does not assess Prakriti.',
            style: theme.textTheme.bodySmall),
        Wrap(spacing: 6, children: [
          for (final d in doshaOptions)
            FilterChip(
              label: Text(pretty(d)),
              selected: _p.prakriti.contains(d),
              onSelected: (on) => setState(() => on ? _p.prakriti.add(d) : _p.prakriti.remove(d)),
            ),
        ]),
        const SizedBox(height: 16),
        Text('Foods to avoid', style: theme.textTheme.titleSmall),
        Wrap(spacing: 6, children: [
          for (final id in _p.avoidFoods)
            InputChip(
                label: Text(widget.store.foods[id]?.name ?? id),
                onDeleted: () => setState(() => _p.avoidFoods.remove(id))),
          ActionChip(avatar: const Icon(Icons.add, size: 16), label: const Text('Add'), onPressed: _pickAvoid),
        ]),
        const Divider(height: 32),
        Text('Server', style: theme.textTheme.titleSmall),
        TextField(
          controller: _api,
          decoration: InputDecoration(
            labelText: 'Backend address',
            helperText: 'Vercel: https://<project>.vercel.app · PC via adb: http://127.0.0.1:8000',
            suffixIcon: TextButton(onPressed: _testServer, child: const Text('Test')),
          ),
        ),
        TextField(
          controller: _token,
          obscureText: !_showToken,
          decoration: InputDecoration(
            labelText: 'App token',
            helperText: 'Same value as AYURVEDAMITRA_APP_TOKEN on the server (leave empty for your PC)',
            suffixIcon: IconButton(
              icon: Icon(_showToken ? Icons.visibility_off : Icons.visibility),
              onPressed: () => setState(() => _showToken = !_showToken),
            ),
          ),
        ),
        if (_serverStatus != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_serverStatus!)),
        const SizedBox(height: 24),
        FilledButton(key: const Key('save_profile'), onPressed: _save, child: const Text('Save profile')),
      ]),
    );
  }

  Future<void> _pickAvoid() async {
    final id = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(title: const Text('Avoid which dish?'), children: [
        for (final f in widget.store.foodList.where((f) => !_p.avoidFoods.contains(f.id)))
          SimpleDialogOption(onPressed: () => Navigator.pop(ctx, f.id), child: Text(f.name)),
      ]),
    );
    if (id != null) setState(() => _p.avoidFoods.add(id));
  }
}
