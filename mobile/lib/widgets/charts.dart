import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../models.dart';

const proteinColor = Color(0xFF7E57C2);
const carbsColor = Color(0xFFFFB300);
const fatColor = Color(0xFFEF6C00);
const fiberColor = Color(0xFF43A047);

/// Calorie ring: eaten vs remaining, with the number in the middle.
class CalorieRing extends StatelessWidget {
  const CalorieRing({super.key, required this.eaten, required this.target, this.size = 150});
  final double eaten, target, size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final over = eaten > target;
    final remaining = math.max(target - eaten, 0.0);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(alignment: Alignment.center, children: [
        PieChart(PieChartData(
          startDegreeOffset: -90,
          sectionsSpace: 0,
          centerSpaceRadius: size * 0.36,
          sections: [
            PieChartSectionData(
                value: math.max(eaten, 0.001), color: over ? Colors.deepOrange : scheme.primary,
                radius: size * 0.12, showTitle: false),
            PieChartSectionData(
                value: math.max(remaining, 0.001), color: scheme.primary.withValues(alpha: 0.12),
                radius: size * 0.12, showTitle: false),
          ],
        )),
        Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${eaten.round()}', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
          Text('of ${target.round()} calories', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 2),
          Text(over ? '${(eaten - target).round()} over' : '${remaining.round()} left',
              style: TextStyle(fontSize: 12, color: over ? Colors.deepOrange : scheme.primary, fontWeight: FontWeight.w600)),
        ]),
      ]),
    );
  }
}

/// Tappable donut of where today's energy came from (protein / carbs / fat).
class MacroDonut extends StatefulWidget {
  const MacroDonut({super.key, required this.totals, required this.profile});
  final Nutrients totals;
  final Profile profile;

  @override
  State<MacroDonut> createState() => _MacroDonutState();
}

class _MacroDonutState extends State<MacroDonut> {
  int _touched = -1;

  @override
  Widget build(BuildContext context) {
    final t = widget.totals, p = widget.profile;
    final macros = [
      ('Protein', t.protein, p.proteinG.toDouble(), 4.0, proteinColor),
      ('Carbs', t.carbs, p.carbsTarget, 4.0, carbsColor),
      ('Fat', t.fat, p.fatTarget, 9.0, fatColor),
    ];
    final energy = macros.fold<double>(0, (s, m) => s + m.$2 * m.$4);
    final sel = _touched >= 0 ? macros[_touched] : null;
    return Row(children: [
      SizedBox(
        width: 120,
        height: 120,
        child: Stack(alignment: Alignment.center, children: [
          PieChart(PieChartData(
            sectionsSpace: 2,
            centerSpaceRadius: 32,
            pieTouchData: PieTouchData(touchCallback: (event, resp) {
              if (event is FlTapUpEvent) {
                setState(() => _touched = resp?.touchedSection?.touchedSectionIndex ?? -1);
              }
            }),
            sections: energy == 0
                ? [PieChartSectionData(value: 1, color: Colors.grey.shade300, radius: 20, showTitle: false)]
                : [
                    for (final (i, m) in macros.indexed)
                      PieChartSectionData(
                        value: math.max(m.$2 * m.$4, 0.001),
                        color: m.$5,
                        radius: i == _touched ? 28 : 20,
                        title: '${(m.$2 * m.$4 / energy * 100).round()}%',
                        titleStyle: const TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.bold),
                        showTitle: i == _touched,
                      ),
                  ],
          )),
          Text(sel == null ? 'tap' : sel.$1, style: const TextStyle(fontSize: 11)),
        ]),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(children: [
          for (final (i, m) in macros.indexed)
            InkWell(
              onTap: () => setState(() => _touched = _touched == i ? -1 : i),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: _MacroBar(label: m.$1, value: m.$2, target: m.$3, color: m.$5, highlighted: i == _touched),
              ),
            ),
          _MacroBar(label: 'Fibre', value: t.fiber, target: 30, color: fiberColor, highlighted: false),
        ]),
      ),
    ]);
  }
}

