import 'dart:math';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../../design/soft_components.dart';
import '../../design/tokens.dart';
import '../../shared/money_text.dart';

/// The "分析" tab: six months of cashflow and the need/want split.
class CashflowAnalysis extends StatelessWidget {
  const CashflowAnalysis({super.key, required this.insights});

  final FinancialInsights insights;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _CashflowCard(insights: insights),
      const SizedBox(height: FutureMintTokens.cardGap),
      IntentCard(insights: insights),
    ],
  );
}

/// Label such as "12月" for a `YYYY-MM` month key.
String monthLabel(String month) {
  final parts = month.split('-');
  final value = parts.length == 2 ? int.tryParse(parts[1]) : null;
  return value == null ? month : '$value月';
}

class _CashflowCard extends StatefulWidget {
  const _CashflowCard({required this.insights});
  final FinancialInsights insights;

  @override
  State<_CashflowCard> createState() => _CashflowCardState();
}

class _CashflowCardState extends State<_CashflowCard> {
  int? _selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final points = widget.insights.monthlyCashflow;
    final selected = points.isEmpty
        ? null
        : (_selected ?? points.length - 1).clamp(0, points.length - 1);
    final point = selected == null ? null : points[selected];
    final income = FutureMintTokens.brandInk(context);
    const spend = FutureMintTokens.coral;
    return SectionCard(
      key: const Key('cashflow-analysis-chart'),
      title: '近六個月收支',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: FutureMintTokens.space4,
            runSpacing: FutureMintTokens.space1,
            children: [
              _Legend(color: income, label: '收入'),
              const _Legend(color: spend, label: '支出＋訂閱'),
            ],
          ),
          const SizedBox(height: FutureMintTokens.space4),
          SizedBox(
            height: 200,
            child: _CashflowChart(
              points: points,
              selected: selected,
              onSelect: (index) => setState(() => _selected = index),
            ),
          ),
          if (point != null) ...[
            const SizedBox(height: FutureMintTokens.space3),
            Semantics(
              container: true,
              liveRegion: true,
              child: _SelectedMonth(point: point, income: income),
            ),
          ],
          const SizedBox(height: FutureMintTokens.space3),
          Text(
            widget.insights.summary,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _SelectedMonth extends StatelessWidget {
  const _SelectedMonth({required this.point, required this.income});
  final MonthlyCashflowPoint point;
  final Color income;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spent = point.expenseMinor + point.subscriptionMinor;
    Widget cell(String label, int amount, Color color) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(3),
              ),
              child: const SizedBox.square(dimension: 8),
            ),
            const SizedBox(width: FutureMintTokens.space1 + 2),
            Text(label, style: theme.textTheme.bodySmall),
          ],
        ),
        MoneyText(amount, style: theme.textTheme.titleMedium),
      ],
    );
    final stacked = FutureMintTokens.largeText(context);
    final cells = [
      cell('收入', point.incomeMinor, income),
      cell('支出＋訂閱', spent, FutureMintTokens.coral),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          monthLabel(point.month),
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: FutureMintTokens.space1),
        if (stacked)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              cells[0],
              const SizedBox(height: FutureMintTokens.space2),
              cells[1],
            ],
          )
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: cells[0]),
              Expanded(child: cells[1]),
            ],
          ),
      ],
    );
  }
}

class _CashflowChart extends StatelessWidget {
  const _CashflowChart({
    required this.points,
    required this.selected,
    required this.onSelect,
  });

