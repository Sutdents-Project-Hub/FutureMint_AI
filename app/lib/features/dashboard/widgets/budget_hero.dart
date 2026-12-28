import 'package:flutter/material.dart';

import '../../../core/models.dart';
import '../../../design/tokens.dart';
import '../../../shared/money_text.dart';

/// The one number the home page is about: what is still safe to spend.
class BudgetHero extends StatelessWidget {
  const BudgetHero({super.key, required this.summary});

  final DashboardSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = FutureMintTokens.isDark(context);
    final over = summary.availableMinor < 0;
    final ratio = summary.monthlyBudgetMinor == 0
        ? 0.0
        : (summary.availableMinor / summary.monthlyBudgetMinor).clamp(0.0, 1.0);
    const foreground = Colors.white;
    final muted = foreground.withValues(alpha: .78);
    final spent = summary.expenseMinor + summary.subscriptionMinor;
    return Semantics(
      container: true,
      label:
          '本月安心可用 ${summary.availableMinor} 元，預算剩餘百分之 ${(ratio * 100).round()}',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final largeText = FutureMintTokens.largeText(context);
          final roomy = constraints.maxWidth >= 580 && !largeText;
          final artSize = roomy ? 132.0 : 92.0;
          final headline = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '本月安心可用',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: FutureMintTokens.space1),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: MoneyText(
                  summary.availableMinor,
                  style: theme.textTheme.displaySmall?.copyWith(
                    color: foreground,
                    fontSize: roomy ? 48 : 38,
                  ),
                ),
              ),
              const SizedBox(height: FutureMintTokens.space1),
              Text(
                over ? '已超出本月預算' : '預算還剩 ${(ratio * 100).round()}%',
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
            ],
          );
          return Container(
            key: const Key('dashboard-budget-hero'),
            padding: EdgeInsets.all(
              roomy ? FutureMintTokens.space5 : FutureMintTokens.space4 + 4,
            ),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: dark
                    ? const [Color(0xFF3B3474), Color(0xFF282450)]
                    : const [Color(0xFF6352C4), FutureMintTokens.tealDark],
              ),
              borderRadius: BorderRadius.circular(FutureMintTokens.radiusLarge),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: headline),
                    if (!largeText) ...[
                      const SizedBox(width: FutureMintTokens.space3),
                      Image.asset(
                        'assets/images/mascot_yellow.webp',
                        key: const Key('dashboard-mascot'),
                        width: artSize,
                        height: artSize,
                        excludeFromSemantics: true,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: FutureMintTokens.space4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: SizedBox(
                    key: const Key('dashboard-budget-progress'),
                    height: 10,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ColoredBox(color: foreground.withValues(alpha: .2)),
                        FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: ratio,
                          child: const DecoratedBox(
                            decoration: BoxDecoration(
                              color: FutureMintTokens.fresh,
                              borderRadius: BorderRadius.all(
                                Radius.circular(5),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: FutureMintTokens.space3),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: FutureMintTokens.space4,
                  children: [
                    _Figure(label: '已支出', value: spent, color: foreground),
                    _Figure(
                      label: '月預算',
                      value: summary.monthlyBudgetMinor,
                      color: foreground,
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: '$label ',
          style: TextStyle(color: color.withValues(alpha: .78)),
        ),
        TextSpan(
          text: formatTwd(value),
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    ),
    style: Theme.of(context).textTheme.bodySmall,
  );
}
