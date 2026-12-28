import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../../design/soft_components.dart';
import '../../design/tokens.dart';
import '../../shared/amount_input.dart';
import '../../shared/category_style.dart';
import '../../shared/date_text.dart';
import '../../shared/money_text.dart';

/// Editable card for one capture draft or one saved transaction.
///
/// The amount leads, then type and category, then tidy rows for date, name,
/// need/want and (when relevant) subscription cycle. Rarely used split settings
/// live under "更多". The save button either sits inside the card or, when
/// [showSubmitButton] is false, is driven from outside through
/// [DraftEditorState.submit] so a page can pin it above the keyboard.
class DraftEditor extends StatefulWidget {
  const DraftEditor({
    super.key,
    required this.draft,
    required this.busy,
    required this.onConfirm,
    this.onDiscard,
    this.editing = false,
    this.showSubmitButton = true,
    this.unconfirmed = false,
    this.framed = true,
  });

  final CaptureDraft draft;
  final bool busy;
  final ValueChanged<CaptureDraft> onConfirm;

  /// Drops an unsaved draft. Null hides the action.
  final VoidCallback? onDiscard;
  final bool editing;
  final bool showSubmitButton;

  /// The last save got no usable answer. The content is locked, because only
  /// an identical request is safe to repeat.
  final bool unconfirmed;

  /// Draws the editor on its own card. A sheet or dialog that already is a
  /// surface passes false so the content is not framed twice.
  final bool framed;

  @override
  State<DraftEditor> createState() => DraftEditorState();
}

class DraftEditorState extends State<DraftEditor> {
  late final amountController = TextEditingController(
    text: widget.draft.amountMinor?.toString() ?? '',
  );
  late final merchantController = TextEditingController(
    text: widget.draft.merchant ?? '',
  );
  late MoneyEventType eventType = widget.draft.type;
  late MoneyCategory category = _normalizedCategory(
    widget.draft.type,
    widget.draft.category,
  );
  late DateTime occurredAt = widget.draft.occurredAt;
  late BillingCycle billingCycle =
      widget.draft.recurrence?.billingCycle ?? BillingCycle.monthly;
  late DateTime? nextBillingAt = widget.draft.recurrence?.nextBillingAt;
  late SpendingIntent spendingIntent =
      widget.draft.spendingIntent ?? SpendingIntent.uncertain;
  late bool splitEnabled = widget.draft.split != null;

  /// Null when the parsed text asks for a head count the service cannot store.
  late int? participants = _validParticipants(widget.draft.split);
  late bool moreOpen = widget.draft.split != null;
  String? amountError;
  String? participantsError;

  List<MoneyCategory> get availableCategories => switch (eventType) {
    MoneyEventType.income => const [MoneyCategory.income],
    MoneyEventType.subscription => const [MoneyCategory.subscription],
    MoneyEventType.expense =>
      MoneyCategory.values
          .where(
            (item) =>
                item != MoneyCategory.income &&
                item != MoneyCategory.subscription,
          )
          .toList(),
  };

  int? get parsedAmount => parseTwd(amountController.text);

  bool get isManual => widget.draft.source == CaptureSource.manual;
  bool get isAi => widget.draft.source.isAi;

  @override
  void dispose() {
    amountController.dispose();
    merchantController.dispose();
    super.dispose();
  }

  /// Validates and hands the edited draft to [DraftEditor.onConfirm].
  void submit() {
    if (widget.busy) return;
    if (widget.unconfirmed) {
      widget.onConfirm(widget.draft);
      return;
    }
    final amount = parsedAmount;
    if (amount == null || amount <= 0) {
      setState(() => amountError = '請輸入 1 到 1 億之間的整數金額。');
      return;
    }
    final people = participants;
    final split = splitEnabled && eventType != MoneyEventType.income;
    if (split && people == null) {
      setState(() {
        moreOpen = true;
        participantsError = '請選擇 2 到 20 人。';
      });
      return;
    }
    if (split && (amount / people!).round() < 1) {
      setState(() {
        moreOpen = true;
        participantsError = '每人分不到 1 元，請調整金額或人數。';
      });
      return;
    }
    final merchant = merchantController.text.trim();
    widget.onConfirm(
      widget.draft.copyWith(
        amountMinor: amount,
        merchant: merchant.isEmpty ? null : merchant,
        clearMerchant: merchant.isEmpty,
        category: category,
        type: eventType,
        occurredAt: occurredAt,
        recurrence: eventType == MoneyEventType.subscription
            ? RecurrenceDetails(
                billingCycle: billingCycle,
                nextBillingAt: nextBillingAt,
              )
            : null,
        clearRecurrence: eventType != MoneyEventType.subscription,
        split: split
            ? SplitDetails(
                participants: people!,
                userShareMinor: (amount / people).round(),
              )
            : null,
        clearSplit: !split,
        spendingIntent: spendingIntent,
      ),
    );
  }