  final List<MonthlyCashflowPoint> points;
  final int? selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final largest = points.fold<int>(
      0,
      (value, point) => max(
        value,
        max(point.incomeMinor, point.expenseMinor + point.subscriptionMinor),
      ),
    );
    final maxY = max(100, largest * 1.2).toDouble();
    final income = FutureMintTokens.brandInk(context);
    final track = theme.colorScheme.outlineVariant.withValues(alpha: .35);
    final highlight = theme.colorScheme.primary.withValues(alpha: .1);
    BarChartRodData rod(double value, Color color, bool isSelected) =>
        BarChartRodData(
          toY: value,
          color: color,
          width: 12,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
          backDrawRodData: BackgroundBarChartRodData(
            show: true,
            toY: maxY,
            color: isSelected ? highlight : track,
          ),
        );
    final summary = [
      for (final point in points)
        '${monthLabel(point.month)}收入 ${point.incomeMinor} 元，'
            '支出加訂閱 ${point.expenseMinor + point.subscriptionMinor} 元',
    ].join('；');
    return Semantics(
      label: '近六個月收入與支出長條圖。$summary',
      child: ExcludeSemantics(
        child: BarChart(
          BarChartData(
            maxY: maxY,
            alignment: BarChartAlignment.spaceAround,
            barTouchData: BarTouchData(
              handleBuiltInTouches: false,
              allowTouchBarBackDraw: true,
              touchCallback: (event, response) {
                final spot = response?.spot;
                if (event is FlTapUpEvent && spot != null) {
                  onSelect(spot.touchedBarGroupIndex);
                }
              },
            ),
            gridData: FlGridData(
              drawVerticalLine: false,
              horizontalInterval: maxY / 4,
              getDrawingHorizontalLine: (_) => FlLine(
                color: theme.colorScheme.outlineVariant.withValues(alpha: .4),
                strokeWidth: 1,
              ),
            ),
            borderData: FlBorderData(show: false),
            titlesData: FlTitlesData(
              leftTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
              topTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
              rightTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 32,
                  getTitlesWidget: (value, meta) {
                    final index = value.toInt();
                    if (index < 0 || index >= points.length) {
                      return const SizedBox.shrink();
                    }
                    final isSelected = index == selected;
                    return SideTitleWidget(
                      meta: meta,
                      space: 8,
                      child: Text(
                        monthLabel(points[index].month),
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: isSelected
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: isSelected
                              ? theme.colorScheme.onSurface
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            barGroups: [
              for (var index = 0; index < points.length; index++)
                BarChartGroupData(
                  x: index,
                  barsSpace: 4,
                  barRods: [
                    rod(
                      points[index].incomeMinor.toDouble(),
                      income,
                      index == selected,
                    ),
                    rod(
                      (points[index].expenseMinor +
                              points[index].subscriptionMinor)
                          .toDouble(),
                      FutureMintTokens.coral,
                      index == selected,
                    ),
                  ],
                ),
            ],
          ),
          duration: Duration.zero,
        ),
      ),
    );
  }
}

/// Need / want / not sure split of this month's spending.
class IntentCard extends StatelessWidget {
  const IntentCard({super.key, required this.insights});
  final FinancialInsights insights;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total =
        insights.needMinor + insights.wantMinor + insights.uncertainMinor;
    final entries = [
      ('需要', insights.needMinor, FutureMintTokens.brandInk(context)),
      ('想要', insights.wantMinor, FutureMintTokens.coral),
      ('不確定', insights.uncertainMinor, FutureMintTokens.sun),
    ];
    return SectionCard(
      key: const Key('intent-analysis-card'),
      title: '本月需要與想要',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (total == 0)
            Text(
              '這個月還沒有可以分析的支出。',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                height: 12,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final entry in entries)
                      if (entry.$2 > 0)
                        Expanded(
                          flex: entry.$2,
                          child: ColoredBox(color: entry.$3),
                        ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: FutureMintTokens.space3),
            for (final entry in entries)
              _IntentRow(
                label: entry.$1,
                amount: entry.$2,
                percent: (entry.$2 * 100 / total).round(),
                color: entry.$3,
              ),
          ],
          const SizedBox(height: FutureMintTokens.space2),
          Text('這只是幫你回想當時的情境，不是評分。', style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _IntentRow extends StatelessWidget {
  const _IntentRow({
    required this.label,
    required this.amount,
    required this.percent,
    required this.color,
  });

  final String label;
  final int amount;
  final int percent;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stacked = FutureMintTokens.largeText(context);
    final dot = DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(3),
      ),
      child: const SizedBox.square(dimension: 10),
    );
    final percentText = Text(
      '$percent%',
      style: theme.textTheme.bodySmall?.copyWith(
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    final money = MoneyText(
      amount,
      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
    );
    if (stacked) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: FutureMintTokens.space2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                dot,
                const SizedBox(width: FutureMintTokens.space3),
                Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(
                left: 10 + FutureMintTokens.space3,
              ),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: FutureMintTokens.space3,
                children: [percentText, money],
              ),
            ),
          ],
        ),
      );
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 40),
      child: Row(
        children: [
          dot,
          const SizedBox(width: FutureMintTokens.space3),
          Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
          const SizedBox(width: FutureMintTokens.space3),
          percentText,
          const SizedBox(width: FutureMintTokens.space3),
          money,
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(3),
        ),
        child: const SizedBox.square(dimension: 10),
      ),
      const SizedBox(width: 6),
      Text(label, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}
