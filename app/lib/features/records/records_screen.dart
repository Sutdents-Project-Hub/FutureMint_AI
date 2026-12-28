import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../design/soft_components.dart';
import '../../design/tokens.dart';
import '../../shared/app_page.dart';
import '../../shared/async_panel.dart';
import '../../shared/category_style.dart';
import '../../shared/date_text.dart';
import '../../shared/money_text.dart';
import '../../state/app_controller.dart';
import '../capture/draft_editor.dart';
import 'analysis_widgets.dart';

enum _RecordsTab { list, analysis }

const _weekdays = ['週一', '週二', '週三', '週四', '週五', '週六', '週日'];

/// Day heading for a group of records: 今天, 昨天, or `12/24 週四`.
/// Both values are compared as Taipei calendar days.
String recordDayLabel(DateTime occurredAt, DateTime now) {
  final day = dateOnly(toTaipeiTime(occurredAt));
  final today = dateOnly(toTaipeiTime(now));
  final difference = DateTime.utc(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime.utc(day.year, day.month, day.day)).inDays;
  if (difference == 0) return '今天';
  if (difference == 1) return '昨天';
  final weekday = _weekdays[toTaipeiTime(occurredAt).weekday - 1];
  final prefix = day.year == today.year ? '' : '${day.year}/';
  return '$prefix${day.month}/${day.day} $weekday';
}

class RecordsScreen extends StatefulWidget {
  const RecordsScreen({super.key});

  @override
  State<RecordsScreen> createState() => _RecordsScreenState();
}

class _RecordsScreenState extends State<RecordsScreen> {
  _RecordsTab tab = _RecordsTab.list;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    if (!controller.initialized) {
      return AppPage.body(
        title: '紀錄',
        root: true,
        body: AsyncPanel(
          busy: controller.busy,
          errorMessage: controller.errorMessage,
          onRetry: controller.initialize,
          child: const SizedBox.shrink(),
        ),
      );
    }
    return AppPage(
      title: '紀錄',
      root: true,
      maxWidth: FutureMintTokens.contentReading,
      onRefresh: controller.refreshWithFeedback,
      children: [
        SegmentedButton<_RecordsTab>(
          key: const Key('records-tabs'),
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: _RecordsTab.list, label: Text('明細')),
            ButtonSegment(value: _RecordsTab.analysis, label: Text('分析')),
          ],
          selected: {tab},
          onSelectionChanged: (value) => setState(() => tab = value.first),
        ),
        const SizedBox(height: FutureMintTokens.cardGap),
        if (tab == _RecordsTab.list)
          ..._list(context, controller)
        else
          _analysis(controller),
      ],
    );
  }

  Widget _analysis(AppController controller) {
    final insights = controller.insights;
    if (insights == null) {
      return const SoftCard(
        borderWidth: 1,
        child: EmptyState(
          title: '還沒有分析',
          message: '多記幾筆，這裡就會出現趨勢。',
          image: 'assets/images/crew_analyze.webp',
        ),
      );
    }
    return CashflowAnalysis(insights: insights);
  }

  List<Widget> _list(BuildContext context, AppController controller) {
    final events = [...controller.visibleEvents]
      ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    final loadingMore = controller.busy || controller.filterBusy;
    final now = DateTime.now();
    final groups = <String, List<MoneyEvent>>{};
    for (final event in events) {
      groups
          .putIfAbsent(recordDayLabel(event.occurredAt, now), () => [])
          .add(event);
    }
    const gap = SizedBox(height: FutureMintTokens.cardGap);
    final summary = controller.dashboard;
    return [
      if (!controller.canWrite) ...[
        const NoticeCard(
          tone: NoticeTone.warning,
          title: '目前是唯讀模式',
          message: '可以查看與刪除紀錄，不能新增或修改。',
        ),
        gap,
      ],
      if (summary != null) ...[_MonthSummary(summary: summary), gap],
      _FilterChips(
        selected: controller.eventFilter,
        onChanged: controller.setEventFilter,
      ),
      gap,
      if (controller.events.isEmpty)
        SoftCard(
          key: const Key('records-list-surface'),
          borderWidth: 1,
          child: EmptyState(
            image: 'assets/images/crew_analyze.webp',
            title: '還沒有紀錄',
            message: '記下第一筆，這裡就會開始整理。',
            actionLabel: controller.canWrite ? '記一筆' : null,
            onAction: () => context.go('/capture'),
          ),
        )
      else if (events.isEmpty)
        SoftCard(
          key: const Key('records-list-surface'),
          borderWidth: 1,
          child: EmptyState(
            // Never claim "none" while older pages are still unread.
            title: controller.filterBusy
                ? '正在找這個分類的紀錄…'
                : controller.hasMoreEvents
                ? '還沒找完這個分類'
                : '這個分類還沒有紀錄',
          ),
        )
      else
        Column(
          key: const Key('records-list-surface'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final entry in groups.entries.indexed) ...[
              if (entry.$1 > 0)
                const SizedBox(height: FutureMintTokens.sectionGap),
              GroupedList(
                title: entry.$2.key,
                dividerIndent:
                    FutureMintTokens.space4 + 44 + FutureMintTokens.space3,
                children: [
                  for (final event in entry.$2.value) _RecordRow(event: event),
                ],
              ),
            ],
          ],
        ),
      if (controller.hasMoreEvents) ...[
        gap,
        TextButton(
          key: const Key('load-more-records'),
          onPressed: loadingMore ? null : controller.loadMoreEvents,
          child: Text(loadingMore ? '載入中…' : '載入更多紀錄'),
        ),
      ],
    ];
  }
}