  Future<void> _pickDate() async {
    final taipei = toTaipeiTime(occurredAt);
    final firstDate = DateTime(2020);
    final lastDate = taipeiToday().add(const Duration(days: 366));
    final selected = await showDatePicker(
      context: context,
      initialDate: clampPickerDate(
        taipei,
        firstDate: firstDate,
        lastDate: lastDate,
      ),
      firstDate: firstDate,
      lastDate: lastDate,
    );
    if (selected == null || !mounted) return;
    final month = selected.month.toString().padLeft(2, '0');
    final day = selected.day.toString().padLeft(2, '0');
    setState(() {
      occurredAt = DateTime.parse(
        '${selected.year}-$month-${day}T12:00:00+08:00',
      );
    });
  }

  Future<void> _pickNextBillingDate() async {
    final current = nextBillingAt == null
        ? nextBillingDay(
            toTaipeiTime(occurredAt),
            yearly: billingCycle == BillingCycle.yearly,
          )
        : toTaipeiTime(nextBillingAt!);
    final firstDate = taipeiToday();
    final lastDate = firstDate.add(const Duration(days: 3660));
    final selected = await showDatePicker(
      context: context,
      initialDate: clampPickerDate(
        current,
        firstDate: firstDate,
        lastDate: lastDate,
      ),
      firstDate: firstDate,
      lastDate: lastDate,
    );
    if (selected == null || !mounted) return;
    final month = selected.month.toString().padLeft(2, '0');
    final day = selected.day.toString().padLeft(2, '0');
    setState(() {
      nextBillingAt = DateTime.parse(
        '${selected.year}-$month-${day}T12:00:00+08:00',
      );
    });
  }

