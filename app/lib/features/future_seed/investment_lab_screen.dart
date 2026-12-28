import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../design/soft_components.dart';
import '../../design/tokens.dart';
import '../../shared/app_page.dart';
import '../../shared/async_panel.dart';
import '../../shared/date_text.dart';
import '../../shared/money_text.dart';
import '../../shared/status_notices.dart';
import '../../state/app_controller.dart';

final _priceFormat = NumberFormat('#,##0.00', 'zh_TW');

String _formatSharePrice(double value) => 'NT\$ ${_priceFormat.format(value)}';

class InvestmentLabScreen extends StatefulWidget {
  const InvestmentLabScreen({super.key});

  @override
  State<InvestmentLabScreen> createState() => _InvestmentLabScreenState();
}

class _InvestmentLabScreenState extends State<InvestmentLabScreen> {
  bool _requested = false;
  VirtualInvestmentOrder? _latestOrder;

  /// Quote shown when the order was sent; kept so a retry can still tell the
  /// user that it was filled at a newer price.
  MarketQuote? _expectedQuote;
  bool _executionQuoteChanged = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_requested) return;
    _requested = true;
    final controller = context.read<AppController>();
    if (controller.investmentLab == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) controller.loadInvestmentLab();
      });
    }
  }

  Future<bool> _runOrder(
    AppController controller,
    Future<void> Function() request, {
    MarketQuote? expectedQuote,
  }) async {
    if (expectedQuote != null) _expectedQuote = expectedQuote;
    setState(() {
      _latestOrder = null;
      _executionQuoteChanged = false;
    });
    await request();
    if (!mounted) return false;
    if (controller.errorMessage != null || controller.hasPendingOrder) {
      return false;
    }
    // Match by key: another device on this account may have added orders too.
    final saved = controller.investmentLab?.orders
        .where((order) => order.idempotencyKey == controller.lastOrderKey)
        .firstOrNull;
    if (saved != null) {
      final expectedQuote = _expectedQuote;
      _expectedQuote = null;
      HapticFeedback.lightImpact();
      setState(() {
        _latestOrder = saved;
        _executionQuoteChanged =
            expectedQuote != null &&
            (saved.unitPrice != expectedQuote.price ||
                saved.quoteAsOf != expectedQuote.asOf ||
                saved.quoteSource != expectedQuote.source);
      });
    }
    return true;
  }

  Future<void> _openOrderSheet(MarketQuote initialQuote) async {
    final controller = context.read<AppController>();
    controller.clearMessages();
    setState(() {
      _latestOrder = null;
      _executionQuoteChanged = false;
    });
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => ChangeNotifierProvider<AppController>.value(
        value: controller,
        child: _OrderBottomSheet(
          symbol: initialQuote.symbol,
          fallbackQuote: initialQuote,
          onExecuteOrder: (quote, side, quantity) => _runOrder(
            controller,
            () => controller.placeInvestmentOrder(
              symbol: quote.symbol,
              side: side,
              quantity: quantity,
            ),
            expectedQuote: quote,
          ),
          onRetryPending: () =>
              _runOrder(controller, controller.retryPendingOrder),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final lab = controller.investmentLab;

    if (lab == null && !controller.hasPendingOrder) {
      return AppPage.body(
        title: '投資練習',
        body: AsyncPanel(
          busy: controller.busy,
          errorMessage: controller.busy
              ? null
              : (controller.errorMessage ?? '目前無法載入投資練習資料。'),
          onRetry: controller.busy ? null : controller.loadInvestmentLab,
          child: const SizedBox.shrink(),
        ),
      );
    }

    return AppPage(
      title: '投資練習',
      scrollKey: const Key('investment-lab-scroll'),
      onRefresh: controller.loadInvestmentLab,
      children: [
        if (controller.hasPendingOrder) ...[
          NoticeCard(
            key: const Key('investment-lab-pending-order'),
            tone: NoticeTone.warning,
            title: '上一筆虛擬訂單尚待確認',
            message: '重試會使用原訂單，不會重複建立新交易。',
            actionLabel: '重試原訂單',
            onAction: controller.busy || !controller.canWrite
                ? null
                : () => _runOrder(controller, controller.retryPendingOrder),
          ),
          const SizedBox(height: FutureMintTokens.cardGap),
        ],
        if (_latestOrder != null) ...[
          NoticeCard(
            key: const Key('investment-lab-order-result'),
            tone: NoticeTone.success,
            title: _executionQuoteChanged ? '虛擬訂單已成交（行情已更新）' : '虛擬訂單已成交',
            message:
                '${_latestOrder!.side == InvestmentOrderSide.buy ? '買入' : '賣出'} '
                '${_latestOrder!.symbol} ${_latestOrder!.name} ${_latestOrder!.quantity} 股 · '
                '單價 NT\$${_latestOrder!.unitPrice.toStringAsFixed(2)} · '
                '資料日 ${_latestOrder!.quoteAsOf.toIso8601String().split('T').first}',
            onClose: () => setState(() => _latestOrder = null),
          ),
          const SizedBox(height: FutureMintTokens.cardGap),
        ],
        if (lab == null)
          SoftCard(
            borderWidth: 1,
            child: AsyncPanel(
              busy: controller.busy,
              errorMessage: controller.busy
                  ? null
                  : (controller.errorMessage ?? '目前無法載入投資練習資料。'),
              onRetry: controller.busy ? null : controller.loadInvestmentLab,
              child: const SizedBox.shrink(),
            ),
          )
        else ...[
          _PortfolioHero(lab: lab),
          const SizedBox(height: FutureMintTokens.space2),
          _MarketSourceLine(market: lab.market),
          const SizedBox(height: FutureMintTokens.space2),
          _MarketListSection(
            quotes: lab.market.quotes,
            busy: controller.busy,
            onSelectQuote: _openOrderSheet,
          ),
          const SizedBox(height: FutureMintTokens.sectionGap),
          _HoldingsSection(lab: lab),
          const SizedBox(height: FutureMintTokens.cardGap),
          _OrderHistorySection(orders: lab.orders),
          const SizedBox(height: FutureMintTokens.sectionGap),
          if (AiConsentNotice.shouldShow(controller)) ...[
            const AiConsentNotice(),
            const SizedBox(height: FutureMintTokens.cardGap),
          ],
          _PracticeDiceSection(
            event: controller.practiceDiceEvent,
            reply: controller.diceCoachReply,
            busy: controller.busy,
            onRoll: controller.rollInvestmentDice,
            onAsk:
                controller.practiceDiceEvent == null || !controller.isAiEnabled
                ? null
                : controller.askDiceCoach,
          ),
          const SizedBox(height: FutureMintTokens.sectionGap),
          Text(
            '虛擬資金僅供理財練習，行情為延遲快照（非即時），AI 可能出錯，不構成投資建議。',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}

class _PortfolioHero extends StatelessWidget {
  const _PortfolioHero({required this.lab});

  final InvestmentLab lab;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gain = lab.gainLossMinor;
    final gainColor = FutureMintTokens.marketInk(context, gain);
    final signedGain = formatTwd(gain, showPlus: gain > 0);
    final signedPercent =
        '${lab.returnPercent > 0 ? '+' : ''}${lab.returnPercent.toStringAsFixed(2)}%';

    return SoftCard(
      key: const Key('investment-lab-portfolio-hero'),
      borderWidth: 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '虛擬總資產',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                '虛擬資金',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: FutureMintTokens.brandInk(context),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: FutureMintTokens.space1),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: MoneyText(
              lab.totalAssetMinor,
              style: theme.textTheme.displaySmall?.copyWith(fontSize: 36),
            ),
          ),
          const SizedBox(height: FutureMintTokens.space2),
          Semantics(
            label:
                '虛擬損益 ${gain == 0
                    ? ''
                    : gain > 0
                    ? '正 '
                    : '負 '}${gain.abs()} 元，報酬率 $signedPercent',
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('損益', style: theme.textTheme.bodySmall),
                const SizedBox(width: FutureMintTokens.space2),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '$signedGain ($signedPercent)',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: gainColor,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: FutureMintTokens.space3),
            child: Divider(),
          ),
          Row(
            children: [
              Expanded(
                child: _AlignedBalanceColumn(
                  label: '現金',
                  amountMinor: lab.cashMinor,
                ),
              ),
              const SizedBox(width: FutureMintTokens.space3),
              Expanded(
                child: _AlignedBalanceColumn(
                  label: '持股',
                  amountMinor: lab.marketValueMinor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AlignedBalanceColumn extends StatelessWidget {
  const _AlignedBalanceColumn({required this.label, required this.amountMinor});

  final String label;
  final int amountMinor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, maxLines: 1, style: theme.textTheme.bodySmall),
        const SizedBox(height: FutureMintTokens.space1),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: MoneyText(
            amountMinor,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _MarketSourceLine extends StatelessWidget {
  const _MarketSourceLine({required this.market});

  final MarketSnapshot market;

  static const _twseLicenseText =
      '正式盤後行情來源：金融監督管理委員會證券期貨局／臺灣證券交易所。'
      '資料集：盤後資訊 > 個股日成交資訊（資料集 11549，2017 年釋出；資料日期依畫面標示）。\n\n'
      '此開放資料依政府資料開放授權條款第 1 版進行公眾釋出；'
      '使用者於遵守條款各項規定之前提下，得利用之。\n'
      '資料集：https://data.gov.tw/dataset/11549\n'
      '授權條款：https://data.gov.tw/license\n\n'
      '本 App 選取部分標的並計算虛擬練習結果，未獲資料提供機關背書。'
      '無法取得最新資料時改用固定的教學行情，訪客使用模擬資料，畫面都會標示，不代表即時行情。';

  void _showLicenseDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('行情資料授權'),
        content: const SingleChildScrollView(
          child: SelectableText(_twseLicenseText),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('關閉'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final asOf = market.quotes.isEmpty
        ? '無資料日'
        : formatDay(market.quotes.first.asOf);
    final statusTag =
        market.isFallback ||
            market.source == MarketQuoteSource.educationalSnapshot
        ? '備援快照 · 非即時'
        : '盤後資料 · 非即時';

    return Row(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(left: FutureMintTokens.space4),
            // One plain sentence: which day the prices are from and that they
            // are not live. The source name is in the licence dialog.
            child: Text(
              '行情日期 $asOf，$statusTag',
              style: theme.textTheme.bodySmall,
            ),
          ),
        ),
        IconButton(
          key: const Key('market-license-button'),
          tooltip: '行情資料授權',
          onPressed: () => _showLicenseDialog(context),
          icon: const Icon(Icons.info_outline_rounded, size: 20),
        ),
      ],
    );
  }
}

class _MarketListSection extends StatelessWidget {
  const _MarketListSection({
    required this.quotes,
    required this.busy,
    required this.onSelectQuote,
  });

  final List<MarketQuote> quotes;
  final bool busy;
  final ValueChanged<MarketQuote> onSelectQuote;

  @override
  Widget build(BuildContext context) => SectionCard(
    key: const Key('investment-lab-market-list'),
    title: '行情',
    trailing: Text('紅漲綠跌', style: Theme.of(context).textTheme.bodySmall),
    flushBody: quotes.isNotEmpty,
    child: quotes.isEmpty
        ? Text(
            '目前沒有可用的行情快照，請下拉重新整理。',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, quote) in quotes.indexed) ...[
                if (index > 0) const Divider(indent: FutureMintTokens.space4),
                _QuoteRow(
                  key: Key('market-quote-${quote.symbol}'),
                  quote: quote,
                  onTap: busy ? null : () => onSelectQuote(quote),
                ),
              ],
            ],
          ),
  );
}

class _QuoteRow extends StatelessWidget {
  const _QuoteRow({super.key, required this.quote, required this.onTap});

  final MarketQuote quote;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final padding = FutureMintTokens.cardPadding(context);
    final changeColor = FutureMintTokens.marketInk(context, quote.change);
    final sign = quote.change > 0 ? '+' : '';
    final changeLabel =
        '$sign${quote.change.toStringAsFixed(2)} '
        '($sign${quote.changePercent.toStringAsFixed(2)}%)';
    final stacked = FutureMintTokens.largeText(context);

    return Semantics(
      button: onTap != null,
      label:
          '${quote.name}，代號 ${quote.symbol}，價格 ${_formatSharePrice(quote.price)}，漲跌 $changeLabel，點選開啟下單面板',
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: padding.left,
              vertical: FutureMintTokens.space3,
            ),
            child: stacked
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '${quote.name} · ${quote.symbol}',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: FutureMintTokens.space1),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: FutureMintTokens.space3,
                        runSpacing: FutureMintTokens.space1,
                        children: [
                          Text(
                            _formatSharePrice(quote.price),
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          Text(
                            changeLabel,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: changeColor,
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              quote.name,
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${quote.symbol} · ${quote.sector}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: FutureMintTokens.space3),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            _formatSharePrice(quote.price),
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            changeLabel,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: changeColor,
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: FutureMintTokens.space1),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

int _ownedShares(InvestmentLab lab, String symbol) => lab.holdings
    .where((holding) => holding.symbol == symbol)
    .fold<int>(0, (sum, holding) => sum + holding.quantity);

class _OrderBottomSheet extends StatefulWidget {
  const _OrderBottomSheet({
    required this.symbol,
    required this.fallbackQuote,
    required this.onExecuteOrder,
    required this.onRetryPending,
  });

  final String symbol;
  final MarketQuote fallbackQuote;
  final Future<bool> Function(
    MarketQuote quote,
    InvestmentOrderSide side,
    int quantity,
  )
  onExecuteOrder;
  final Future<bool> Function() onRetryPending;

  @override
  State<_OrderBottomSheet> createState() => _OrderBottomSheetState();
}

class _OrderBottomSheetState extends State<_OrderBottomSheet> {
  final _quantityController = TextEditingController(text: '1');
  InvestmentOrderSide _side = InvestmentOrderSide.buy;
  String? _quantityError;

  @override
  void dispose() {
    _quantityController.dispose();
    super.dispose();
  }

  void _stepQuantity(int delta) {
    final current = int.tryParse(_quantityController.text.trim()) ?? 1;
    final next = (current + delta).clamp(1, 1000);
    _quantityController.text = '$next';
    setState(() => _quantityError = null);
  }

  Future<void> _submit(MarketQuote quote) async {
    final parsed = int.tryParse(_quantityController.text.trim());
    if (parsed == null || parsed < 1 || parsed > 1000) {
      setState(() => _quantityError = '請輸入 1 到 1000 之間的整數。');
      return;
    }
    final controller = context.read<AppController>();
    final lab = controller.investmentLab;
    if (lab != null && !controller.hasPendingOrder) {
      final owned = _ownedShares(lab, quote.symbol);
      final problem = _side == InvestmentOrderSide.sell
          ? owned == 0
                ? '還沒有持有這檔，不能賣出。'
                : parsed > owned
                ? '目前只有 $owned 股。'
                : null
          : (quote.price * parsed).round() > lab.cashMinor
          ? '虛擬現金不足，請減少股數。'
          : null;
      if (problem != null) {
        setState(() => _quantityError = problem);
        return;
      }
    }
    setState(() => _quantityError = null);
    final closed = await widget.onExecuteOrder(quote, _side, parsed);
    if (!mounted) return;
    if (closed) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _retry() async {
    final closed = await widget.onRetryPending();
    if (!mounted) return;
    if (closed) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final lab = controller.investmentLab;
    final quote =
        lab?.market.quotes
            .where((item) => item.symbol == widget.symbol)
            .firstOrNull ??
        widget.fallbackQuote;
    final theme = Theme.of(context);
    final gutter = FutureMintTokens.pageGutter(context);
    final quantity = int.tryParse(_quantityController.text.trim()) ?? 0;
    final estimateMinor = (quote.price * quantity).round();
    final cashMinor = lab?.cashMinor ?? 0;
    final ownedShares = lab == null ? 0 : _ownedShares(lab, quote.symbol);
    final remainingCashMinor = _side == InvestmentOrderSide.buy
        ? cashMinor - estimateMinor
        : cashMinor + estimateMinor;
    final largeText = FutureMintTokens.largeText(context);

    return Padding(
      key: const Key('investment-lab-order-panel'),
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          gutter,
          0,
          gutter,
          FutureMintTokens.space5,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: FutureMintTokens.contentNarrow,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${quote.name}（${quote.symbol}）',
                            style: theme.textTheme.titleLarge,
                          ),
                          Text(
                            '盤後價 ${_formatSharePrice(quote.price)} · ${quote.sector}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: '關閉下單面板',
                      onPressed: controller.busy
                          ? null
                          : () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: FutureMintTokens.space3),
                if (controller.hasPendingOrder) ...[
                  NoticeCard(
                    tone: NoticeTone.warning,
                    title: '上一筆虛擬訂單尚待確認',
                    message: '請先重試原訂單，避免重複送出。',
                    actionLabel: '重試原訂單',
                    onAction: controller.busy || !controller.canWrite
                        ? null
                        : _retry,
                  ),
                  const SizedBox(height: FutureMintTokens.space3),
                ],
                if (controller.errorMessage != null) ...[
                  NoticeCard(
                    tone: NoticeTone.error,
                    title: controller.errorMessage!,
                    onClose: controller.clearMessages,
                  ),
                  const SizedBox(height: FutureMintTokens.space3),
                ],
                if (largeText)
                  Wrap(
                    spacing: FutureMintTokens.space2,
                    runSpacing: FutureMintTokens.space2,
                    children: [
                      ChoiceChip(
                        avatar: Icon(
                          _side == InvestmentOrderSide.buy
                              ? Icons.check_circle_rounded
                              : Icons.add_chart_rounded,
                          size: 18,
                        ),
                        label: const Text('買入'),
                        selected: _side == InvestmentOrderSide.buy,
                        onSelected: controller.busy
                            ? null
                            : (_) => setState(
                                () => _side = InvestmentOrderSide.buy,
                              ),
                      ),
                      ChoiceChip(
                        avatar: Icon(
                          _side == InvestmentOrderSide.sell
                              ? Icons.check_circle_rounded
                              : Icons.sell_outlined,
                          size: 18,
                        ),
                        label: const Text('賣出'),
                        selected: _side == InvestmentOrderSide.sell,
                        onSelected: controller.busy
                            ? null
                            : (_) => setState(
                                () => _side = InvestmentOrderSide.sell,
                              ),
                      ),
                    ],
                  )
                else
                  SegmentedButton<InvestmentOrderSide>(
                    showSelectedIcon: true,
                    segments: const [
                      ButtonSegment(
                        value: InvestmentOrderSide.buy,
                        label: Text('買入'),
                      ),
                      ButtonSegment(
                        value: InvestmentOrderSide.sell,
                        label: Text('賣出'),
                      ),
                    ],
                    selected: {_side},
                    onSelectionChanged: controller.busy
                        ? null
                        : (values) => setState(() => _side = values.first),
                  ),
                const SizedBox(height: FutureMintTokens.space4),
                Row(
                  children: [
                    IconButton.outlined(
                      tooltip: '減少一股',
                      style: IconButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        side: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                      onPressed: controller.busy
                          ? null
                          : () => _stepQuantity(-1),
                      icon: const Icon(Icons.remove_rounded),
                    ),
                    const SizedBox(width: FutureMintTokens.space3),
                    Expanded(
                      child: TextField(
                        key: const Key('investment-order-quantity'),
                        controller: _quantityController,
                        enabled: !controller.busy,
                        textAlign: TextAlign.center,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        onChanged: (_) => setState(() => _quantityError = null),
                        decoration: InputDecoration(
                          labelText: '股數',
                          errorText: _quantityError,
                          errorMaxLines: 3,
                        ),
                      ),
                    ),
                    const SizedBox(width: FutureMintTokens.space3),
                    IconButton.outlined(
                      tooltip: '增加一股',
                      style: IconButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        side: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                      onPressed: controller.busy
                          ? null
                          : () => _stepQuantity(1),
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: FutureMintTokens.space4),
                _SheetFigureRow(label: '預估金額', amountMinor: estimateMinor),
                const SizedBox(height: FutureMintTokens.space2),
                _SheetFigureRow(
                  label: '剩餘現金',
                  amountMinor: remainingCashMinor,
                  highlightDanger: remainingCashMinor < 0,
                ),
                const SizedBox(height: FutureMintTokens.space1),
                Text(
                  _side == InvestmentOrderSide.buy
                      ? '目前可用現金 ${formatTwd(cashMinor)}'
                      : '目前持有 $ownedShares 股 · 可用現金 ${formatTwd(cashMinor)}',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: FutureMintTokens.space2),
                Text(
                  '畫面金額為預估；送出時以伺服器盤後資料成交，未計手續費與稅。',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: FutureMintTokens.space4),
                FilledButton(
                  key: const Key('investment-confirm-order'),
                  onPressed: controller.busy || !controller.canWrite
                      ? null
                      : () => _submit(quote),
                  child: controller.busy
                      ? const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            SizedBox(width: FutureMintTokens.space2),
                            Text('送出中…'),
                          ],
                        )
                      : Text(
                          _side == InvestmentOrderSide.buy ? '確認買入' : '確認賣出',
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SheetFigureRow extends StatelessWidget {
  const _SheetFigureRow({
    required this.label,
    required this.amountMinor,
    this.highlightDanger = false,
  });

  final String label;
  final int amountMinor;
  final bool highlightDanger;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: FutureMintTokens.space3,
      runSpacing: FutureMintTokens.space1,
      children: [
        Text(label, style: theme.textTheme.bodyMedium),
        MoneyText(
          amountMinor,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: highlightDanger
                ? FutureMintTokens.dangerInk(context)
                : theme.colorScheme.onSurface,
          ),
        ),
      ],
    );
  }
}

class _HoldingsSection extends StatelessWidget {
  const _HoldingsSection({required this.lab});

  final InvestmentLab lab;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SectionCard(
      key: const Key('investment-lab-holdings'),
      title: '持股',
      trailing: lab.holdings.isEmpty
          ? null
          : Text(
              '分散度 ${lab.diversificationScore}/100',
              style: theme.textTheme.bodySmall?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
      child: lab.holdings.isEmpty
          ? Text(
              '還沒有持股，點上方行情就能練習下單。',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(lab.learningSummary, style: theme.textTheme.bodySmall),
                const SizedBox(height: FutureMintTokens.space3),
                for (final (index, holding) in lab.holdings.indexed) ...[
                  if (index > 0)
                    const Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: FutureMintTokens.space3,
                      ),
                      child: Divider(),
                    ),
                  _HoldingRow(holding: holding),
                ],
              ],
            ),
    );
  }
}

class _HoldingRow extends StatelessWidget {
  const _HoldingRow({required this.holding});

  final VirtualHolding holding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gain = holding.gainLossMinor;
    final gainColor = FutureMintTokens.marketInk(context, gain);
    final signedGain = formatTwd(gain, showPlus: gain > 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: FutureMintTokens.space3,
          runSpacing: FutureMintTokens.space1,
          children: [
            Text(
              '${holding.name}（${holding.symbol}）· ${holding.quantity} 股',
              style: theme.textTheme.titleMedium,
            ),
            Text(
              '${formatTwd(holding.marketValueMinor)} · $signedGain',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: gainColor,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: FutureMintTokens.space2),
        LinearProgressIndicator(
          value: (holding.allocationPercent / 100).clamp(0.0, 1.0),
          minHeight: 8,
          borderRadius: BorderRadius.circular(4),
          semanticsLabel:
              '${holding.name}配置佔比百分之 ${holding.allocationPercent.round()}',
        ),
        const SizedBox(height: FutureMintTokens.space1),
        Text(
          '配置 ${holding.allocationPercent.toStringAsFixed(1)}% · '
          '均價 ${_formatSharePrice(holding.averageCost)} · '
          '現價 ${_formatSharePrice(holding.currentPrice)}',
          style: theme.textTheme.bodySmall?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _OrderHistorySection extends StatelessWidget {
  const _OrderHistorySection({required this.orders});

  final List<VirtualInvestmentOrder> orders;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final padding = FutureMintTokens.cardPadding(context);
    return SectionCard(
      key: const Key('investment-lab-order-history'),
      title: '交易紀錄',
      flushBody: orders.isNotEmpty,
      child: orders.isEmpty
          ? Text(
              '完成第一筆虛擬買賣後，成交價格與資料日期會記錄在這裡。',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, order) in orders.indexed) ...[
                  if (index > 0) const Divider(indent: FutureMintTokens.space4),
                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: padding.left,
                      vertical: FutureMintTokens.space3,
                    ),
                    child: _OrderHistoryRow(order: order),
                  ),
                ],
              ],
            ),
    );
  }
}

class _OrderHistoryRow extends StatelessWidget {
  const _OrderHistoryRow({required this.order});

  final VirtualInvestmentOrder order;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isBuy = order.side == InvestmentOrderSide.buy;
    final asOf = formatDay(order.quoteAsOf);

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: FutureMintTokens.space3,
      runSpacing: FutureMintTokens.space1,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${isBuy ? '買入' : '賣出'} ${order.name}（${order.symbol}）',
              style: theme.textTheme.titleMedium,
            ),
            Text(
              '${order.quantity} 股 · 單價 NT\$${order.unitPrice.toStringAsFixed(2)} · 資料日 $asOf',
              style: theme.textTheme.bodySmall?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        MoneyText(
          isBuy ? -order.totalMinor : order.totalMinor,
          showPlus: true,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _PracticeDiceSection extends StatelessWidget {
  const _PracticeDiceSection({
    required this.event,
    required this.reply,
    required this.busy,
    required this.onRoll,
    required this.onAsk,
  });

  final PracticeDiceEvent? event;
  final CoachReply? reply;
  final bool busy;
  final VoidCallback onRoll;
  final VoidCallback? onAsk;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final current = event;

    return SectionCard(
      key: const Key('investment-lab-dice'),
      title: '情境骰子',
      actionLabel: current == null ? null : '再擲一次',
      onAction: current == null || busy ? null : onRoll,
      child: current == null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '抽一張情境卡，練習面對漲跌時怎麼想。',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: FutureMintTokens.space3),
                OutlinedButton.icon(
                  onPressed: busy ? null : onRoll,
                  icon: const Icon(Icons.casino_outlined),
                  label: const Text('擲骰子'),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(current.title, style: theme.textTheme.titleLarge),
                const SizedBox(height: FutureMintTokens.space2),
                Text(current.situation, style: theme.textTheme.bodyMedium),
                const SizedBox(height: FutureMintTokens.space2),
                Text(
                  '思考練習：${current.practicePrompt}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (onAsk != null) ...[
                  const SizedBox(height: FutureMintTokens.space3),
                  OutlinedButton.icon(
                    onPressed: busy ? null : onAsk,
                    icon: const Icon(Icons.auto_awesome_outlined),
                    label: const Text('問教練怎麼看'),
                  ),
                ],
                if (reply != null) ...[
                  const SizedBox(height: FutureMintTokens.space3),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: scheme.outlineVariant),
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(FutureMintTokens.space1),
                        topRight: Radius.circular(
                          FutureMintTokens.radiusMedium,
                        ),
                        bottomLeft: Radius.circular(
                          FutureMintTokens.radiusMedium,
                        ),
                        bottomRight: Radius.circular(
                          FutureMintTokens.radiusMedium,
                        ),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(FutureMintTokens.space4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            reply!.answer,
                            style: theme.textTheme.bodyMedium,
                          ),
                          const SizedBox(height: FutureMintTokens.space2),
                          Text(
                            '重點：${reply!.takeaway}',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}
