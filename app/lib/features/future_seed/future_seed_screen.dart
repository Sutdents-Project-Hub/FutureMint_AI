import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app/app_router.dart';
import '../../core/models.dart';
import '../../design/soft_components.dart';
import '../../design/tokens.dart';
import '../../shared/app_page.dart';
import '../../shared/money_text.dart';
import '../../shared/status_notices.dart';
import '../../state/app_controller.dart';
import '../learning/coach_chat_card.dart';
import 'investment_chart.dart';

class FutureSeedScreen extends StatefulWidget {
  const FutureSeedScreen({super.key});

  @override
  State<FutureSeedScreen> createState() => _FutureSeedScreenState();
}

class _FutureSeedScreenState extends State<FutureSeedScreen> {
  static const _coachTopics = <String, String>{
    'risk': '波動風險',
    'compound': '複利存錢',
    'general': '我的情境',
  };

  static const _quickPrompts = <CoachQuickPrompt>[
    (label: '為什麼中間掉下去？', topic: 'risk', question: '為什麼這條線中間掉下去了？'),
    (label: '什麼是分散風險？', topic: 'risk', question: '什麼是分散風險？'),
    (label: '複利怎麼發生？', topic: 'compound', question: '複利怎麼發生？'),
  ];

  final _scrollController = ScrollController();
  double _initial = 4200;
  double _monthly = 500;
  double _years = 5;
  InvestmentScenarioId _selectedId = InvestmentScenarioId.balanced;
  int? _inspectedYear;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _runSimulation(AppController controller) async {
    await controller.runInvestmentSimulation(
      initialAmountMinor: _initial.round(),
      monthlyContributionMinor: _monthly.round(),
      years: _years.round(),
    );
    if (!mounted ||
        controller.errorMessage != null ||
        controller.investmentSimulation == null) {
      return;
    }
    HapticFeedback.lightImpact();
    setState(() {
      _inspectedYear = controller.investmentSimulation!.years;
    });
    if (_scrollController.hasClients) {
      final reduced = MediaQuery.disableAnimationsOf(context);
      if (reduced) {
        _scrollController.jumpTo(0);
      } else {
        await _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final simulation = controller.investmentSimulation;
    final activeYear = simulation == null
        ? null
        : (_inspectedYear ?? simulation.years).clamp(0, simulation.years);

    return AppPage(
      title: '未來',
      root: true,
      scrollController: _scrollController,
      bottomAction: FilledButton(
        key: const Key('future-seed-run-button'),
        onPressed: controller.busy ? null : () => _runSimulation(controller),
        child: controller.busy
            ? const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: FutureMintTokens.space2),
                  Text('試算中…'),
                ],
              )
            : const Text('開始試算'),
      ),
      children: [
        if (AiConsentNotice.shouldShow(controller)) ...[
          const AiConsentNotice(),
          const SizedBox(height: FutureMintTokens.cardGap),
        ],
        _MainSimulationCard(
          simulation: simulation,
          previewMonthly: _monthly.round(),
          previewYears: _years.round(),
          selectedId: _selectedId,
          inspectedYear: activeYear,
          onSelected: (value) => setState(() => _selectedId = value),
          onYearInspected: (year) => setState(() => _inspectedYear = year),
        ),
        const SizedBox(height: FutureMintTokens.cardGap),
        _ControlsCard(
          initial: _initial,
          monthly: _monthly,
          years: _years,
          onInitial: (value) => setState(() => _initial = value),
          onMonthly: (value) => setState(() => _monthly = value),
          onYears: (value) => setState(() => _years = value),
          onPreset: (nextInitial, nextMonthly, nextYears) => setState(() {
            _initial = nextInitial;
            _monthly = nextMonthly;
            _years = nextYears;
          }),
        ),
        const SizedBox(height: FutureMintTokens.sectionGap),
        _InvestmentLabEntryCard(
          onOpen: () => openAppPath(context, '/future-seed/investment-lab'),
        ),
        const SizedBox(height: FutureMintTokens.sectionGap),
        CoachChatCard(
          key: const Key('future-seed-coach-card'),
          questionFieldKey: const Key('future-seed-coach-question'),
          sendButtonKey: const Key('ask-future-seed-coach'),
          replyKey: const Key('future-seed-coach-reply'),
          topics: _coachTopics,
          initialTopic: 'risk',
          quickPrompts: _quickPrompts,
          hintText: '例如：如果中間下跌，我應該觀察什麼？',
          reply: controller.coachReply,
          busy: controller.busy,
          enabled: controller.isAiEnabled,
          disabledMessage: controller.aiSettings?.activeGiftEnded == true
              ? '免費 AI 體驗已結束，情境試算照常使用。'
              : controller.aiSettings?.activeNeedsReconnect == true
              ? 'ChatGPT 需要重新連結，完成後即可繼續提問。'
              : !controller.canWrite
              ? '目前為唯讀模式，情境試算仍可使用。'
              : '啟用 AI 後，可針對試算情境向教練提問。',
          onAsk: (topic, question, style) => controller.askCoach(
            topic: topic,
            question: question,
            style: style,
            scenarioId: _selectedId,
            selectedYear: activeYear,
          ),
        ),
        const SizedBox(height: FutureMintTokens.sectionGap),
        Text(
          '教育情境僅供理財學習，這不是報酬預測，AI 可能出錯，不構成投資建議。',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

/// `每月存 NT$ 500，5 年後`. When it does not fit on one line it breaks after
/// the comma, so a narrow card never strands `年後` on a line of its own.
class _SavingHeadline extends StatelessWidget {
  const _SavingHeadline({
    required this.monthly,
    required this.years,
    required this.style,
  });

  final String monthly;
  final int years;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final text = '每月存 $monthly，$years 年後';
      double widthOf(String value) {
        final painter = TextPainter(
          text: TextSpan(text: value, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();
        final width = painter.width;
        painter.dispose();
        return width;
      }

      final plain = Text(text, style: style);
      if (widthOf(text) <= constraints.maxWidth) return plain;
      // Too long for one line: hold the line to the width of the first half so
      // the break falls right after the comma.
      final firstHalf = widthOf(text.substring(0, text.indexOf('，') + 1));
      if (firstHalf >= constraints.maxWidth) return plain;
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: SizedBox(width: firstHalf.ceilToDouble() + 1, child: plain),
      );
    },
  );
}

class _MainSimulationCard extends StatelessWidget {
  const _MainSimulationCard({
    required this.simulation,
    required this.previewMonthly,
    required this.previewYears,
    required this.selectedId,
    required this.inspectedYear,
    required this.onSelected,
    required this.onYearInspected,
  });

  final InvestmentSimulation? simulation;
  final int previewMonthly;
  final int previewYears;
  final InvestmentScenarioId selectedId;
  final int? inspectedYear;
  final ValueChanged<InvestmentScenarioId> onSelected;
  final ValueChanged<int> onYearInspected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = simulation;
    if (current == null) {
      final largeText = FutureMintTokens.largeText(context);
      return SoftCard(
        key: const Key('future-seed-empty-state'),
        borderWidth: 1,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SavingHeadline(
                    monthly: formatTwd(previewMonthly),
                    years: previewYears,
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: FutureMintTokens.space2),
                  Text(
                    '調整下方金額與年數，按「開始試算」比較三條教育情境。',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (!largeText) ...[
              const SizedBox(width: FutureMintTokens.space3),
              Image.asset(
                'assets/images/crew_grow.webp',
                width: 76,
                height: 76,
                fit: BoxFit.contain,
                excludeFromSemantics: true,
              ),
            ],
          ],
        ),
      );
    }

    final selected = current.scenarios.firstWhere(
      (scenario) => scenario.id == selectedId,
      orElse: () => current.scenarios.firstWhere(
        (scenario) => scenario.id == InvestmentScenarioId.balanced,
        orElse: () => current.scenarios.first,
      ),
    );
    final activeYear = (inspectedYear ?? current.years).clamp(0, current.years);
    final inspectedPoint = selected.yearlyPoints.firstWhere(
      (point) => point.year == activeYear,
      orElse: () => selected.yearlyPoints.last,
    );
    final pointGrowth =
        inspectedPoint.balanceMinor - inspectedPoint.principalMinor;
    final colors = InvestmentScenarioChart.colorsFor(context);

    return SoftCard(
      key: const Key('future-seed-main-card'),
      borderWidth: 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SavingHeadline(
            monthly: formatTwd(current.monthlyContributionMinor),
            years: current.years,
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: FutureMintTokens.space1),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: MoneyText(
              selected.endingBalanceMinor,
              key: const Key('future-seed-hero-amount'),
              style: theme.textTheme.displaySmall?.copyWith(
                fontSize: 38,
                color: FutureMintTokens.brandInk(context),
              ),
            ),
          ),
          const SizedBox(height: FutureMintTokens.space1),
          // Each piece stays whole: an amount is never split across lines.
          Wrap(
            spacing: FutureMintTokens.space3,
            runSpacing: FutureMintTokens.space1,
            children: [
              for (final piece in [
                selected.title,
                '假設年化 ${selected.assumedAnnualRatePercent}%',
                selected.riskLabel,
                if (current.initialAmountMinor > 0)
                  '含已存 ${formatTwd(current.initialAmountMinor)}',
              ])
                Text(piece, style: theme.textTheme.bodySmall),
            ],
          ),
          const SizedBox(height: FutureMintTokens.space4),
          Wrap(
            spacing: FutureMintTokens.space5,
            runSpacing: FutureMintTokens.space3,
            children: [
              _SummaryMetric(
                label: '投入本金',
                value: formatTwd(selected.principalMinor),
              ),
              _SummaryMetric(
                label: '假設成長',
                value: formatTwd(selected.growthMinor, showPlus: true),
                valueColor: selected.growthMinor >= 0
                    ? FutureMintTokens.positiveInk(context)
                    : FutureMintTokens.dangerInk(context),
              ),
              _SummaryMetric(
                label: '最大回落',
                value: '${selected.maxDrawdownPercent}%',
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: FutureMintTokens.space3),
            child: Divider(),
          ),
          _YearInspectionBar(
            year: inspectedPoint.year,
            maxYears: current.years,
            balanceMinor: inspectedPoint.balanceMinor,
            principalMinor: inspectedPoint.principalMinor,
            growthMinor: pointGrowth,
            eventLabel: inspectedPoint.eventLabel,
            onYearChanged: onYearInspected,
          ),
          const SizedBox(height: FutureMintTokens.space3),
          SizedBox(
            height: 240,
            child: InvestmentScenarioChart(
              scenarios: current.scenarios,
              selectedId: selected.id,
              inspectedYear: activeYear,
              onSelected: onSelected,
              onYearInspected: onYearInspected,
            ),
          ),
          const SizedBox(height: FutureMintTokens.space4),
          LayoutBuilder(
            builder: (context, constraints) {
              final compact =
                  constraints.maxWidth < 295 ||
                  FutureMintTokens.largeText(context);
              if (compact) {
                return Wrap(
                  spacing: FutureMintTokens.space2,
                  runSpacing: FutureMintTokens.space2,
                  children: [
                    for (final (index, scenario) in current.scenarios.indexed)
                      ChoiceChip(
                        avatar: Icon(
                          scenario.id == selected.id
                              ? Icons.check_circle_rounded
                              : Icons.circle,
                          size: scenario.id == selected.id ? 16 : 10,
                          color: colors[index % colors.length],
                        ),
                        label: Text(scenario.title),
                        selected: scenario.id == selected.id,
                        onSelected: (_) => onSelected(scenario.id),
                      ),
                  ],
                );
              }
              return SegmentedButton<InvestmentScenarioId>(
                showSelectedIcon: true,
                style: const ButtonStyle(
                  padding: WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: FutureMintTokens.space2),
                  ),
                ),
                segments: [
                  for (final scenario in current.scenarios)
                    ButtonSegment(
                      value: scenario.id,
                      label: Text(
                        scenario.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                selected: {selected.id},
                onSelectionChanged: (values) => onSelected(values.first),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.bodySmall),
        const SizedBox(height: FutureMintTokens.space1),
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            color: valueColor,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _YearInspectionBar extends StatelessWidget {
  const _YearInspectionBar({
    required this.year,
    required this.maxYears,
    required this.balanceMinor,
    required this.principalMinor,
    required this.growthMinor,
    required this.eventLabel,
    required this.onYearChanged,
  });

  final int year;
  final int maxYears;
  final int balanceMinor;
  final int principalMinor;
  final int growthMinor;
  final String? eventLabel;
  final ValueChanged<int> onYearChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      key: const Key('future-seed-year-detail'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '第 $year 年 · ${formatTwd(balanceMinor)}',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            IconButton(
              tooltip: '上一年',
              onPressed: year > 0 ? () => onYearChanged(year - 1) : null,
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            IconButton(
              tooltip: '下一年',
              onPressed: year < maxYears ? () => onYearChanged(year + 1) : null,
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        Wrap(
          spacing: FutureMintTokens.space3,
          children: [
            for (final piece in [
              '本金 ${formatTwd(principalMinor)}',
              '成長 ${formatTwd(growthMinor, showPlus: true)}',
            ])
              Text(
                piece,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
          ],
        ),
        if (eventLabel != null)
          Padding(
            padding: const EdgeInsets.only(top: FutureMintTokens.space1),
            child: Text(
              '情境事件：$eventLabel',
              style: theme.textTheme.bodySmall?.copyWith(
                color: FutureMintTokens.brandInk(context),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }
}

/// Stays usable while something loads: the values are only read when a
/// simulation starts, and other pages load data on top of this one.
class _ControlsCard extends StatelessWidget {
  const _ControlsCard({
    required this.initial,
    required this.monthly,
    required this.years,
    required this.onInitial,
    required this.onMonthly,
    required this.onYears,
    required this.onPreset,
  });

  final double initial;
  final double monthly;
  final double years;
  final ValueChanged<double> onInitial;
  final ValueChanged<double> onMonthly;
  final ValueChanged<double> onYears;
  final void Function(double initial, double monthly, double years) onPreset;

  static const _presets = [
    ('從零開始', 0.0, 300.0, 3.0),
    ('穩定累積', 4200.0, 500.0, 5.0),
    ('長期目標', 0.0, 1000.0, 10.0),
  ];

  bool _matchesPreset(double pInitial, double pMonthly, double pYears) =>
      initial.round() == pInitial.round() &&
      monthly.round() == pMonthly.round() &&
      years.round() == pYears.round();

  @override
  Widget build(BuildContext context) => SectionCard(
    key: const Key('future-seed-controls'),
    title: '試算條件',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: FutureMintTokens.space2,
          runSpacing: FutureMintTokens.space2,
          children: [
            for (final (label, pInitial, pMonthly, pYears) in _presets)
              ChoiceChip(
                avatar: _matchesPreset(pInitial, pMonthly, pYears)
                    ? const Icon(Icons.check_rounded, size: 16)
                    : null,
                label: Text(label),
                selected: _matchesPreset(pInitial, pMonthly, pYears),
                onSelected: (_) => onPreset(pInitial, pMonthly, pYears),
              ),
          ],
        ),
        const SizedBox(height: FutureMintTokens.space3),
        _SliderField(
          fieldKey: 'initial',
          label: '已存金額',
          unit: '元',
          format: formatTwd,
          value: initial,
          min: 0,
          max: 20000,
          step: 500,
          onChanged: onInitial,
        ),
        _SliderField(
          fieldKey: 'monthly',
          label: '每月存入',
          unit: '元',
          format: formatTwd,
          value: monthly,
          min: 100,
          max: 5000,
          step: 100,
          onChanged: onMonthly,
        ),
        _SliderField(
          fieldKey: 'years',
          label: '持續年數',
          unit: '年',
          format: (value) => '$value 年',
          value: years,
          min: 1,
          max: 20,
          step: 1,
          isLast: true,
          onChanged: onYears,
        ),
      ],
    ),
  );
}

class _SliderField extends StatelessWidget {
  const _SliderField({
    required this.fieldKey,
    required this.label,
    required this.unit,
    required this.format,
    required this.value,
    required this.min,
    required this.max,
    required this.step,
    required this.onChanged,
    this.isLast = false,
  });

  final String fieldKey;
  final String label;
  final String unit;
  final String Function(int value) format;
  final double value;
  final double min;
  final double max;
  final double step;
  final ValueChanged<double> onChanged;
  final bool isLast;

  String get valueLabel => format(value.round());

  double _snap(double nextValue) =>
      ((nextValue / step).round() * step).clamp(min, max);

  Future<void> _openDirectInput(BuildContext context) async {
    final next = await showDialog<int>(
      context: context,
      builder: (_) => _DirectNumberInputDialog(
        label: label,
        unit: unit,
        initialValue: value.round(),
        min: min.round(),
        max: max.round(),
      ),
    );
    if (next != null) {
      onChanged(next.toDouble());
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final valueControl = Semantics(
      button: true,
      label: '直接輸入$label，目前 $valueLabel',
      child: InkWell(
        key: Key('future-seed-value-$fieldKey'),
        onTap: () => _openDirectInput(context),
        borderRadius: BorderRadius.circular(FutureMintTokens.radiusSmall),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Align(
            alignment: Alignment.centerRight,
            widthFactor: 1,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      valueLabel,
                      textAlign: TextAlign.right,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: FutureMintTokens.brandInk(context),
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: FutureMintTokens.space1),
                Icon(
                  Icons.edit_outlined,
                  size: 15,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : FutureMintTokens.space2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                flex: 5,
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: FutureMintTokens.space2),
              Expanded(
                flex: 6,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: valueControl,
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 6,
              trackShape: const _EdgeAlignedSliderTrackShape(),
              tickMarkShape: SliderTickMarkShape.noTickMark,
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
              activeTrackColor: scheme.primary,
              inactiveTrackColor: scheme.primary.withValues(alpha: .24),
            ),
            child: Slider(
              padding: const EdgeInsets.symmetric(vertical: 14),
              value: value.clamp(min, max),
              min: min,
              max: max,
              label: valueLabel,
              // Screen readers announce the value they are about to set.
              semanticFormatterCallback: (next) =>
                  '$label，${format(_snap(next).round())}',
              onChanged: (nextValue) => onChanged(_snap(nextValue)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Aligns the slider track flush with the card's left and right inner edges.
class _EdgeAlignedSliderTrackShape extends RoundedRectSliderTrackShape {
  const _EdgeAlignedSliderTrackShape();

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final trackHeight = sliderTheme.trackHeight ?? 6;
    final trackTop = offset.dy + (parentBox.size.height - trackHeight) / 2;
    return Rect.fromLTWH(
      offset.dx,
      trackTop,
      parentBox.size.width,
      trackHeight,
    );
  }
}

class _DirectNumberInputDialog extends StatefulWidget {
  const _DirectNumberInputDialog({
    required this.label,
    required this.unit,
    required this.initialValue,
    required this.min,
    required this.max,
  });

  final String label;
  final String unit;
  final int initialValue;
  final int min;
  final int max;

  @override
  State<_DirectNumberInputDialog> createState() =>
      _DirectNumberInputDialogState();
}

class _DirectNumberInputDialogState extends State<_DirectNumberInputDialog> {
  late final _controller = TextEditingController(
    text: '${widget.initialValue}',
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _confirm() {
    final parsed = int.tryParse(_controller.text.trim());
    if (parsed == null || parsed < widget.min || parsed > widget.max) {
      setState(() {
        _error = '請輸入 ${widget.min} 到 ${widget.max} 之間的整數。';
      });
      return;
    }
    Navigator.of(context).pop(parsed);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('輸入${widget.label}'),
    content: SingleChildScrollView(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: TextField(
          key: const Key('future-seed-direct-input'),
          controller: _controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onSubmitted: (_) => _confirm(),
          decoration: InputDecoration(
            labelText: '${widget.label}（${widget.unit}）',
            helperText: '範圍：${widget.min} – ${widget.max} ${widget.unit}',
            errorText: _error,
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('取消'),
      ),
      FilledButton(onPressed: _confirm, child: const Text('套用')),
    ],
  );
}

class _InvestmentLabEntryCard extends StatelessWidget {
  const _InvestmentLabEntryCard({required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SoftCard(
      key: const Key('investment-lab-entry'),
      borderWidth: 1,
      padding: EdgeInsets.zero,
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onOpen,
          child: Padding(
            padding: FutureMintTokens.cardPadding(context),
            child: Row(
              children: [
                const IconTile(
                  icon: Icons.candlestick_chart_rounded,
                  color: FutureMintTokens.teal,
                  size: 48,
                ),
                const SizedBox(width: FutureMintTokens.space3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('投資練習', style: theme.textTheme.titleLarge),
                      const SizedBox(height: FutureMintTokens.space1),
                      Text(
                        '用虛擬資金與證交所盤後快照練習配置與買賣。',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: FutureMintTokens.space2),
                Icon(
                  Icons.chevron_right_rounded,
                  color: theme.colorScheme.primary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
