import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/launch_models.dart' hide dateOnly;
import '../../core/models.dart';
import '../../design/soft_components.dart';
import '../../design/tokens.dart';
import '../../shared/amount_input.dart';
import '../../shared/app_page.dart';
import '../../shared/category_style.dart';
import '../../shared/date_text.dart' show daysUntil;
import '../../shared/money_text.dart';
import '../../state/app_controller.dart';
import 'plan_calculator.dart';
import 'subscription_editor.dart';

class SubscriptionCoachScreen extends StatelessWidget {
  const SubscriptionCoachScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final collection = controller.subscriptions;
    final active = collection.items.where((item) => item.active).toList()
      ..sort((a, b) => a.nextBillingDate.compareTo(b.nextBillingDate));
    final candidates = collection.legacyCandidates;
    const gap = SizedBox(height: FutureMintTokens.cardGap);
    const section = SizedBox(height: FutureMintTokens.sectionGap);
    final canAdd = controller.canWrite;

    return AppPage(
      title: '訂閱',
      maxWidth: FutureMintTokens.contentReading,
      bottomAction: canAdd
          ? FilledButton(
              key: const Key('add-subscription'),
              onPressed: controller.busy
                  ? null
                  : () => showSubscriptionEditor(context, controller),
              child: const Text('新增訂閱'),
            )
          : null,
      children: [
        if (!canAdd) ...[
          const NoticeCard(
            tone: NoticeTone.warning,
            title: '目前是唯讀模式',
            message: '可以查看並停止追蹤，不能新增或修改。',
          ),
          gap,
        ],
        if (controller.hasPendingSubscription) ...[
          NoticeCard(
            tone: NoticeTone.warning,
            title: '上一筆訂閱還沒確認',
            message: '重試會使用原資料，不會重複建立。',
            actionLabel: '重試',
            onAction: controller.busy
                ? null
                : controller.retryPendingSubscription,
          ),
          gap,
        ],
        if (active.isEmpty)
          const EmptyState(
            key: Key('subscription-empty'),
            image: 'assets/images/crew_remind.webp',
            title: '還沒有追蹤中的訂閱',
            message: '加入後會算出每月支出，續訂前提醒你。',
          )
        else ...[
          _SummaryCard(active: active),
          gap,
          GroupedList(
            title: '追蹤中',
            dividerIndent:
                FutureMintTokens.space4 + 44 + FutureMintTokens.space3,
            children: [
              for (final item in active)
                _SubscriptionRow(item: item, controller: controller),
            ],
          ),
        ],
        if (candidates.isNotEmpty) ...[
          if (active.isNotEmpty) gap,
          GroupedList(
            title: '從紀錄發現',
            footer: '這些付款看起來像訂閱。加入後會追蹤續訂，歷史付款會保留。',
            dividerIndent:
                FutureMintTokens.space4 + 44 + FutureMintTokens.space3,
            children: [
              for (final payment in candidates)
                _CandidateRow(payment: payment, controller: controller),
            ],
          ),
        ],
        if (controller.reminders?.supported == true) ...[
          section,
          _ReminderCard(controller: controller),
        ],
        if (active.isNotEmpty) ...[
          section,
          _PlanTrialCard(subscriptions: active),
        ],
      ],
    );
  }
}