class _MonthSummary extends StatelessWidget {
  const _MonthSummary({required this.summary});
  final DashboardSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final spent = summary.expenseMinor + summary.subscriptionMinor;
    final balance = summary.incomeMinor - spent;
    Widget cell(String label, int amount, {bool showPlus = false}) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.bodySmall?.copyWith(color: muted)),
        MoneyText(
          amount,
          showPlus: showPlus,
          style: theme.textTheme.titleMedium?.copyWith(
            color: amount > 0 && showPlus
                ? FutureMintTokens.positiveInk(context)
                : null,
          ),
        ),
      ],
    );
    final stacked = FutureMintTokens.largeText(context);
    return SoftCard(
      key: const Key('records-month-summary'),
      borderWidth: 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '本月支出',
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
          const SizedBox(height: FutureMintTokens.space1),
          MoneyText(spent, style: theme.textTheme.headlineMedium),
          const SizedBox(height: FutureMintTokens.space3),
          const Divider(),
          const SizedBox(height: FutureMintTokens.space3),
          if (stacked) ...[
            cell('收入', summary.incomeMinor),
            const SizedBox(height: FutureMintTokens.space2),
            cell('結餘', balance, showPlus: true),
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: cell('收入', summary.incomeMinor)),
                Expanded(child: cell('結餘', balance, showPlus: true)),
              ],
            ),
        ],
      ),
    );
  }
}

/// One row of filters. It starts on the content gutter and scrolls to the
/// screen edges instead of wrapping onto a second line.
class _FilterChips extends StatelessWidget {
  const _FilterChips({required this.selected, required this.onChanged});
  final MoneyEventType? selected;
  final ValueChanged<MoneyEventType?> onChanged;

