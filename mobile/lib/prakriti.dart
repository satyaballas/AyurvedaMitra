/// Prakriti self-assessment: everyday questions about lifelong tendencies, each answer pointing to
/// Vata, Pitta or Kapha. Based on the classical description of prakriti features (Charaka Samhita,
/// Vimanasthana 8; Ashtanga Hridaya, Sharirasthana 3). It is an estimate for food suggestions, not a
/// diagnosis; a practitioner's assessment always takes priority. Draft, pending practitioner review.
library;

class PrakritiOption {
  const PrakritiOption(this.text, this.dosha);
  final String text;
  final String dosha; // vata | pitta | kapha
}

class PrakritiQuestion {
  const PrakritiQuestion(this.emoji, this.title, this.options);
  final String emoji, title;
  final List<PrakritiOption> options;
}

const prakritiIntro = 'Think about how you have been for most of your life, not just recently.';

const prakritiQuestions = [
  PrakritiQuestion('🧍', 'Your body build', [
    PrakritiOption('Thin and light. I find it hard to put on weight.', 'vata'),
    PrakritiOption('Medium build, fairly muscular.', 'pitta'),
    PrakritiOption('Broad and sturdy. I put on weight easily.', 'kapha'),
  ]),
  PrakritiQuestion('✋', 'Your skin', [
    PrakritiOption('Dry, rough or cool to touch.', 'vata'),
    PrakritiOption('Warm, a bit oily, gets red or rashes easily.', 'pitta'),
    PrakritiOption('Smooth, thick and soft.', 'kapha'),
  ]),
  PrakritiQuestion('💇', 'Your hair', [
    PrakritiOption('Dry, frizzy or thin.', 'vata'),
    PrakritiOption('Fine, greyed or thinned early.', 'pitta'),
    PrakritiOption('Thick, shiny and strong.', 'kapha'),
  ]),
  PrakritiQuestion('🍽️', 'Your hunger', [
    PrakritiOption('Comes and goes. Some days hungry, some days not.', 'vata'),
    PrakritiOption('Strong. I get cranky if a meal is late.', 'pitta'),
    PrakritiOption('Steady but mild. I can skip a meal easily.', 'kapha'),
  ]),
  PrakritiQuestion('🫄', 'After eating, your stomach usually', [
    PrakritiOption('Gets gassy or bloated; tends to constipation.', 'vata'),
    PrakritiOption('Digests fast; sometimes acidity or loose motions.', 'pitta'),
    PrakritiOption('Feels heavy and slow for a while.', 'kapha'),
  ]),
  PrakritiQuestion('😴', 'Your sleep', [
    PrakritiOption('Light. I wake up easily.', 'vata'),
    PrakritiOption('Fairly sound, not too long.', 'pitta'),
    PrakritiOption('Deep and long. Hard to wake up.', 'kapha'),
  ]),
  PrakritiQuestion('🌦️', 'Which weather bothers you most?', [
    PrakritiOption('Cold and windy weather.', 'vata'),
    PrakritiOption('Hot, sunny weather.', 'pitta'),
    PrakritiOption('Cold, damp, rainy weather.', 'kapha'),
  ]),
  PrakritiQuestion('💧', 'Sweat and body warmth', [
    PrakritiOption('I sweat little; hands and feet are often cold.', 'vata'),
    PrakritiOption('I sweat a lot and usually feel warm.', 'pitta'),
    PrakritiOption('Moderate sweat; I stay fairly even.', 'kapha'),
  ]),
  PrakritiQuestion('⚡', 'Your energy', [
    PrakritiOption('Comes in bursts; I tire quickly.', 'vata'),
    PrakritiOption('Focused and intense; I push hard.', 'pitta'),
    PrakritiOption('Slow to start, but I keep going for long.', 'kapha'),
  ]),
  PrakritiQuestion('🧠', 'Learning and memory', [
    PrakritiOption('I learn fast and forget fast.', 'vata'),
    PrakritiOption('I learn well and remember clearly.', 'pitta'),
    PrakritiOption('I learn slowly but never forget.', 'kapha'),
  ]),
  PrakritiQuestion('😟', 'When things go wrong, you tend to feel', [
    PrakritiOption('Worried or anxious.', 'vata'),
    PrakritiOption('Irritated or angry.', 'pitta'),
    PrakritiOption('Calm, maybe withdrawn or stubborn.', 'kapha'),
  ]),
  PrakritiQuestion('🗣️', 'How you talk', [
    PrakritiOption('Fast, and I talk a lot.', 'vata'),
    PrakritiOption('Clear, sharp and to the point.', 'pitta'),
    PrakritiOption('Slow, soft and calm.', 'kapha'),
  ]),
  PrakritiQuestion('🚶', 'How you walk', [
    PrakritiOption('Quick, light steps.', 'vata'),
    PrakritiOption('Purposeful, medium pace.', 'pitta'),
    PrakritiOption('Slow and steady.', 'kapha'),
  ]),
  PrakritiQuestion('🥤', 'Thirst', [
    PrakritiOption('It varies a lot.', 'vata'),
    PrakritiOption('I am often thirsty.', 'pitta'),
    PrakritiOption('I rarely feel thirsty.', 'kapha'),
  ]),
];

const doshaInfo = {
  'vata': ('Vata', '🌬️', 'Air and space: light, quick, creative. Usually helped by warm, moist, regular meals.'),
  'pitta': ('Pitta', '🔥', 'Fire and water: sharp, warm, driven. Usually helped by cooling, not-too-spicy food.'),
  'kapha': ('Kapha', '🌊', 'Earth and water: steady, strong, calm. Usually helped by light, warm, lightly spiced food.'),
};

/// Minimum answered questions before a result is shown.
const prakritiMinAnswers = 8;

/// Percentage of answers per dosha (sums to 100), or null if too few answers.
Map<String, int>? prakritiScores(Map<String, String> answers) {
  final counts = {'vata': 0, 'pitta': 0, 'kapha': 0};
  for (final d in answers.values) {
    if (counts.containsKey(d)) counts[d] = counts[d]! + 1;
  }
  final total = counts.values.fold(0, (a, b) => a + b);
  if (total < prakritiMinAnswers) return null;
  final pct = {for (final e in counts.entries) e.key: (e.value * 100 / total).round()};
  return pct;
}

/// Dominant doshas: the top one, plus the second if it is within 10 points (a dual type such as Vata-Pitta).
List<String> dominantDoshas(Map<String, int> scores) {
  final sorted = scores.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  return [
    sorted[0].key,
    if (sorted[1].value >= sorted[0].value - 10 && sorted[1].value >= 25) sorted[1].key,
  ];
}

String prakritiLabel(List<String> doshas) => doshas.map((d) => doshaInfo[d]!.$1).join('-');
