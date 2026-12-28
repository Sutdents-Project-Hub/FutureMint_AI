import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/ai_notice_prefs.dart';
import '../../app/app_shell.dart';
import '../../core/launch_models.dart';
import '../../core/models.dart';
import '../../design/soft_components.dart';
import '../../design/tokens.dart';
import '../../shared/app_page.dart';
import '../../shared/async_panel.dart';
import '../../shared/category_style.dart';
import '../../shared/date_text.dart';
import '../../shared/money_text.dart';
import '../../shared/status_notices.dart';
import '../../state/app_controller.dart';
import '../../shared/text_wrap.dart';
import '../settings/settings_sheet.dart';
import 'widgets/ai_gift_sheet.dart';
import 'widgets/budget_hero.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _scheduledGiftCheck = false;
  Listenable? _navigation;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Settings can finish loading on another tab. Check again on return.
    final navigation = GoRouter.maybeOf(context)?.routerDelegate;
    if (identical(navigation, _navigation)) return;
    _navigation?.removeListener(_scheduleGiftCheck);
    _navigation = navigation?..addListener(_scheduleGiftCheck);
  }

  @override
  void dispose() {
    _navigation?.removeListener(_scheduleGiftCheck);
    super.dispose();
  }

  void _scheduleGiftCheck() {
    if (!mounted ||
        _scheduledGiftCheck ||
        !context.read<AppController>().canConsiderGiftNotice) {
      return;
    }
    _scheduledGiftCheck = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybePresentGiftNotice();
    });
  }

  bool _isHomeTopRoute(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router != null &&
        router.routerDelegate.currentConfiguration.uri.path != '/') {
      return false;
    }
    // Dialogs open on the root navigator, above the one that holds this tab.
    BuildContext? at = context;
    while (at != null) {
      final route = ModalRoute.of(at);
      if (route != null && !route.isCurrent) return false;
      at = route?.navigator?.context;
    }
    return true;
  }

  Future<void> _maybePresentGiftNotice() async {
    _scheduledGiftCheck = false;
    if (!mounted) return;
    final controller = context.read<AppController>();
    final owner = controller.noticeAccountId;
    final gift = controller.aiSettings?.gift;
    if (!controller.canConsiderGiftNotice ||
        owner == null ||
        gift == null ||
        !_isHomeTopRoute(context)) {
      return;
    }
    controller.setPresentingGiftNotice(true);
    var presented = false;
    try {
      final seen = await AiNoticePrefs.hasSeenGiftNotice(owner);
      if (seen) {
        controller.markGiftNoticeHandledInMemory();
        return;
      }
      if (!mounted ||
          controller.isDisposed ||
          controller.noticeAccountId != owner ||
          !controller.canWrite ||
          controller.aiSettings?.giftUsable != true ||
          !_isHomeTopRoute(context)) {
        return;
      }
      presented = true;
      controller.markGiftNoticeHandledInMemory();
      await AiNoticePrefs.markGiftNoticeSeen(owner);
      if (!mounted) return;
      final openDisclosure = await showAiGiftNotice(
        context,
        controller: controller,
        gift: gift,
      );
      await AiNoticePrefs.markGiftNoticeSeen(owner);
      if (openDisclosure == true &&
          mounted &&
          !controller.isDisposed &&
          controller.noticeAccountId == owner &&
          controller.aiSettings?.giftUsable == true &&
          _isHomeTopRoute(context)) {
        await showAiConsentDisclosure(context);
      }
    } catch (_) {
      if (presented) controller.markGiftNoticeHandledInMemory();
    } finally {
      if (!controller.isDisposed) {
        controller.setPresentingGiftNotice(false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final summary = controller.dashboard;
    final profile = controller.profile;
    _scheduleGiftCheck();
    if (summary == null || profile == null) {
      return AppPage.body(
        title: '首頁',
        root: true,
        titleWidget: const BrandMark(),
        body: AsyncPanel(
          busy: controller.busy && !controller.initialized,
          errorMessage: controller.initialized ? null : controller.errorMessage,
          onRetry: controller.initialize,
          child: const SizedBox.shrink(),
        ),
      );
    }

    final budget = BudgetHero(summary: summary);
    final coach = _CoachInsight(
      summary: summary,
      notices: controller.insights?.notices ?? const [],
    );
    final goal = _GoalCard(profile: profile, summary: summary);
    final recent = _RecentCard(events: summary.recentEvents);
    final subscriptions = _SubscriptionCard(
      subscriptions: controller.subscriptions,
    );
    const gap = SizedBox(height: FutureMintTokens.cardGap);
    const section = SizedBox(height: FutureMintTokens.sectionGap);
    // The shortcut row pads itself by space2 above and below, so the visible
    // distance to its neighbours is still one sectionGap.
    const aroundShortcuts = SizedBox(
      height: FutureMintTokens.sectionGap - FutureMintTokens.space2,
    );

    return AppPage(
      title: '首頁',
      root: true,
      titleWidget: const BrandMark(),
      onRefresh: controller.reload,
      children: [
        if (controller.mode == AppMode.guest) ...[const GuestNotice(), gap],
        if (AiConsentNotice.shouldShow(controller)) ...[
          const AiConsentNotice(),
          gap,
        ],
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth <
                FutureMintTokens.dashboardBentoWidth -
                    FutureMintTokens.space6 * 2) {
              return Column(
                key: const Key('dashboard-compact-layout'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  budget,
                  aroundShortcuts,
                  const _Shortcuts(),
                  aroundShortcuts,
                  coach,
                  section,
                  goal,
                  section,
                  recent,
                  section,
                  subscriptions,
                ],
              );
            }
            return Row(
              key: const Key('dashboard-bento-layout'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 7,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      budget,
                      aroundShortcuts,
                      const _Shortcuts(),
                      aroundShortcuts,
                      recent,
                    ],
                  ),
                ),
                const SizedBox(width: FutureMintTokens.space5),
                Expanded(
                  flex: 4,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [coach, section, goal, section, subscriptions],
                  ),
                ),
              ],
            );
          },
        ),
        section,
        Text(
          '不連接銀行或付款，所有金額都由你自己記錄。',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

/// Four equal shortcuts to the places the tab bar does not show.
class _Shortcuts extends StatelessWidget {
  const _Shortcuts();

  @override
  Widget build(BuildContext context) {
    final items = [
      (
        Icons.edit_rounded,
        '手動記帳',
        FutureMintTokens.mint,
        () => context.go('/capture'),
      ),
      (
        Icons.autorenew_rounded,
        '訂閱',
        categoryColor(MoneyCategory.subscription),
        () => context.push('/subscriptions'),
      ),
      (
        Icons.candlestick_chart_rounded,
        '投資練習',
        categoryColor(MoneyCategory.income),
        () => context.push('/future-seed/investment-lab'),
      ),
      (
        Icons.lightbulb_outline_rounded,
        '提醒',
        categoryColor(MoneyCategory.food),
        () => context.push('/notifications'),
      ),
    ];
    Widget row(
      Iterable<(IconData, String, Color, VoidCallback)> entries,
    ) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (icon, label, color, onTap) in entries)
          Expanded(
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(FutureMintTokens.radiusSmall),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: FutureMintTokens.space2,
                ),
                child: Column(
                  children: [
                    IconTile(icon: icon, color: color, size: 48),
                    const SizedBox(height: FutureMintTokens.space2),
                    Text(
                      label,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
    // Two by two keeps four-character labels on one line at large text.
    return FutureMintTokens.largeText(context)
        ? Column(children: [row(items.take(2)), row(items.skip(2))])
        : row(items);
  }
}

class _CoachInsight extends StatelessWidget {
  const _CoachInsight({required this.summary, required this.notices});
  final DashboardSummary summary;
  final List<InsightNotice> notices;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final notice = notices.firstOrNull;
    final title =
        notice?.title ??
        (summary.availableMinor >= 0 ? '這個月的步調很穩' : '這個月先放慢一點');
    final message =
        notice?.message ??
        (summary.availableMinor >= 0
            ? '還有 ${formatTwd(summary.availableMinor)} 可以安排，先留給真正需要的。'
            : '已超出 ${formatTwd(-summary.availableMinor)}，挑一筆可以延後的支出就好。');
    return SectionCard(
      title: '教練提醒',
      actionLabel: notices.length > 1 ? '全部 ${notices.length} 則' : null,
      onAction: notices.isEmpty ? null : () => context.push('/notifications'),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(noOrphan(title), style: theme.textTheme.titleMedium),
                const SizedBox(height: FutureMintTokens.space1),
                Text(
                  noOrphan(message),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (!FutureMintTokens.largeText(context)) ...[
            const SizedBox(width: FutureMintTokens.space3),
            Image.asset(
              'assets/images/mascot_orange.webp',
              width: 80,
              height: 80,
              excludeFromSemantics: true,
            ),
          ],
        ],
      ),
    );
  }
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({required this.profile, required this.summary});
  final UserProfile profile;
  final DashboardSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final percent = (summary.goalProgress * 100).round();
    final date = profile.goalDate;
    return SectionCard(
      title: '成長目標',
      trailing: Text(
        '$percent%',
        style: theme.textTheme.titleLarge?.copyWith(
          color: FutureMintTokens.brandInk(context),
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(profile.goalName, style: theme.textTheme.titleMedium),
          const SizedBox(height: FutureMintTokens.space3),
          LinearProgressIndicator(
            value: summary.goalProgress.clamp(0, 1),
            minHeight: 10,
            borderRadius: BorderRadius.circular(5),
            semanticsLabel: '目標進度',
          ),
          const SizedBox(height: FutureMintTokens.space3),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: FutureMintTokens.space4,
            children: [
              Text(
                summary.goalRemainingMinor > 0
                    ? '還差 ${formatTwd(summary.goalRemainingMinor)}'
                    : '目標已達成',
                style: theme.textTheme.bodySmall,
              ),
              Text('${formatDay(date)} 前', style: theme.textTheme.bodySmall),
            ],
          ),
        ],
      ),
    );
  }
}