  @override
  Widget build(BuildContext context) {
    final gutter = FutureMintTokens.pageGutter(context);
    return LayoutBuilder(
      builder: (context, constraints) => SizedBox(
        height: 48,
        child: OverflowBox(
          minWidth: constraints.maxWidth + gutter * 2,
          maxWidth: constraints.maxWidth + gutter * 2,
          child: SingleChildScrollView(
            key: const Key('records-filter-chips'),
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: gutter),
            child: Row(
              children: [
                for (final entry in const [
                  (null, '全部'),
                  (MoneyEventType.expense, '支出'),
                  (MoneyEventType.income, '收入'),
                  (MoneyEventType.subscription, '訂閱'),
                ]) ...[
                  ChoiceChip(
                    showCheckmark: true,
                    label: Text(entry.$2),
                    selected: selected == entry.$1,
                    onSelected: (_) => onChanged(entry.$1),
                  ),
                  const SizedBox(width: FutureMintTokens.space2),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RecordRow extends StatelessWidget {
  const _RecordRow({required this.event});
  final MoneyEvent event;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final canEdit = controller.canWrite;
    // The whole row opens the record: the editor, or when the account is read
    // only, the one thing still allowed there, deleting it.
    return Semantics(
      button: true,
      hint: canEdit ? '開啟編輯' : '開啟刪除選項',
      child: InkWell(
        onTap: () => canEdit
            ? _showEditEventSheet(context, event)
            : _showDeleteOnlySheet(context, event),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: FutureMintTokens.space4,
              vertical: FutureMintTokens.space3,
            ),
            child: _RecordSummary(event: event),
          ),
        ),
      ),
    );
  }
}

/// Icon, name, details and amount of one record. With large text the amount
/// moves under the name so neither is squeezed.
class _RecordSummary extends StatelessWidget {
  const _RecordSummary({required this.event});
  final MoneyEvent event;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final income = event.type == MoneyEventType.income;
    final title = event.merchant ?? categoryLabel(event.category);
    final stacked = FutureMintTokens.largeText(context);
    final meta = [
      categoryLabel(event.category),
      if (event.spendingIntent != null) _intentLabel(event.spendingIntent!),
      if (event.split != null) '${event.split!.participants} 人分帳',
    ].join(' · ');
    final amount = MoneyText(
      income ? event.effectiveAmountMinor : -event.effectiveAmountMinor,
      showPlus: income,
      style: theme.textTheme.titleMedium?.copyWith(
        color: income ? FutureMintTokens.positiveInk(context) : null,
      ),
    );
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          maxLines: stacked ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: FutureMintTokens.space1),
        Text(
          meta,
          maxLines: stacked ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall,
        ),
        if (stacked) ...[
          const SizedBox(height: FutureMintTokens.space1),
          amount,
        ],
      ],
    );
    return Row(
      children: [
        IconTile(
          icon: categoryIcon(event.category),
          color: categoryColor(event.category),
        ),
        const SizedBox(width: FutureMintTokens.space3),
        Expanded(child: copy),
        if (!stacked) ...[
          const SizedBox(width: FutureMintTokens.space3),
          // Very large amounts shrink instead of squeezing the name.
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
      ],
    );
  }
}

CaptureDraft _draftFromEvent(MoneyEvent event) => CaptureDraft(
  draftId: 'edit-${event.id}',
  type: event.type,
  amountMinor: event.amountMinor,
  currency: event.currency,
  category: event.category,
  merchant: event.merchant,
  occurredAt: event.occurredAt,
  recurrence: event.recurrence,
  subscriptionId: event.subscriptionId,
  split: event.split,
  spendingIntent: event.spendingIntent,
  intentReason: event.intentReason,
  confidence: 1,
  missingFields: const [],
  needsConfirmation: true,
  source: event.source ?? CaptureSource.manual,
);

Future<void> _showEditEventSheet(BuildContext context, MoneyEvent event) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => ChangeNotifierProvider.value(
        value: context.read<AppController>(),
        child: _EventEditorSheet(event: event),
      ),
    );

/// The editor scrolls; the save button stays pinned above the keyboard.
class _EventEditorSheet extends StatefulWidget {
  const _EventEditorSheet({required this.event});
  final MoneyEvent event;

  @override
  State<_EventEditorSheet> createState() => _EventEditorSheetState();
}

class _EventEditorSheetState extends State<_EventEditorSheet> {
  final _editorKey = GlobalKey<DraftEditorState>();

