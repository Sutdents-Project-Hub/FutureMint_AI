import 'dart:math';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../../design/tokens.dart';

class InvestmentScenarioChart extends StatelessWidget {
  const InvestmentScenarioChart({
    super.key,
    required this.scenarios,
    required this.selectedId,
    required this.onSelected,
    this.inspectedYear,
    this.onYearInspected,
  });

  final List<InvestmentScenario> scenarios;
  final InvestmentScenarioId selectedId;
  final ValueChanged<InvestmentScenarioId> onSelected;
  final int? inspectedYear;
  final ValueChanged<int>? onYearInspected;

  /// Readable series colours on both light and dark surfaces.
  static List<Color> colorsFor(BuildContext context) {
    final dark = FutureMintTokens.isDark(context);
    return [
      dark ? FutureMintTokens.sky : FutureMintTokens.skyInk,
      FutureMintTokens.brandInk(context),
      dark ? FutureMintTokens.coral : FutureMintTokens.coralInk,
    ];
  }

  static List<int>? _dashFor(int index, {required bool selected}) {
    if (selected) return null;
    return switch (index % 3) {
      0 => const [6, 4],
      1 => null,
      _ => const [3, 3],
    };
  }

  static String _formatAxisAmount(double value) {
    final rounded = value.round();
    if (rounded <= 0) return '0';
    if (rounded >= 10000) {
      final wan = rounded / 10000;
      return wan == wan.roundToDouble()
          ? '${wan.round()}萬'
          : '${wan.toStringAsFixed(1)}萬';
    }
    return '$rounded';
  }

