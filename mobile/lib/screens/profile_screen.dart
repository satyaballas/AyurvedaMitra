import 'package:flutter/material.dart';

import '../api.dart';
import '../auth_service.dart';
import '../config.dart';
import '../models.dart';
import '../prakriti.dart';
import '../store.dart';
import '../sync_service.dart';
import 'onboarding_screen.dart';

/// "Me": who you are, your body type, food habits and account. No server settings for normal use;
/// developers can tap the bottom line seven times to reach them.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.store, required this.sync, required this.onSaved, required this.onSignedOut});
  final Store store;
  final SyncService sync;
  final VoidCallback onSaved, onSignedOut;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  int _versionTaps = 0;
  bool _syncing = false;

  Profile get _p => widget.store.profile;

  Future<void> _edit({bool quizOnly = false}) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (ctx) => OnboardingScreen(store: widget.store, quizOnly: quizOnly, onDone: () => Navigator.of(ctx).pop()),
    ));
    if (mounted) setState(() {});
  }

  Future<void> _save(Profile p) async {
    await widget.store.saveProfile(p);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = _p;
    final scores = prakritiScores(p.prakritiAnswers);
    return ListView(padding: const EdgeInsets.all(16), children: [
      Row(children: [
        CircleAvatar(
          radius: 30,
          backgroundColor: theme.colorScheme.primaryContainer,
          child: Text(p.name.isEmpty ? '🙂' : p.name[0].toUpperCase(), style: const TextStyle(fontSize: 26)),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.name.isEmpty ? 'Hello!' : p.name, style: theme.textTheme.headlineSmall),
            Text(AuthService.email ?? 'Using without an account', style: theme.textTheme.bodyMedium),
          ]),
        ),
      ]),
      const SizedBox(height: 12),
      _card(
        title: 'Your body type (Prakriti)',
        action: TextButton(onPressed: () => _edit(quizOnly: true), child: const Text('Answer again')),
        child: scores == null
            ? const Text('Not worked out yet. Answer a few simple questions to get suggestions that suit your body.')
            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(prakritiLabel(dominantDoshas(scores)),
                    style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                for (final d in ['vata', 'pitta', 'kapha'])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      SizedBox(width: 96, child: Text('${doshaInfo[d]!.$2} ${doshaInfo[d]!.$1}')),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(value: scores[d]! / 100, minHeight: 10),
                        ),
                      ),
                      SizedBox(width: 44, child: Text('${scores[d]}%', textAlign: TextAlign.right)),
                    ]),
                  ),
                const SizedBox(height: 6),
                Text('Estimated from your answers; not a medical assessment.', style: theme.textTheme.bodySmall),
              ]),
      ),
      _card(
        title: 'About you',
        action: TextButton(onPressed: _edit, child: const Text('Change')),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (p.hasVitals) ...[
            _line('🎂', '${p.age} years'),
            _line('📏', '${p.heightCm!.round()} cm, ${p.weightKg!.round()} kg'),
            _line(switch (p.activity) { 'low' => '🪑', 'high' => '🏃', _ => '🚶' },
                switch (p.activity) { 'low' => 'Mostly sitting', 'high' => 'Very active', _ => 'Some activity' }),
          ] else
            const Text('Add your age, height and weight so we can work out your daily needs.'),
          const Divider(height: 20),
          Text('Daily guide', style: theme.textTheme.titleSmall),
          _line('🔥', 'About ${p.dailyKcal} calories'),
          _line('💪', 'About ${p.proteinG} g protein'),
        ]),
      ),
      _card(
        title: 'Food habits',
        action: TextButton(onPressed: _edit, child: const Text('Change')),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _line('🍽️', switch (p.diet) {
            'vegetarian' => 'Vegetarian',
            'eggetarian' => 'Vegetarian + egg',
            'vegan' => 'Vegan',
            'jain' => 'Jain',
            _ => 'I eat everything',
          }),
          _line('⚠️', p.allergies.isEmpty ? 'No allergies' : 'Allergic to ${p.allergies.map(pretty).join(', ')}'),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            const Text('Never suggest:'),
            for (final id in p.avoidFoods)
              InputChip(
                label: Text(widget.store.foods[id]?.name ?? id),
                onDeleted: () => _save(p..avoidFoods.remove(id)),
              ),
            ActionChip(avatar: const Icon(Icons.add, size: 16), label: const Text('Add'), onPressed: () => _pickAvoid(p)),
          ]),
        ]),
      ),
      _card(title: 'Account', child: _account()),
      const SizedBox(height: 8),
      GestureDetector(
        onTap: () {
          if (++_versionTaps >= 7) {
            _versionTaps = 0;
            _developerSettings();
          }
        },
        child: Center(
          child: Text('AyurvedaMitra · general wellness guidance, not medical advice',
              textAlign: TextAlign.center, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline)),
        ),
      ),
    ]);
  }

  Widget _account() {
    if (!AppConfig.hasSupabase) {
      return const Text('Your information is saved on this phone.');
    }
    if (!AuthService.signedIn) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('You are not signed in, so your history is only on this phone.'),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: () async {
            await widget.store.setSkippedSignIn(false);
            widget.onSignedOut();
          },
          child: const Text('Sign in to keep a safe copy'),
        ),
      ]);
    }
    final s = widget.sync;
    final status = _syncing
        ? 'Saving a copy online...'
        : s.lastError != null
            ? 'Could not reach the online copy. Your data is safe on this phone and will be copied later.'
            : s.lastSynced != null
                ? 'Your profile and history are safely copied online.'
                : 'Your profile and history are copied online when you are connected.';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Icon(s.lastError == null ? Icons.cloud_done_outlined : Icons.cloud_off_outlined),
        const SizedBox(width: 8),
        Expanded(child: Text(status)),
      ]),
      const SizedBox(height: 8),
      Row(children: [
        OutlinedButton.icon(
          onPressed: _syncing
              ? null
              : () async {
                  setState(() => _syncing = true);
                  await s.syncAll();
                  if (mounted) setState(() => _syncing = false);
                },
          icon: const Icon(Icons.sync),
          label: const Text('Copy now'),
        ),
        const Spacer(),
        TextButton(
          onPressed: () async {
            final ok = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Sign out?'),
                content: const Text('Your meals stay on this phone. Sign in again any time to see your online copy.'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                  FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sign out')),
                ],
              ),
            );
            if (ok == true) {
              await AuthService.signOut();
              widget.onSignedOut();
            }
          },
          child: const Text('Sign out'),
        ),
      ]),
    ]);
  }

  Widget _card({required String title, required Widget child, Widget? action}) => Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
              if (action != null) action,
            ]),
            const SizedBox(height: 6),
            child,
          ]),
        ),
      );

  Widget _line(String emoji, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Text(emoji, style: const TextStyle(fontSize: 18)),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 16))),
        ]),
      );

  Future<void> _pickAvoid(Profile p) async {
    final id = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(title: const Text('Never suggest which dish?'), children: [
        for (final f in widget.store.foodList.where((f) => !p.avoidFoods.contains(f.id)))
          SimpleDialogOption(onPressed: () => Navigator.pop(ctx, f.id), child: Text('${f.emoji}  ${f.name}')),
      ]),
    );
    if (id != null) await _save(p..avoidFoods.add(id));
  }

  Future<void> _developerSettings() async {
    final url = TextEditingController(text: widget.store.hasApiOverride ? widget.store.apiUrl : '');
    final token = TextEditingController(text: widget.store.apiToken);
    String? status;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Developer settings'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Built-in server: ${AppConfig.apiUrl}', style: const TextStyle(fontSize: 12)),
              TextField(controller: url, decoration: const InputDecoration(labelText: 'Server override (empty = built-in)')),
              TextField(controller: token, decoration: const InputDecoration(labelText: 'App token (optional)')),
              if (status != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(status!)),
            ]),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                setD(() => status = 'Checking...');
                final base = url.text.trim().isEmpty ? AppConfig.apiUrl : url.text.trim().replaceAll(RegExp(r'/+$'), '');
                final caps = await Api(base, token.text.trim(), AuthService.accessToken).capabilities();
                setD(() => status = caps == null
                    ? 'Not reachable'
                    : caps['bad_token'] == true
                        ? 'Reachable, but not allowed (sign in or token)'
                        : 'Connected · Claude ${caps['llm'] == true ? 'on' : 'off'}');
              },
              child: const Text('Test'),
            ),
            FilledButton(
              onPressed: () async {
                await widget.store.setApiUrl(url.text);
                await widget.store.setApiToken(token.text);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