String _cycleLabel(BillingCycle cycle) =>
    cycle == BillingCycle.yearly ? '每年' : '每月';

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.active});
  final List<ActiveSubscription> active;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final monthly = active.fold<int>(
      0,
      (sum, item) => sum + item.monthlyCommitmentMinor,
    );
    final yearly = active.fold<int>(
      0,
      (sum, item) => sum + yearlyCostMinor(item.amountMinor, item.billingCycle),
    );
    Widget cell(String label, Widget value) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.bodySmall?.copyWith(color: muted)),
        value,
      ],
    );
    final yearlyCell = cell(
      '一年約',
      MoneyText(yearly, style: theme.textTheme.titleMedium),
    );
    final countCell = cell(
      '追蹤中',
      Text('${active.length} 項', style: theme.textTheme.titleMedium),
    );
    final stacked = FutureMintTokens.largeText(context);
    return SoftCard(
      key: const Key('subscription-summary'),
      borderWidth: 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: cell(
                  '每月固定支出',
                  MoneyText(monthly, style: theme.textTheme.headlineMedium),
                ),
              ),
              if (!stacked) ...[
                const SizedBox(width: FutureMintTokens.space3),
                Image.asset(
                  'assets/images/crew_remind.webp',
                  width: 72,
                  height: 72,
                  excludeFromSemantics: true,
                ),
              ],
            ],
          ),
          const SizedBox(height: FutureMintTokens.space3),
          const Divider(),
          const SizedBox(height: FutureMintTokens.space3),
          if (stacked) ...[
            yearlyCell,
            const SizedBox(height: FutureMintTokens.space2),
            countCell,
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: yearlyCell),
                Expanded(child: countCell),
              ],
            ),
        ],
      ),
    );
  }
}

enum _SubscriptionAction { edit, stop }