class _MacroBar extends StatelessWidget {
  const _MacroBar({required this.label, required this.value, required this.target, required this.color, required this.highlighted});
  final String label;
  final double value, target;
  final Color color;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Expanded(child: Text(label, style: TextStyle(fontWeight: highlighted ? FontWeight.bold : FontWeight.normal))),
        Text('${value.round()} / ${target.round()} g', style: const TextStyle(fontSize: 12)),
      ]),
      const SizedBox(height: 3),
      LinearProgressIndicator(
        value: target <= 0 ? 0 : (value / target).clamp(0.0, 1.0),
        minHeight: highlighted ? 9 : 6,
        color: color,
        backgroundColor: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
      ),
    ]);
  }
}

/// Six tastes (shad rasa) in today's meals, weighted by energy, as a radar chart.
class TasteRadar extends StatelessWidget {
  const TasteRadar({super.key, required this.shares});
  final Map<String, double> shares; // rasa -> share of energy 0..1

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final values = [for (final r in rasas) shares[r] ?? 0];
    if (values.every((v) => v == 0)) {
      return const SizedBox(height: 160, child: Center(child: Text('Log a catalogue dish to see your six tastes.')));
    }
    return SizedBox(
      height: 200,
      child: RadarChart(RadarChartData(
        radarShape: RadarShape.polygon,
        tickCount: 2,
        ticksTextStyle: const TextStyle(color: Colors.transparent, fontSize: 1),
        tickBorderData: BorderSide(color: scheme.outlineVariant),
        gridBorderData: BorderSide(color: scheme.outlineVariant),
        radarBorderData: BorderSide(color: scheme.outlineVariant),
        titlePositionPercentageOffset: 0.15,
        titleTextStyle: const TextStyle(fontSize: 12),
        getTitle: (i, _) => RadarChartTitle(text: '${pretty(rasas[i])} ${(values[i] * 100).round()}%'),
        dataSets: [
          RadarDataSet(
            dataEntries: [for (final v in values) RadarEntry(value: v)],
            fillColor: scheme.primary.withValues(alpha: 0.25),
            borderColor: scheme.primary,
            borderWidth: 2,
            entryRadius: 3,
          ),
          // invisible max ring so the scale stays 0..1
          RadarDataSet(
            dataEntries: [for (final _ in values) const RadarEntry(value: 1)],
            fillColor: Colors.transparent,
            borderColor: Colors.transparent,
            entryRadius: 0,
          ),
        ],
      )),
    );
  }
}

/// Seven-day energy bars with a dashed target line. Tap a bar to select the day.
class WeeklyBars extends StatelessWidget {
  const WeeklyBars({super.key, required this.days, required this.kcal, required this.target, required this.selected, required this.onSelect});
  final List<DateTime> days;
  final List<double> kcal;
  final double target;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final maxY = math.max(target * 1.3, kcal.fold<double>(0, math.max) * 1.15);
    const dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return SizedBox(
      height: 220,
      child: BarChart(BarChartData(
        maxY: maxY,
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        extraLinesData: ExtraLinesData(horizontalLines: [
          HorizontalLine(
            y: target,
            color: scheme.tertiary,
            strokeWidth: 1.5,
            dashArray: [6, 4],
            label: HorizontalLineLabel(
                show: true, alignment: Alignment.topRight, style: TextStyle(fontSize: 10, color: scheme.tertiary),
                labelResolver: (_) => 'target'),
          ),
        ]),
        titlesData: FlTitlesData(
          leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 18,
              getTitlesWidget: (v, _) => Text(kcal[v.toInt()] > 0 ? '${kcal[v.toInt()].round()}' : '',
                  style: const TextStyle(fontSize: 9)),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (v, _) => Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(dayNames[days[v.toInt()].weekday - 1],
                    style: TextStyle(fontSize: 11, fontWeight: v.toInt() == selected ? FontWeight.bold : FontWeight.normal)),
              ),
            ),
          ),
        ),
        barTouchData: BarTouchData(
          enabled: true,
          handleBuiltInTouches: false,
          touchCallback: (event, resp) {
            if (event is FlTapUpEvent && resp?.spot != null) onSelect(resp!.spot!.touchedBarGroupIndex);
          },
        ),
        barGroups: [
          for (var i = 0; i < kcal.length; i++)
            BarChartGroupData(x: i, barRods: [
              BarChartRodData(
                toY: kcal[i],
                width: 22,
                borderRadius: BorderRadius.circular(6),
                color: i == selected
                    ? (kcal[i] > target * 1.1 ? Colors.deepOrange : scheme.primary)
                    : (kcal[i] > target * 1.1 ? Colors.deepOrange.shade200 : scheme.primary.withValues(alpha: 0.45)),
                backDrawRodData: BackgroundBarChartRodData(show: true, toY: maxY, color: scheme.surfaceContainerHighest),
              ),
            ]),
        ],
      )),
    );
  }
}