  void _setType(MoneyEventType value) {
    setState(() {
      eventType = value;
      category = switch (value) {
        MoneyEventType.income => MoneyCategory.income,
        MoneyEventType.subscription => MoneyCategory.subscription,
        MoneyEventType.expense =>
          category == MoneyCategory.income ||
                  category == MoneyCategory.subscription
              ? MoneyCategory.other
              : category,
      };
      if (value == MoneyEventType.income) splitEnabled = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final busy = widget.busy || widget.unconfirmed;
    final muted = theme.colorScheme.onSurfaceVariant;
    final showIntent = eventType != MoneyEventType.income;
    final sourceLabel = captureSourceLabel(widget.draft.source);
    final amount = parsedAmount;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: widget.editing
          ? '編輯已保存的交易'
          : isManual
          ? '手動草稿，尚未保存'
          : isAi
          ? 'AI 已整理草稿，尚未保存'
          : '已整理草稿，尚未保存',
      child: _EditorSurface(
        framed: widget.framed,
        title: widget.editing ? '編輯交易' : '確認草稿',
        trailing: widget.editing
            ? null
            : Text(
                sourceLabel,
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.unconfirmed)
              const Padding(
                padding: EdgeInsets.only(bottom: FutureMintTokens.space3),
                child: NoticeCard(
                  key: Key('draft-unconfirmed'),
                  tone: NoticeTone.warning,
                  title: '還不確定有沒有存到',
                  message: '剛才沒有收到回覆。請按「再次確認」，同一筆不會重複記帳。',
                ),
              ),
            if (!widget.editing && !isManual)
              Padding(
                padding: const EdgeInsets.only(bottom: FutureMintTokens.space3),
                child: Text(
                  '解析信心 ${(widget.draft.confidence * 100).round()}%'
                  '${widget.draft.missingFields.isEmpty ? '' : ' · 待補：${widget.draft.missingFields.map(_missingFieldLabel).join('、')}'}',
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                ),
              ),
            TextField(
              key: const Key('draft-amount'),
              controller: amountController,
              enabled: !busy,
              keyboardType: TextInputType.number,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              decoration: InputDecoration(
                labelText: '金額（新台幣）',
                floatingLabelBehavior: FloatingLabelBehavior.always,
                prefixText: 'NT\$ ',
                prefixStyle: theme.textTheme.headlineMedium?.copyWith(
                  color: muted,
                  fontWeight: FontWeight.w700,
                ),
                hintText: '0',
                errorText: amountError,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  vertical: FutureMintTokens.space2,
                ),
              ),
              onChanged: busy
                  ? null
                  : (_) => setState(() => amountError = null),
            ),
            const SizedBox(height: FutureMintTokens.space4),
            _ChoiceGroup<MoneyEventType>(
              label: '交易類型',
              value: eventType,
              enabled: !busy,
              options: [
                for (final item in MoneyEventType.values)
                  (item, _eventTypeLabel(item), _eventTypeIcon(item)),
              ],
              onChanged: _setType,
            ),
            const SizedBox(height: FutureMintTokens.space5),
            _Label('分類', theme),
            Wrap(
              spacing: FutureMintTokens.space2,
              runSpacing: FutureMintTokens.space1,
              children: [
                for (final item in availableCategories)
                  ChoiceChip(
                    key: ValueKey('draft-category-${item.name}'),
                    avatar: Icon(
                      category == item
                          ? Icons.check_circle_rounded
                          : categoryIcon(item),
                      size: 18,
                    ),
                    label: Text(categoryLabel(item)),
                    selected: category == item,
                    onSelected: busy
                        ? null
                        : (_) => setState(() => category = item),
                  ),
              ],
            ),
            const SizedBox(height: FutureMintTokens.space5),
            const Divider(),
            _FieldRow(
              key: const Key('draft-date'),
              icon: Icons.calendar_month_outlined,
              label: '發生日期',
              value: formatTaipeiDateTime(occurredAt, includeYear: true),
              onTap: busy ? null : _pickDate,
            ),
            const Divider(),
            _FieldRow(
              icon: Icons.storefront_outlined,
              label: '項目名稱（可選）',
              field: TextField(
                controller: merchantController,
                enabled: !busy,
                textAlign: TextAlign.end,
                decoration: _plainDecoration('例如：珍奶'),
              ),
            ),
            if (eventType == MoneyEventType.subscription) ...[
              const Divider(),
              _FieldRow(
                icon: Icons.autorenew_rounded,
                label: '計費週期',
                field: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: SegmentedButton<BillingCycle>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: BillingCycle.monthly,
                        label: Text('月繳'),
                      ),
                      ButtonSegment(
                        value: BillingCycle.yearly,
                        label: Text('年繳'),
                      ),
                    ],
                    selected: {billingCycle},
                    onSelectionChanged: busy
                        ? null
                        : (value) => setState(() => billingCycle = value.first),
                  ),
                ),
              ),
              const Divider(),
              _FieldRow(
                icon: Icons.event_repeat_rounded,
                label: '下次扣款日（可選）',
                value: nextBillingAt == null
                    ? '未提供'
                    : formatTaipeiDateTime(nextBillingAt!, includeYear: true),
                trailing: nextBillingAt == null
                    ? null
                    : IconButton(
                        tooltip: '清除下次扣款日',
                        onPressed: busy
                            ? null
                            : () => setState(() => nextBillingAt = null),
                        icon: const Icon(Icons.clear_rounded),
                      ),
                onTap: busy ? null : _pickNextBillingDate,
              ),
            ],
            if (showIntent) ...[
              const Divider(),
              const SizedBox(height: FutureMintTokens.space5),
              _ChoiceGroup<SpendingIntent>(
                label: isAi ? 'AI 需要／想要建議' : '需要／想要分類',
                hint:
                    widget.draft.intentReason ??
                    (isAi ? 'AI 無法確定當時情境，最後由你決定。' : '依照當時的情境選擇，也可以先保留不確定。'),
                value: spendingIntent,
                enabled: !busy,
                options: const [
                  (SpendingIntent.need, '需要', Icons.push_pin_outlined),
                  (SpendingIntent.want, '想要', Icons.favorite_border_rounded),
                  (SpendingIntent.uncertain, '不確定', Icons.help_outline_rounded),
                ],
                onChanged: (value) => setState(() => spendingIntent = value),
              ),
              const SizedBox(height: FutureMintTokens.space3),
              const Divider(),
              InkWell(
                key: const Key('draft-more-toggle'),
                onTap: () => setState(() => moreOpen = !moreOpen),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '更多（分帳）',
                          style: theme.textTheme.labelLarge,
                        ),
                      ),
                      Icon(
                        moreOpen
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        color: muted,
                      ),
                    ],
                  ),
                ),
              ),
              if (moreOpen) ...[
                SwitchListTile(
                  key: const Key('split-toggle'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('這筆需要分帳'),
                  subtitle: const Text('自動算出你要付多少'),
                  value: splitEnabled,
                  onChanged: busy
                      ? null
                      : (value) => setState(() => splitEnabled = value),
                ),
                if (splitEnabled) ...[
                  DropdownButtonFormField<int>(
                    key: const Key('draft-participants'),
                    initialValue: participants,
                    decoration: InputDecoration(
                      labelText: '分帳人數',
                      errorText: participantsError,
                    ),
                    items: [
                      for (var count = 2; count <= 20; count += 1)
                        DropdownMenuItem(value: count, child: Text('$count 人')),
                    ],
                    onChanged: busy
                        ? null
                        : (value) {
                            if (value != null) {
                              setState(() {
                                participants = value;
                                participantsError = null;
                              });
                            }
                          },
                  ),
                  const SizedBox(height: FutureMintTokens.space2),
                  Text(
                    amount == null || amount <= 0 || participants == null
                        ? '填好金額與人數後會顯示你的負擔。'
                        : '你的負擔約為 ${formatTwd((amount / participants!).round())}',
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              ],
            ],
            if (!widget.editing && !widget.unconfirmed)
              Padding(
                padding: const EdgeInsets.only(top: FutureMintTokens.space3),
                child: Text(
                  isAi ? '解析不會自動存檔；這次修正不會自動拿去訓練 AI。' : '按下確認儲存後才會保存。',
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                ),
              ),
            if (widget.onDiscard != null && !widget.unconfirmed)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: InlineLink(
                  key: const Key('draft-discard'),
                  onPressed: busy ? null : widget.onDiscard,
                  icon: Icons.delete_outline_rounded,
                  label: '捨棄這筆',
                ),
              ),
            if (widget.showSubmitButton) ...[
              const SizedBox(height: FutureMintTokens.space4),
              FilledButton(
                key: const Key('draft-submit'),
                onPressed: widget.busy ? null : submit,
                child: Text(
                  widget.editing
                      ? '儲存變更'
                      : widget.unconfirmed
                      ? '再次確認'
                      : '確認儲存',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

int? _validParticipants(SplitDetails? split) {
  final count = split?.participants ?? 2;
  return count >= 2 && count <= 20 ? count : null;
}

InputDecoration _plainDecoration(String hint) => InputDecoration(
  hintText: hint,
  filled: false,
  isDense: true,
  border: InputBorder.none,
  enabledBorder: InputBorder.none,
  focusedBorder: InputBorder.none,
  disabledBorder: InputBorder.none,
  contentPadding: const EdgeInsets.symmetric(vertical: 12),
);

String _eventTypeLabel(MoneyEventType type) => switch (type) {
  MoneyEventType.income => '收入',
  MoneyEventType.expense => '支出',
  MoneyEventType.subscription => '訂閱',
};

IconData _eventTypeIcon(MoneyEventType type) => switch (type) {
  MoneyEventType.income => Icons.south_west_rounded,
  MoneyEventType.expense => Icons.north_east_rounded,
  MoneyEventType.subscription => Icons.autorenew_rounded,
};

MoneyCategory _normalizedCategory(
  MoneyEventType type,
  MoneyCategory category,
) => switch (type) {
  MoneyEventType.income => MoneyCategory.income,
  MoneyEventType.subscription => MoneyCategory.subscription,
  MoneyEventType.expense =>
    category == MoneyCategory.income || category == MoneyCategory.subscription
        ? MoneyCategory.other
        : category,
};

String _missingFieldLabel(String field) => switch (field) {
  'amountMinor' => '金額',
  'occurredAt' => '日期',
  'recurrence' => '計費週期',
  'split' => '分帳',
  _ => '其他內容',
};

/// The editor's outer surface: its own card, or none when the editor already
/// sits on a sheet.
class _EditorSurface extends StatelessWidget {
  const _EditorSurface({
    required this.framed,
    required this.title,
    required this.child,
    this.trailing,
  });

  final bool framed;
  final String title;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (framed) {
      return SectionCard(title: title, trailing: trailing, child: child);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: title, trailing: trailing),
        const SizedBox(height: FutureMintTokens.space3),
        child,
      ],
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text, this.theme);
  final String text;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: FutureMintTokens.space2),
    child: Text(
      text,
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

/// A labelled single choice. Wide cells use a segmented control; narrow
/// screens and large text fall back to wrapping chips whose selected state is
/// marked with a check icon, not only a colour.
class _ChoiceGroup<T> extends StatelessWidget {
  const _ChoiceGroup({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    required this.enabled,
    this.hint,
  });

  final String label;
  final String? hint;
  final T value;
  final bool enabled;
  final List<(T, String, IconData)> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact =
            constraints.maxWidth < 330 || FutureMintTokens.largeText(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Label(label, theme),
            if (hint != null)
              Padding(
                padding: const EdgeInsets.only(bottom: FutureMintTokens.space2),
                child: Text(hint!, style: theme.textTheme.bodySmall),
              ),
            if (compact)
              Wrap(
                spacing: FutureMintTokens.space2,
                runSpacing: FutureMintTokens.space1,
                children: [
                  for (final option in options)
                    ChoiceChip(
                      avatar: Icon(
                        value == option.$1
                            ? Icons.check_circle_rounded
                            : option.$3,
                        size: 18,
                      ),
                      label: Text(option.$2),
                      selected: value == option.$1,
                      onSelected: enabled ? (_) => onChanged(option.$1) : null,
                    ),
                ],
              )
            else
              SegmentedButton<T>(
                segments: [
                  for (final option in options)
                    ButtonSegment(value: option.$1, label: Text(option.$2)),
                ],
                selected: {value},
                onSelectionChanged: enabled
                    ? (selection) => onChanged(selection.first)
                    : null,
              ),
          ],
        );
      },
    );
  }
}

/// One aligned settings row: icon, label, then either a value or a field.
class _FieldRow extends StatelessWidget {
  const _FieldRow({
    super.key,
    required this.icon,
    required this.label,
    this.value,
    this.field,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String? value;
  final Widget? field;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final stacked = FutureMintTokens.largeText(context);
    final labelText = Text(label, style: theme.textTheme.bodyMedium);
    final content = value != null
        ? Text(
            value!,
            textAlign: stacked ? TextAlign.start : TextAlign.end,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          )
        : field!;
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: FutureMintTokens.space1),
        child: Row(
          children: [
            Icon(icon, size: 22, color: muted),
            const SizedBox(width: FutureMintTokens.space3),
            if (stacked)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [labelText, content],
                ),
              )
            else ...[
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 150),
                child: labelText,
              ),
              const SizedBox(width: FutureMintTokens.space3),
              Expanded(child: content),
            ],
            if (trailing != null)
              trailing!
            else if (onTap != null)
              Icon(Icons.chevron_right_rounded, color: muted),
          ],
        ),
      ),
    );
    if (onTap == null) return row;
    return Semantics(
      button: true,
      child: InkWell(onTap: onTap, child: row),
    );
  }
}