  static double _niceMaxY(int maxBalance) {
    final raw = max(1000, (maxBalance * 1.12).ceil());
    final magnitude = pow(10, max(2, (log(raw) / ln10).floor())).toInt();
    final step = magnitude ~/ 2;
    return (((raw + step - 1) ~/ step) * step).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = colorsFor(context);
    final maxBalance = scenarios
        .expand((scenario) => scenario.yearlyPoints)
        .fold<int>(0, (value, point) => max(value, point.balanceMinor));
    final maxYears = scenarios.fold<int>(
      1,
      (value, scenario) => max(value, scenario.yearlyPoints.last.year),
    );
    final maxY = _niceMaxY(maxBalance);
    final yInterval = maxY / 4;
    final xInterval = max(1, (maxYears / 4).ceil()).toDouble();
    final selectedScenario = scenarios.firstWhere(
      (scenario) => scenario.id == selectedId,
      orElse: () => scenarios.first,
    );
    final activeYear = (inspectedYear ?? maxYears).clamp(0, maxYears);
    final largeText = FutureMintTokens.largeText(context);
    final bottomReserved = largeText ? 36.0 : 26.0;

    final chart = LineChart(
      LineChartData(
        minX: 0,
        maxX: maxYears.toDouble(),
        minY: 0,
        maxY: maxY,
        extraLinesData: ExtraLinesData(
          verticalLines: [
            VerticalLine(
              x: activeYear.toDouble(),
              color: scheme.primary.withValues(alpha: .45),
              strokeWidth: 1.5,
              dashArray: const [4, 3],
            ),
          ],
        ),
        lineTouchData: LineTouchData(
          enabled: true,
          handleBuiltInTouches: false,
          touchSpotThreshold: 36,
          touchCallback: (event, response) {
            // The principal baseline is drawn last and cannot be selected.
            final spots = [
              for (final spot in response?.lineBarSpots ?? const [])
                if (spot.barIndex < scenarios.length) spot,
            ];
            if (spots.isEmpty) return;
            if (event is FlTapUpEvent) {
              final touchedY = response!.touchChartCoordinate.dy;
              final nearest = spots.reduce(
                (a, b) =>
                    (a.y - touchedY).abs() <= (b.y - touchedY).abs() ? a : b,
              );
              onSelected(scenarios[nearest.barIndex].id);
              return;
            }
            if (!event.isInterestedForInteractions) return;
            onYearInspected?.call(spots.first.x.round().clamp(0, maxYears));
          },
        ),
        borderData: FlBorderData(
          show: true,
          border: Border(
            bottom: BorderSide(color: scheme.outlineVariant),
            left: BorderSide(
              color: scheme.outlineVariant.withValues(alpha: .5),
            ),
          ),
        ),
        gridData: FlGridData(
          drawHorizontalLine: true,
          horizontalInterval: yInterval,
          getDrawingHorizontalLine: (_) => FlLine(
            color: scheme.outlineVariant.withValues(alpha: .75),
            strokeWidth: 1,
          ),
          drawVerticalLine: true,
          verticalInterval: xInterval,
          getDrawingVerticalLine: (_) => FlLine(
            color: scheme.outlineVariant.withValues(alpha: .35),
            strokeWidth: 1,
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: yInterval,
              reservedSize: largeText ? 68 : 44,
              getTitlesWidget: (value, meta) {
                if (value > maxY) return const SizedBox.shrink();
                return SideTitleWidget(
                  meta: meta,
                  child: Text(
                    _formatAxisAmount(value),
                    maxLines: 1,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 1,
              reservedSize: bottomReserved,
              getTitlesWidget: (value, meta) {
                final year = value.round();
                final step = xInterval.round();
                final isTick =
                    year == 0 || year == maxYears || year % step == 0;
                // Avoid crowding the final year label right next to a tick.
                if (!isTick ||
                    (year != maxYears &&
                        step > 1 &&
                        (maxYears - year).abs() < (step / 2))) {
                  return const SizedBox.shrink();
                }
                return SideTitleWidget(
                  meta: meta,
                  child: Text(
                    '$year年',
                    maxLines: 1,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        lineBarsData: [
          for (var index = 0; index < scenarios.length; index++)
            LineChartBarData(
              spots: [
                for (final point in scenarios[index].yearlyPoints)
                  FlSpot(point.year.toDouble(), point.balanceMinor.toDouble()),
              ],
              color: colors[index % colors.length],
              barWidth: scenarios[index].id == selectedId ? 4 : 2.5,
              dashArray: _dashFor(
                index,
                selected: scenarios[index].id == selectedId,
              ),
              isCurved: true,
              preventCurveOverShooting: true,
              dotData: FlDotData(
                show: true,
                checkToShowDot: (spot, _) =>
                    scenarios[index].id == selectedId &&
                    spot.x.round() == activeYear,
              ),
              belowBarData: BarAreaData(
                show: scenarios[index].id == selectedId,
                color: colors[index % colors.length].withValues(alpha: .08),
              ),
            ),
          // Principal baseline for the selected scenario so principal and
          // assumed growth stay visually separated on the chart itself.
          LineChartBarData(
            spots: [
              for (final point in selectedScenario.yearlyPoints)
                FlSpot(point.year.toDouble(), point.principalMinor.toDouble()),
            ],
            color: scheme.outline,
            barWidth: 1.5,
            dashArray: const [4, 4],
            isCurved: false,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(show: false),
          ),
        ],
      ),
      duration: Duration.zero,
    );

    return Semantics(
      container: true,
      label:
          '三種教育情境資產變化圖，目前選取${selectedScenario.title}，檢視第 $activeYear 年，可觸控查看各年數值',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final showRightLabels = !largeText && constraints.maxWidth >= 310;
          if (!showRightLabels) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: FutureMintTokens.space3,
                  runSpacing: FutureMintTokens.space1,
                  children: [
                    for (final (index, scenario) in scenarios.indexed)
                      _InlineSeriesTag(
                        label: scenario.title,
                        color: colors[index % colors.length],
                        selected: scenario.id == selectedId,
                      ),
                    _InlineSeriesTag(
                      label: '本金虛線',
                      color: scheme.outline,
                      selected: false,
                    ),
                  ],
                ),
                const SizedBox(height: FutureMintTokens.space2),
                Expanded(child: chart),
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: chart),
              const SizedBox(width: FutureMintTokens.space1),
              SizedBox(
                width: 82,
                child: _DirectEndLabels(
                  scenarios: scenarios,
                  selectedId: selectedId,
                  colors: colors,
                  maxY: maxY,
                  bottomReserved: bottomReserved,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Series names beside the line ends. They only label the chart: switching is
/// done with the full-size scenario control below it.
class _DirectEndLabels extends StatelessWidget {
  const _DirectEndLabels({
    required this.scenarios,
    required this.selectedId,
    required this.colors,
    required this.maxY,
    required this.bottomReserved,
  });

  final List<InvestmentScenario> scenarios;
  final InvestmentScenarioId selectedId;
  final List<Color> colors;
  final double maxY;
  final double bottomReserved;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final theme = Theme.of(context);
      final plotHeight = max(40.0, constraints.maxHeight - bottomReserved);
      const minGap = 24.0;
      const itemHeight = 22.0;

      final entries = [
        for (final (index, scenario) in scenarios.indexed)
          (
            index: index,
            scenario: scenario,
            rawY:
                (1 - (scenario.endingBalanceMinor / maxY).clamp(0.0, 1.0)) *
                (plotHeight - itemHeight),
          ),
      ]..sort((a, b) => a.rawY.compareTo(b.rawY));

      final placed = <double>[];
      for (final entry in entries) {
        var y = entry.rawY;
        if (placed.isNotEmpty && y < placed.last + minGap) {
          y = placed.last + minGap;
        }
        placed.add(y);
      }
      if (placed.isNotEmpty && placed.last > plotHeight - itemHeight) {
        var overflow = placed.last - (plotHeight - itemHeight);
        for (var i = placed.length - 1; i >= 0; i--) {
          placed[i] = max(0, placed[i] - overflow);
          if (i > 0 && placed[i - 1] > placed[i] - minGap) {
            overflow = (placed[i - 1] - (placed[i] - minGap));
          } else {
            break;
          }
        }
      }

      return Stack(
        clipBehavior: Clip.none,
        children: [
          for (var i = 0; i < entries.length; i++)
            Positioned(
              top: placed[i],
              left: 0,
              right: 0,
              child: ExcludeSemantics(
                child: Row(
                  children: [
                    Container(
                      width: entries[i].scenario.id == selectedId ? 8 : 6,
                      height: entries[i].scenario.id == selectedId ? 8 : 6,
                      decoration: BoxDecoration(
                        color: colors[entries[i].index % colors.length],
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: FutureMintTokens.space1),
                    Expanded(
                      child: Text(
                        entries[i].scenario.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12,
                          color: entries[i].scenario.id == selectedId
                              ? colors[entries[i].index % colors.length]
                              : theme.colorScheme.onSurfaceVariant,
                          fontWeight: entries[i].scenario.id == selectedId
                              ? FontWeight.w800
                              : FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _InlineSeriesTag extends StatelessWidget {
  const _InlineSeriesTag({
    required this.label,
    required this.color,
    required this.selected,
  });

  final String label;
  final Color color;
  final bool selected;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: FutureMintTokens.space1),
      Text(
        label,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
        ),
      ),
    ],
  );
}