/// Protein per day as a line, with the target dashed.
class ProteinLine extends StatelessWidget {
  const ProteinLine({super.key, required this.protein, required this.target});
  final List<double> protein;
  final double target;

  @override
  Widget build(BuildContext context) {
    final maxY = math.max(target * 1.4, protein.fold<double>(0, math.max) * 1.2);
    return SizedBox(
      height: 150,
      child: LineChart(LineChartData(
        minY: 0,
        maxY: maxY,
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        titlesData: const FlTitlesData(show: false),
        extraLinesData: ExtraLinesData(horizontalLines: [
          HorizontalLine(y: target, color: proteinColor.withValues(alpha: 0.6), dashArray: [6, 4], strokeWidth: 1.5),
        ]),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipItems: (spots) => [
              for (final s in spots)
                LineTooltipItem('${s.y.round()} g', const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ],
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: [for (var i = 0; i < protein.length; i++) FlSpot(i.toDouble(), protein[i])],
            isCurved: true,
            preventCurveOverShooting: true,
            color: proteinColor,
            barWidth: 3,
            dotData: const FlDotData(show: true),
            belowBarData: BarAreaData(show: true, color: proteinColor.withValues(alpha: 0.12)),
          ),
        ],
      )),
    );
  }
}

/// Horizontal bars for each part of a suggestion's score, positive to the right, negative to the left.
class ScoreBreakdown extends StatelessWidget {
  const ScoreBreakdown({super.key, required this.parts});
  final Map<String, dynamic> parts;

  static const _labels = {
    'nutrition_fit': 'Fits your remaining energy',
    'protein': 'Protein',
    'ayurveda': 'Ayurvedic rules',
    'already_eaten_today': 'Already eaten today',
  };

  @override
  Widget build(BuildContext context) {
    final entries = parts.entries.where((e) => (e.value as num) != 0).toList();
    const scale = 2.5; // largest expected part
    return Column(children: [
      for (final e in entries)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            SizedBox(width: 150, child: Text(_labels[e.key] ?? e.key, style: const TextStyle(fontSize: 12))),
            Expanded(
              child: LayoutBuilder(builder: (context, c) {
                final v = (e.value as num).toDouble();
                final half = c.maxWidth / 2;
                final w = (v.abs() / scale).clamp(0.0, 1.0) * half;
                return SizedBox(
                  height: 14,
                  child: Stack(children: [
                    Positioned(left: half - 0.5, top: 0, bottom: 0, child: Container(width: 1, color: Colors.grey)),
                    Positioned(
                      left: v >= 0 ? half : half - w,
                      top: 2,
                      bottom: 2,
                      child: Container(
                        width: w,
                        decoration: BoxDecoration(
                          color: v >= 0 ? Colors.green.shade400 : Colors.red.shade300,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ]),
                );
              }),
            ),
            SizedBox(
                width: 36,
                child: Text((e.value as num) > 0 ? '+${e.value}' : '${e.value}',
                    textAlign: TextAlign.right, style: const TextStyle(fontSize: 11))),
          ]),
        ),
    ]);
  }
}

/// One-line stacked bar of a dish's energy split.
class MacroStrip extends StatelessWidget {
  const MacroStrip({super.key, required this.protein, required this.carbs, required this.fat});
  final double protein, carbs, fat;

  @override
  Widget build(BuildContext context) {
    final parts = [(protein * 4, proteinColor, 'P'), (carbs * 4, carbsColor, 'C'), (fat * 9, fatColor, 'F')];
    final total = parts.fold<double>(0, (s, p) => s + p.$1);
    if (total == 0) return const SizedBox();
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Row(children: [
        for (final p in parts)
          if (p.$1 > 0)
            Expanded(
              flex: math.max(1, (p.$1 / total * 100).round()),
              child: Container(
                height: 16,
                color: p.$2,
                alignment: Alignment.center,
                child: Text('${p.$3} ${(p.$1 / total * 100).round()}%',
                    overflow: TextOverflow.clip, maxLines: 1,
                    style: const TextStyle(fontSize: 9, color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ),
      ]),
    );
  }
}