class _RecentCard extends StatelessWidget {
  const _RecentCard({required this.events});
  final List<MoneyEvent> events;

  @override
  Widget build(BuildContext context) => SectionCard(
    title: '近期紀錄',
    flushBody: events.isNotEmpty,
    actionLabel: events.isEmpty ? null : '查看全部',
    onAction: events.isEmpty ? null : () => context.go('/records'),
    child: events.isEmpty
        ? EmptyState(
            title: '還沒有紀錄',
            message: '記下第一筆，這裡就會開始整理。',
            actionLabel: '記一筆',
            onAction: () => context.go('/capture'),
          )
        : Column(
            children: [
              for (final event in events.take(4))
                _RecentEventTile(event: event),
            ],
          ),
  );
}

class _RecentEventTile extends StatelessWidget {
  const _RecentEventTile({required this.event});
  final MoneyEvent event;

  @override
  Widget build(BuildContext context) {
    final income = event.type == MoneyEventType.income;
    final amount = MoneyText(
      income ? event.effectiveAmountMinor : -event.effectiveAmountMinor,
      showPlus: true,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        color: income
            ? FutureMintTokens.positiveInk(context)
            : Theme.of(context).colorScheme.onSurface,
      ),
    );
    final date = Text(formatTaipeiDateTime(event.occurredAt));
    // Large text needs the full row width for the name.
    final stacked = FutureMintTokens.largeText(context);
    return ListTile(
      leading: IconTile(
        icon: categoryIcon(event.category),
        color: categoryColor(event.category),
      ),
      title: Text(
        event.merchant ?? categoryLabel(event.category),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                date,
                FittedBox(fit: BoxFit.scaleDown, child: amount),
              ],
            )
          : date,
      trailing: stacked ? null : amount,
    );
  }
}