  Future<void> _save(AppController controller, CaptureDraft draft) async {
    final saved = await controller.updateMoneyEvent(widget.event.id, draft);
    if (!saved) return;
    HapticFeedback.lightImpact();
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final deleted = await _showDeleteEventDialog(context, widget.event);
    if (deleted && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final gutter = FutureMintTokens.pageGutter(context);
    final surface = Theme.of(context).colorScheme.surface;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: FutureMintTokens.contentNarrow,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: BottomFade(
                  color: surface,
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(horizontal: gutter),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        DraftEditor(
                          key: _editorKey,
                          draft: _draftFromEvent(widget.event),
                          editing: true,
                          framed: false,
                          busy: controller.busy,
                          showSubmitButton: false,
                          onConfirm: (draft) => _save(controller, draft),
                        ),
                        if (controller.errorMessage != null) ...[
                          const SizedBox(height: FutureMintTokens.space3),
                          NoticeCard(
                            tone: NoticeTone.error,
                            title: controller.errorMessage!,
                          ),
                        ],
                        const SizedBox(height: FutureMintTokens.space3),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: _DeleteRecordButton(
                            onPressed: controller.busy ? null : _delete,
                          ),
                        ),
                        const SizedBox(height: FutureMintTokens.space4),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  gutter,
                  FutureMintTokens.space2,
                  gutter,
                  FutureMintTokens.space3,
                ),
                child: SafeArea(
                  top: false,
                  child: FilledButton(
                    key: const Key('record-save'),
                    onPressed: controller.busy
                        ? null
                        : () => _editorKey.currentState?.submit(),
                    child: Text(controller.busy ? '正在儲存…' : '儲存變更'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Red text action that leads to the delete confirmation.
class _DeleteRecordButton extends StatelessWidget {
  const _DeleteRecordButton({required this.onPressed});
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => InlineLink(
    key: const Key('record-delete'),
    onPressed: onPressed,
    icon: Icons.delete_outline_rounded,
    label: '刪除這筆紀錄',
    color: FutureMintTokens.dangerInk(context),
  );
}

/// What a read-only account can still do with a record: look at it and delete
/// it.
Future<void> _showDeleteOnlySheet(BuildContext context, MoneyEvent event) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => ChangeNotifierProvider.value(
        value: context.read<AppController>(),
        child: _DeleteOnlySheet(event: event),
      ),
    );

class _DeleteOnlySheet extends StatelessWidget {
  const _DeleteOnlySheet({required this.event});
  final MoneyEvent event;

  @override
  Widget build(BuildContext context) {
    final busy = context.select<AppController, bool>((c) => c.busy);
    final gutter = FutureMintTokens.pageGutter(context);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          gutter,
          0,
          gutter,
          FutureMintTokens.space4,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _RecordSummary(event: event),
            const SizedBox(height: FutureMintTokens.space3),
            Text(
              '目前是唯讀模式，不能修改這筆紀錄，但仍可以刪除。',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: FutureMintTokens.space3),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: _DeleteRecordButton(
                onPressed: busy
                    ? null
                    : () async {
                        final deleted = await _showDeleteEventDialog(
                          context,
                          event,
                        );
                        if (deleted && context.mounted) Navigator.pop(context);
                      },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<bool> _showDeleteEventDialog(
  BuildContext context,
  MoneyEvent event,
) async {
  final controller = context.read<AppController>();
  var deleting = false;
  var removed = false;
  String? error;
  await showDialog<void>(
    context: context,
    // The delete cannot be taken back once sent, so the dialog stays until it
    // is known how it ended; otherwise the sheet behind would still offer to
    // edit a record that is gone.
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => PopScope(
        canPop: !deleting,
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => AlertDialog(
            scrollable: true,
            title: const Text('刪除這筆紀錄？'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '確定刪除「${event.merchant ?? categoryLabel(event.category)}」${formatTwd(event.effectiveAmountMinor)}？此動作無法復原，預算與分析會重新整理。',
                ),
                if (error != null) ...[
                  const SizedBox(height: FutureMintTokens.space3),
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: deleting ? null : () => Navigator.pop(dialogContext),
                child: const Text('取消'),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                  foregroundColor: Theme.of(context).colorScheme.onError,
                ),
                onPressed: deleting || controller.busy
                    ? null
                    : () async {
                        setDialogState(() {
                          deleting = true;
                          error = null;
                        });
                        final deleted = await controller.deleteMoneyEvent(
                          event.id,
                        );
                        if (!context.mounted) return;
                        if (deleted) {
                          removed = true;
                          Navigator.of(dialogContext).pop();
                          return;
                        }
                        setDialogState(() {
                          deleting = false;
                          error = controller.errorMessage;
                        });
                      },
                icon: deleting
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.delete_outline),
                label: Text(deleting ? '正在刪除…' : '確認刪除'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  return removed;
}

String _intentLabel(SpendingIntent intent) => switch (intent) {
  SpendingIntent.need => '需要',
  SpendingIntent.want => '想要',
  SpendingIntent.uncertain => '不確定',
};
