import 'package:flutter/material.dart';

import '../models.dart';
import '../prakriti.dart';
import '../store.dart';
import '../widgets/slide.dart';

/// First-run setup as slides: about you, body, food habits, Prakriti questions (one per slide), result.
/// Also used later to edit details (`quizOnly` jumps straight to the Prakriti questions).
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.store, required this.onDone, this.quizOnly = false});
  final Store store;
  final VoidCallback onDone;
  final bool quizOnly;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  late final Profile _p = widget.store.profile;
  late final _name = TextEditingController(text: _p.name);
  late final _age = TextEditingController(text: _p.age?.toString() ?? '');
  late final _height = TextEditingController(text: _p.heightCm?.round().toString() ?? '');
  late final _weight = TextEditingController(text: _p.weightKg?.round().toString() ?? '');
  late final PageController _pages = PageController(initialPage: widget.quizOnly ? _quizStart : 0);
  late int _page = widget.quizOnly ? _quizStart : 0;

  static const _quizStart = 3;
  int get _resultPage => _quizStart + prakritiQuestions.length;
  int get _total => _resultPage + 1;

  void _go(int page) {
    FocusScope.of(context).unfocus();
    setState(() => _page = page);
    _pages.animateToPage(page, duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
  }

  void _next() => _go(_page + 1);

  void _readVitals() {
    _p
      ..name = _name.text.trim()
      ..age = int.tryParse(_age.text.trim())
      ..heightCm = double.tryParse(_height.text.trim())
      ..weightKg = double.tryParse(_weight.text.trim());
  }

  bool get _vitalsOk {
    final a = int.tryParse(_age.text.trim()), h = double.tryParse(_height.text.trim()), w = double.tryParse(_weight.text.trim());
    return a != null && a >= 10 && a <= 110 && h != null && h >= 100 && h <= 230 && w != null && w >= 25 && w <= 250;
  }

  Future<void> _finish() async {
    _readVitals();
    final scores = prakritiScores(_p.prakritiAnswers);
    if (scores != null) _p.prakriti = dominantDoshas(scores);
    _p.computeTargets();
    _p.onboarded = true;
    await widget.store.saveProfile(_p);
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 16, 0),
            child: Row(children: [
              IconButton(
                onPressed: _page == 0 || (widget.quizOnly && _page == _quizStart) ? null : () => _go(_page - 1),
                icon: const Icon(Icons.arrow_back),
                tooltip: 'Back',
              ),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(value: (_page + 1) / _total, minHeight: 8),
                ),
              ),
            ]),
          ),
          Expanded(
            child: PageView(
              controller: _pages,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _aboutYou(),
                _body(),
                _food(),
                for (final (i, q) in prakritiQuestions.indexed) _question(i, q),
                _result(),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  Widget _aboutYou() => Slide(
        emoji: '🙏',
        title: 'A little about you',
        subtitle: 'This helps us suggest the right amount of food for you.',
        onNext: int.tryParse(_age.text.trim()) == null || _p.sex == null ? null : _next,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(controller: _name, style: const TextStyle(fontSize: 18),
              decoration: const InputDecoration(labelText: 'Your name (optional)', border: OutlineInputBorder())),
          const SizedBox(height: 16),
          TextField(
            controller: _age,
            keyboardType: TextInputType.number,
            style: const TextStyle(fontSize: 18),
            decoration: const InputDecoration(labelText: 'Age (years)', border: OutlineInputBorder()),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          for (final (s, e, l) in [('female', '👩', 'Woman'), ('male', '👨', 'Man'), ('other', '🧑', 'Prefer not to say')])
            ChoiceCard(label: l, emoji: e, selected: _p.sex == s, onTap: () => setState(() => _p.sex = s)),
        ]),
      );

  Widget _body() => Slide(
        emoji: '📏',
        title: 'Your height, weight and activity',
        subtitle: 'Used only to work out your daily food needs.',
        onNext: _vitalsOk ? () {
          _readVitals();
          _next();
        } : null,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: TextField(
                controller: _height,
                keyboardType: TextInputType.number,
                style: const TextStyle(fontSize: 18),
                decoration: const InputDecoration(labelText: 'Height (cm)', border: OutlineInputBorder()),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _weight,
                keyboardType: TextInputType.number,
                style: const TextStyle(fontSize: 18),
                decoration: const InputDecoration(labelText: 'Weight (kg)', border: OutlineInputBorder()),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ]),
          const SizedBox(height: 16),
          const Text('How active are you on most days?', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          for (final (a, e, l) in [
            ('low', '🪑', 'Mostly sitting (desk work, little walking)'),
            ('moderate', '🚶', 'Some activity (walking, housework, light exercise)'),
            ('high', '🏃', 'Very active (physical work or daily exercise)'),
          ])
            ChoiceCard(label: l, emoji: e, selected: _p.activity == a, onTap: () => setState(() => _p.activity = a)),
        ]),
      );

  Widget _food() => Slide(
        emoji: '🥗',
        title: 'Your food habits',
        subtitle: 'We will never suggest food you do not eat or are allergic to.',
        onNext: _next,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('I eat', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final (d, l) in [
              ('none', '🍗 Everything'),
              ('eggetarian', '🥚 Veg + egg'),
              ('vegetarian', '🥦 Vegetarian'),
              ('vegan', '🌱 Vegan'),
              ('jain', '🙏 Jain'),
            ])
              ChoiceChip(label: Text(l, style: const TextStyle(fontSize: 16)), selected: _p.diet == d,
                  onSelected: (_) => setState(() => _p.diet = d)),
          ]),
          const SizedBox(height: 16),
          const Text('I am allergic to', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final a in allergenOptions)
              FilterChip(
                label: Text(pretty(a), style: const TextStyle(fontSize: 15)),
                selected: _p.allergies.contains(a),
                onSelected: (on) => setState(() => on ? _p.allergies.add(a) : _p.allergies.remove(a)),
              ),
          ]),
          const SizedBox(height: 16),
          const Text('My goal', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final (g, l) in [
              ('general_wellness', '🌿 Feel well'),
              ('maintain', '⚖️ Keep my weight'),
              ('lose', '⬇️ Lose weight'),
              ('gain', '⬆️ Gain weight'),
            ])
              ChoiceChip(label: Text(l, style: const TextStyle(fontSize: 16)), selected: _p.goal == g,
                  onSelected: (_) => setState(() => _p.goal = g)),
          ]),
        ]),
      );

  Widget _question(int i, PrakritiQuestion q) {
    final key = '$i';
    return Slide(
      emoji: q.emoji,
      title: q.title,
      subtitle: i == 0
          ? 'Body type (Prakriti), question 1 of ${prakritiQuestions.length}.\n$prakritiIntro'
          : 'Question ${i + 1} of ${prakritiQuestions.length}',
      nextLabel: 'Next',
      onNext: _p.prakritiAnswers.containsKey(key) ? _next : null,
      secondary: TextButton(
        onPressed: () {
          setState(() => _p.prakritiAnswers.remove(key));
          _next();
        },
        child: const Text('Not sure, skip'),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final o in q.options)
          ChoiceCard(
            label: o.text,
            selected: _p.prakritiAnswers[key] == o.dosha,
            onTap: () {
              setState(() => _p.prakritiAnswers[key] = o.dosha);
              Future.delayed(const Duration(milliseconds: 250), () {
                if (mounted && _page == _quizStart + i) _next();
              });
            },
          ),
      ]),
    );
  }

  Widget _result() {
    final scores = prakritiScores(_p.prakritiAnswers);
    _readVitals();
    final preview = Profile.fromJson(_p.toJson())..computeTargets();
    final theme = Theme.of(context);
    return Slide(
      emoji: '🌿',
      title: scores == null ? 'Almost done' : 'Your body type: ${prakritiLabel(dominantDoshas(scores))}',
      subtitle: scores == null
          ? 'You answered fewer than $prakritiMinAnswers body-type questions, so we will not guess your Prakriti. '
              'You can take the questions again any time from "Me".'
          : 'Based on your answers. This is a friendly estimate to guide food suggestions, not a medical assessment. '
              'If an Ayurvedic doctor has told you your Prakriti, trust that instead.',
      nextLabel: "Let's start",
      onNext: _finish,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (scores != null)
          for (final d in ['vata', 'pitta', 'kapha']) ...[
            Row(children: [
              Text('${doshaInfo[d]!.$2} ${doshaInfo[d]!.$1}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
              const Spacer(),
              Text('${scores[d]}%', style: const TextStyle(fontSize: 18)),
            ]),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(value: scores[d]! / 100, minHeight: 12),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 12),
              child: Text(doshaInfo[d]!.$3, style: theme.textTheme.bodyMedium),
            ),
          ],
        if (preview.hasVitals)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Your daily food guide', style: theme.textTheme.titleMedium),
                const SizedBox(height: 6),
                Text('🔥 About ${preview.dailyKcal} calories a day', style: const TextStyle(fontSize: 17)),
                Text('💪 About ${preview.proteinG} g of protein a day', style: const TextStyle(fontSize: 17)),
                const SizedBox(height: 6),
                Text('Worked out from your age, height, weight and activity. You can change it later in "Me".',
                    style: theme.textTheme.bodySmall),
              ]),
            ),
          ),
      ]),
    );
  }
}
