import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/launch_models.dart';
import '../../core/models.dart';
import '../../design/soft_components.dart';
import '../../design/tokens.dart';
import '../../shared/amount_input.dart';
import '../../shared/date_text.dart' as calendar;
import '../../state/app_controller.dart';

Future<void> showSubscriptionEditor(
  BuildContext context,
  AppController controller, {
  ActiveSubscription? subscription,
  MoneyEvent? legacy,
}) async {
  final createdAt = DateTime.now();
  var intentKey = 'subscription-${createdAt.microsecondsSinceEpoch}';
  String? lastFingerprint;
  final name = TextEditingController(
    text: subscription?.name ?? legacy?.merchant ?? '',
  );
  final amount = TextEditingController(
    text:
        (subscription?.amountMinor ?? legacy?.effectiveAmountMinor)
            ?.toString() ??
        '',
  );
  var cycle =
      subscription?.billingCycle ??
      legacy?.recurrence?.billingCycle ??
      BillingCycle.monthly;
  final legacyNext = legacy?.recurrence?.nextBillingAt;
  // A payment stores a moment; the billing day is its Taipei calendar date.
  var anchor =
      subscription?.anchorDate ??
      calendar.taipeiToday(legacyNext ?? DateTime.now());
  var initialPayment = false, busy = false;
  String? error;
  final form = GlobalKey<FormState>();
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheet) => _SubscriptionEditorBody(
      name: name,
      amount: amount,
      builder: (context, update) {
        final theme = Theme.of(context);
        final gutter = FutureMintTokens.pageGutter(context);
        Future<void> submit() async {
          if (!(form.currentState?.validate() ?? false)) return;
          update(() {
            busy = true;
            error = null;
          });
          final input = SubscriptionInput(
            name: name.text.trim(),
            amountMinor: parseTwd(amount.text)!,
            billingCycle: cycle,
            anchorDate: anchor,
          );
          final fingerprint = '${input.toJson()}|$initialPayment|${legacy?.id}';
          if (lastFingerprint != null && lastFingerprint != fingerprint) {
            intentKey = 'subscription-${DateTime.now().microsecondsSinceEpoch}';
          }
          lastFingerprint = fingerprint;
          final saved = await controller.saveSubscription(
            input,
            id: subscription?.id,
            idempotencyKey: intentKey,
            legacyPaymentId: legacy?.id,
            initialPayment: initialPayment
                ? CaptureDraft(
                    draftId: intentKey,
                    type: MoneyEventType.subscription,
                    amountMinor: input.amountMinor,
                    currency: 'TWD',
                    category: MoneyCategory.subscription,
                    merchant: input.name,
                    recurrence: RecurrenceDetails(
                      billingCycle: input.billingCycle,
                    ),
                    occurredAt: createdAt,
                    confidence: 1,
                    missingFields: const [],
                    needsConfirmation: true,
                    source: CaptureSource.manual,
                  )
                : null,
          );
          if (!sheet.mounted) return;
          if (saved) {
            HapticFeedback.lightImpact();
            Navigator.pop(sheet);
          } else {
            update(() {
              busy = false;
              error = controller.errorMessage;
            });
          }
        }

        // The fields scroll; the save button stays pinned above the keyboard.
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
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
                      color: theme.colorScheme.surface,
                      child: SingleChildScrollView(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: EdgeInsets.symmetric(horizontal: gutter),
                        child: Form(
                          key: form,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                subscription == null ? '新增訂閱' : '編輯訂閱',
                                style: theme.textTheme.titleLarge,
                              ),
                              const SizedBox(height: FutureMintTokens.space2),
                              Text(
                                legacy == null
                                    ? '追蹤只負責提醒，不會動到你的付款紀錄。'
                                    : '舊付款會保留，這裡只補上續訂資訊，不會再記一次。',
                                style: theme.textTheme.bodySmall,
                              ),
                              const SizedBox(height: FutureMintTokens.space4),
                              TextFormField(
                                controller: name,
                                textInputAction: TextInputAction.next,
                                decoration: const InputDecoration(
                                  labelText: '訂閱名稱',
                                ),
                                validator: (v) => v == null || v.trim().isEmpty
                                    ? '請填入名稱。'
                                    : null,
                              ),
                              const SizedBox(height: FutureMintTokens.space4),
                              TextFormField(
                                controller: amount,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: '每次要付的金額（元）',
                                  helperText: '合租的話，只填你自己的那一份。',
                                ),
                                validator: (v) => (parseTwd(v ?? '') ?? 0) > 0
                                    ? null
                                    : '請輸入 1 到 1 億之間的整數金額。',
                              ),
                              const SizedBox(height: FutureMintTokens.space4),
                              Text(
                                '計費週期',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: FutureMintTokens.space2),
                              SegmentedButton<BillingCycle>(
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
                                selected: {cycle},
                                onSelectionChanged: busy
                                    ? null
                                    : (v) => update(() => cycle = v.first),
                              ),
                              const SizedBox(height: FutureMintTokens.space4),
                              InkWell(
                                borderRadius: BorderRadius.circular(
                                  FutureMintTokens.radiusControl,
                                ),
                                onTap: busy
                                    ? null
                                    : () async {
                                        final date = await showDatePicker(
                                          context: context,
                                          initialDate: anchor,
                                          firstDate: DateTime(2000),
                                          lastDate: DateTime(2100),
                                        );
                                        if (date != null && sheet.mounted) {
                                          update(() => anchor = date);
                                        }
                                      },
                                child: InputDecorator(
                                  decoration: const InputDecoration(
                                    labelText: '扣款日',
                                    helperText: '之後會依週期往後推算下次扣款日。',
                                    suffixIcon: Icon(
                                      Icons.calendar_month_outlined,
                                    ),
                                  ),
                                  child: Text(calendar.formatDay(anchor)),
                                ),
                              ),
                              if (subscription == null && legacy == null)
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  value: initialPayment,
                                  onChanged: busy
                                      ? null
                                      : (v) => update(() => initialPayment = v),
                                  title: const Text('同時記入一筆今天已支付的款項'),
                                ),
                              if (error != null) ...[
                                const SizedBox(height: FutureMintTokens.space3),
                                NoticeCard(
                                  tone: NoticeTone.error,
                                  title: error!,
                                ),
                              ],
                              const SizedBox(height: FutureMintTokens.space4),
                            ],
                          ),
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
                        key: const Key('subscription-save'),
                        onPressed: busy ? null : submit,
                        child: Text(busy ? '正在儲存…' : '確認儲存'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

// The modal's popped Future completes before its reverse animation ends.
// Keep the field controllers alive until the sheet subtree is unmounted.
class _SubscriptionEditorBody extends StatefulWidget {
  const _SubscriptionEditorBody({
    required this.name,
    required this.amount,
    required this.builder,
  });

  final TextEditingController name;
  final TextEditingController amount;
  final StatefulWidgetBuilder builder;

  @override
  State<_SubscriptionEditorBody> createState() =>
      _SubscriptionEditorBodyState();
}

class _SubscriptionEditorBodyState extends State<_SubscriptionEditorBody> {
  @override
  void dispose() {
    widget.name.dispose();
    widget.amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, setState);
}