class _SubscriptionRow extends StatelessWidget {
  const _SubscriptionRow({required this.item, required this.controller});
  final ActiveSubscription item;
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final next = item.nextBillingDate;
    final days = daysUntil(next, DateTime.now());
    final dayText = days < 0
        ? '已過 ${-days} 天'
        : days == 0
        ? '今天'
        : '還有 $days 天';
    // On the smallest phones the name needs the full row, like large text.
    final stacked =
        FutureMintTokens.largeText(context) ||
        MediaQuery.sizeOf(context).width < 360;
    final canEdit = controller.canWrite && !controller.busy;
    final amount = Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        MoneyText(item.amountMinor, style: theme.textTheme.titleMedium),
        Text(dayText, style: theme.textTheme.bodySmall),
      ],
    );
    return InkWell(
      onTap: canEdit
          ? () =>
                showSubscriptionEditor(context, controller, subscription: item)
          : null,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            FutureMintTokens.space4,
            FutureMintTokens.space2,
            FutureMintTokens.space1,
            FutureMintTokens.space2,
          ),
          child: Row(
            children: [
              IconTile(
                icon: Icons.autorenew_rounded,
                color: categoryColor(MoneyCategory.subscription),
              ),
              const SizedBox(width: FutureMintTokens.space3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.name,
                      maxLines: stacked ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                    Text(
                      '${_cycleLabel(item.billingCycle)} · ${next.month}/${next.day} 續訂',
                      style: theme.textTheme.bodySmall,
                    ),
                    if (stacked) amount,
                  ],
                ),
              ),
              if (!stacked) ...[
                const SizedBox(width: FutureMintTokens.space2),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * .36,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: amount,
                  ),
                ),
              ],
              PopupMenuButton<_SubscriptionAction>(
                tooltip: '訂閱操作：${item.name}',
                // The app's own surface and corners, with no heavy outline.
                color: FutureMintTokens.isDark(context)
                    ? FutureMintTokens.darkSurfaceRaised
                    : FutureMintTokens.paper,
                surfaceTintColor: Colors.transparent,
                elevation: 3,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(
                    FutureMintTokens.radiusControl,
                  ),
                  side: BorderSide(color: theme.colorScheme.outlineVariant),
                ),
                icon: const Icon(Icons.more_vert_rounded),
                enabled: !controller.busy,
                onSelected: (action) => switch (action) {
                  _SubscriptionAction.edit => showSubscriptionEditor(
                    context,
                    controller,
                    subscription: item,
                  ),
                  _SubscriptionAction.stop => _confirmStop(
                    context,
                    controller,
                    item,
                  ),
                },
                itemBuilder: (context) => [
                  if (controller.canWrite)
                    const PopupMenuItem(
                      value: _SubscriptionAction.edit,
                      child: ListTile(
                        leading: Icon(Icons.edit_outlined),
                        title: Text('編輯'),
                      ),
                    ),
                  const PopupMenuItem(
                    value: _SubscriptionAction.stop,
                    child: ListTile(
                      leading: Icon(Icons.pause_circle_outline),
                      title: Text('停止追蹤'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _confirmStop(
  BuildContext context,
  AppController controller,
  ActiveSubscription item,
) async {
  final confirm = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      scrollable: true,
      title: Text('停止追蹤「${item.name}」？'),
      content: const Text('既有付款會保留，之後不再提醒，也不計入每月固定支出。這不會取消你在服務商那邊的訂閱。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialog, true),
          child: const Text('停止追蹤'),
        ),
      ],
    ),
  );
  if (confirm == true) await controller.deactivateSubscription(item.id);
}

class _CandidateRow extends StatelessWidget {
  const _CandidateRow({required this.payment, required this.controller});
  final MoneyEvent payment;
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = payment.merchant ?? '未命名訂閱付款';
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 64),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          FutureMintTokens.space4,
          FutureMintTokens.space2,
          FutureMintTokens.space2,
          FutureMintTokens.space2,
        ),
        child: Row(
          children: [
            IconTile(
              icon: Icons.history_rounded,
              color: categoryColor(MoneyCategory.other),
            ),
            const SizedBox(width: FutureMintTokens.space3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                  Text(
                    '已付 ${formatTwd(payment.effectiveAmountMinor)}',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: controller.busy || !controller.canWrite
                  ? null
                  : () => showSubscriptionEditor(
                      context,
                      controller,
                      legacy: payment,
                    ),
              child: const Text('加入追蹤'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReminderCard extends StatelessWidget {
  const _ReminderCard({required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final reminders = controller.reminders!;
    final theme = Theme.of(context);
    return SectionCard(
      title: '續訂提醒',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            key: const Key('subscription-reminder-toggle'),
            contentPadding: EdgeInsets.zero,
            title: const Text('續訂前一天通知我'),
            subtitle: const Text('早上 9:00（台灣時間）通知，內容不含名稱或金額。實際送達受系統設定與省電限制影響。'),
            value: reminders.enabled,
            onChanged: controller.busy ? null : controller.setRemindersEnabled,
          ),
          if (reminders.permission == 'denied') ...[
            const SizedBox(height: FutureMintTokens.space2),
            Column(
              key: const Key('subscription-reminder-permission'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '通知權限已關閉。請在系統設定允許 FutureMint AI 通知，回到 App 後再開啟提醒；App 內仍看得到提醒。',
                  style: theme.textTheme.bodySmall,
                ),
                InlineLink(
                  key: const Key('subscription-reminder-settings'),
                  onPressed: controller.busy
                      ? null
                      : controller.openReminderSettings,
                  icon: Icons.settings_outlined,
                  label: '開啟通知設定',
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Typed-in plan trial. Nothing here calls the API or names a real plan: the
/// user supplies the price, and integer math shows the difference.
class _PlanTrialCard extends StatefulWidget {
  const _PlanTrialCard({required this.subscriptions});
  final List<ActiveSubscription> subscriptions;

  @override
  State<_PlanTrialCard> createState() => _PlanTrialCardState();
}

class _PlanTrialCardState extends State<_PlanTrialCard> {
  final _price = TextEditingController();
  String? _selectedId;
  BillingCycle _cycle = BillingCycle.monthly;
  int _people = 1;

  @override
  void initState() {
    super.initState();
    _price.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _price.dispose();
    super.dispose();
  }

  /// The card is only shown with at least one subscription.
  ActiveSubscription get _current {
    for (final item in widget.subscriptions) {
      if (item.id == _selectedId) return item;
    }
    return widget.subscriptions.first;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = _current;
    final text = _price.text.trim();
    final price = parseTwd(text);
    final comparison = price == null
        ? null
        : comparePlan(
            currentAmountMinor: current.amountMinor,
            currentCycle: current.billingCycle,
            newPriceMinor: price,
            newCycle: _cycle,
            people: _people,
          );
    return SectionCard(
      key: const Key('plan-trial'),
      title: '換方案試算',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.subscriptions.length == 1)
            // Nothing to choose: show which subscription is being compared.
            Column(
              key: ValueKey('plan-subscription-${current.id}'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '要比較的訂閱',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: FutureMintTokens.space1),
                Text(
                  '${current.name} · ${formatTwd(current.amountMinor)}／${_cycleLabel(current.billingCycle) == '每年' ? '年' : '月'}',
                  style: theme.textTheme.titleMedium,
                ),
              ],
            )
          else ...[
            // The field's floating label sits on its border, so the title
            // needs a little more room.
            const SizedBox(height: FutureMintTokens.space2),
            DropdownButtonFormField<String>(
              key: ValueKey('plan-subscription-${current.id}'),
              initialValue: current.id,
              isExpanded: true,
              decoration: const InputDecoration(labelText: '要比較的訂閱'),
              items: [
                for (final item in widget.subscriptions)
                  DropdownMenuItem(
                    value: item.id,
                    child: Text(item.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (value) => setState(() => _selectedId = value),
            ),
          ],
          const SizedBox(height: FutureMintTokens.space4),
          TextField(
            key: const Key('plan-price'),
            controller: _price,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: '新方案的價格（元）',
              errorText: text.isNotEmpty && price == null
                  ? '請輸入 0 到 1 億之間的整數。'
                  : null,
            ),
          ),
          const SizedBox(height: FutureMintTokens.space4),
          SegmentedButton<BillingCycle>(
            segments: const [
              ButtonSegment(value: BillingCycle.monthly, label: Text('月繳')),
              ButtonSegment(value: BillingCycle.yearly, label: Text('年繳')),
            ],
            selected: {_cycle},
            onSelectionChanged: (value) => setState(() => _cycle = value.first),
          ),
          const SizedBox(height: FutureMintTokens.space4),
          DropdownButtonFormField<int>(
            key: const Key('plan-people'),
            initialValue: _people,
            decoration: const InputDecoration(labelText: '幾個人分攤'),
            items: [
              for (var n = minPlanPeople; n <= maxPlanPeople; n++)
                DropdownMenuItem(value: n, child: Text('$n 人')),
            ],
            onChanged: (value) => setState(() => _people = value ?? 1),
          ),
          const SizedBox(height: FutureMintTokens.space4),
          if (comparison == null)
            Text(
              '填入新價格，就會算出每月和一年差多少。',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            _TrialResult(current: current, comparison: comparison),
          const SizedBox(height: FutureMintTokens.space3),
          Text(
            '數字都由你輸入，只是試算，不是真實方案、報價或購買建議。',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _TrialResult extends StatelessWidget {
  const _TrialResult({required this.current, required this.comparison});
  final ActiveSubscription current;
  final PlanComparison comparison;

  @override
  Widget build(BuildContext context) {
    final monthly = comparison.monthlyDifferenceMinor;
    final yearly = comparison.yearlyDifferenceMinor;
    final (tone, title, icon) = switch (comparison.verdict) {
      PlanVerdict.cheaper => (
        NoticeTone.success,
        '每月少 ${formatTwd(monthly.abs())}',
        Icons.trending_down_rounded,
      ),
      PlanVerdict.pricier => (
        NoticeTone.warning,
        '每月多 ${formatTwd(monthly.abs())}',
        Icons.trending_up_rounded,
      ),
      PlanVerdict.same => (NoticeTone.info, '費用差不多', Icons.drag_handle_rounded),
    };
    final yearText = switch (comparison.verdict) {
      PlanVerdict.cheaper => '一年少 ${formatTwd(yearly.abs())}',
      PlanVerdict.pricier => '一年多 ${formatTwd(yearly.abs())}',
      PlanVerdict.same => '一年一樣',
    };
    return Semantics(
      liveRegion: true,
      container: true,
      child: Column(
        key: const Key('plan-trial-result'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NoticeCard(
            tone: tone,
            icon: icon,
            title: title,
            message:
                '$yearText。目前每月約 ${formatTwd(comparison.currentMonthlyMinor)}，新方案每月約 ${formatTwd(comparison.newMonthlyMinor)}。',
          ),
        ],
      ),
    );
  }
}
