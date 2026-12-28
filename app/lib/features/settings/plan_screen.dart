import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/models.dart';
import '../../design/soft_components.dart';
import '../../design/tokens.dart';
import '../../shared/app_page.dart';
import '../../shared/date_text.dart';
import '../../state/app_controller.dart';

class PlanScreen extends StatefulWidget {
  const PlanScreen({super.key});
  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen> {
  final form = GlobalKey<FormState>();
  late final profile = context.read<AppController>().profile;
  late AccountRole role = profile?.accountRole ?? AccountRole.child;
  late DateTime date =
      profile?.goalDate ?? DateTime.now().add(const Duration(days: 90));
  late final values = [
    (profile?.monthlyBudgetMinor ?? 6000).toString(),
    profile?.goalName ?? '我的成長目標',
    (profile?.goalTargetMinor ?? 12000).toString(),
    (profile?.goalSavedMinor ?? 0).toString(),
  ];
  Future<void> save(AppController c) async {
    if (!form.currentState!.validate()) return;
    form.currentState!.save();
    final ok = await c.updateProfile(
      UserProfile(
        userId: profile?.userId ?? 'guest-user',
        accountRole: role,
        monthlyBudgetMinor: int.parse(values[0]),
        weeklyBudgetMinor: profile?.weeklyBudgetMinor,
        goalName: values[1],
        goalTargetMinor: int.parse(values[2]),
        goalSavedMinor: int.parse(values[3]),
        goalDate: date,
        preferredTone: profile?.preferredTone ?? 'supportive',
      ),
    );
    if (ok && mounted) {
      HapticFeedback.lightImpact();
      popOrHome(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<AppController>();
    final locked = c.familyOverview != null;
    const labels = ['每月預算（元）', '目標名稱', '目標金額（元）', '已累積（元）'];
    return AppPage(
      title: '設定預算與目標',
      maxWidth: FutureMintTokens.contentNarrow,
      bottomAction: FilledButton(
        onPressed: c.busy || !c.canWrite ? null : () => save(c),
        child: Text(c.busy ? '正在儲存…' : '儲存設定'),
      ),
      children: [
        SoftCard(
          borderWidth: 1,
          child: Form(
            key: form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '我現在是',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: FutureMintTokens.space2),
                Wrap(
                  spacing: FutureMintTokens.space2,
                  children: [
                    for (final item in AccountRole.values)
                      ChoiceChip(
                        label: Text(item == AccountRole.child ? '孩子' : '家長'),
                        selected: role == item,
                        onSelected: locked
                            ? null
                            : (_) => setState(() => role = item),
                      ),
                  ],
                ),
                if (locked) ...[
                  const SizedBox(height: FutureMintTokens.space2),
                  Text(
                    '家庭關聯中的角色已鎖定，請先離開家庭再更換。',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                for (var i = 0; i < 4; i++) ...[
                  const SizedBox(height: FutureMintTokens.space4),
                  TextFormField(
                    initialValue: values[i],
                    onSaved: (v) => values[i] = v!.trim(),
                    textInputAction: i == 3
                        ? TextInputAction.done
                        : TextInputAction.next,
                    keyboardType: i == 1
                        ? TextInputType.text
                        : TextInputType.number,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    decoration: InputDecoration(
                      labelText: labels[i],
                      errorMaxLines: 3,
                    ),
                    validator: (v) {
                      final value = v?.trim() ?? '';
                      if (i == 1) return value.isEmpty ? '請輸入目標名稱。' : null;
                      return (int.tryParse(value) ?? -1) >= (i == 3 ? 0 : 1)
                          ? null
                          : i == 3
                          ? '請輸入零或正整數。'
                          : '請輸入正整數。';
                    },
                  ),
                ],
                const SizedBox(height: FutureMintTokens.space4),
                InkWell(
                  borderRadius: BorderRadius.circular(
                    FutureMintTokens.radiusSmall,
                  ),
                  onTap: () async {
                    final first = dateOnly(DateTime.now()),
                        last = dateOnly(
                          DateTime.now().add(const Duration(days: 3650)),
                        );
                    final selected = await showDatePicker(
                      context: context,
                      initialDate: clampPickerDate(
                        date,
                        firstDate: first,
                        lastDate: last,
                      ),
                      firstDate: first,
                      lastDate: last,
                    );
                    if (selected != null && mounted) {
                      setState(() => date = selected);
                    }
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: '目標日期',
                      suffixIcon: Icon(Icons.calendar_month_outlined),
                    ),
                    child: Text(formatDay(date)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