class _SubscriptionCard extends StatelessWidget {
  const _SubscriptionCard({required this.subscriptions});
  final SubscriptionCollection subscriptions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = subscriptions.items.where((item) => item.active).toList()
      ..sort((a, b) => a.nextBillingDate.compareTo(b.nextBillingDate));
    return SectionCard(
      title: '固定訂閱',
      flushBody: active.isNotEmpty,
      actionLabel: '管理',
      onAction: () => context.push('/subscriptions'),
      child: active.isEmpty
          ? Text(
              '還沒有追蹤中的訂閱，加入後會算出每月支出。',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // The next two to renew, each with its own price.
                for (final item in active.take(2))
                  _SubscriptionTile(item: item),
                const Divider(
                  indent: FutureMintTokens.space4,
                  endIndent: FutureMintTokens.space4,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    FutureMintTokens.space4,
                    FutureMintTokens.space3,
                    FutureMintTokens.space4,
                    FutureMintTokens.space2,
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: FutureMintTokens.space3,
                    children: [
                      Text(
                        '共 ${active.length} 項，每月合計',
                        style: theme.textTheme.bodySmall,
                      ),
                      MoneyText(
                        subscriptions.monthlyCommitmentMinor,
                        style: theme.textTheme.titleMedium,
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class _SubscriptionTile extends StatelessWidget {
  const _SubscriptionTile({required this.item});
  final ActiveSubscription item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stacked = FutureMintTokens.largeText(context);
    final date = Text(
      '${item.nextBillingDate.month}/${item.nextBillingDate.day} 續訂',
    );
    final cycle = Text(
      item.billingCycle == BillingCycle.yearly ? '每年' : '每月',
      style: theme.textTheme.bodySmall,
    );
    final amount = MoneyText(
      item.amountMinor,
      style: theme.textTheme.titleMedium,
    );
    return ListTile(
      leading: IconTile(
        icon: Icons.autorenew_rounded,
        color: categoryColor(MoneyCategory.subscription),
      ),
      title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                date,
                FittedBox(fit: BoxFit.scaleDown, child: amount),
                cycle,
              ],
            )
          : date,
      trailing: stacked
          ? null
          : ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * .4,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  FittedBox(fit: BoxFit.scaleDown, child: amount),
                  cycle,
                ],
              ),
            ),
    );
  }
}
