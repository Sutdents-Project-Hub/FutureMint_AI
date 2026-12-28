import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../core/ai_settings.dart';
import '../../core/models.dart';
import '../../design/soft_components.dart';
import '../../design/tokens.dart';
import '../../shared/app_page.dart';
import '../../shared/public_links.dart';
import '../../state/app_controller.dart';
import 'settings_sheet.dart';

const _gap = SizedBox(height: FutureMintTokens.cardGap);
const _section = SizedBox(height: FutureMintTokens.sectionGap);

Future<bool> _change(
  BuildContext context,
  Future<AiSettings> Function(AiSettingsRepository) send, {
  bool removal = false,
}) async {
  final c = context.read<AppController>();
  final old = c.aiSettings;
  final version = c.activePolicy?.aiPolicyVersion;
  final ok = await c.updateAiSettings(send, removal: removal);
  if (!ok || !context.mounted) return false;
  HapticFeedback.lightImpact();
  final next = c.aiSettings;
  if (old?.source != next?.source ||
      old?.provider != next?.provider ||
      old?.model != next?.model ||
      version != c.activePolicy?.aiPolicyVersion) {
    await showAiConsentDisclosure(context);
    if (!c.isAiEnabled && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('AI 已停用，仍可手動記帳。')));
    }
  } else {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('AI 設定已更新。')));
  }
  return true;
}

Future<bool> _confirmRemove(BuildContext context, AiProvider provider) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('移除金鑰？'),
      scrollable: true,
      content: const Text('若正在使用這把金鑰，會切回系統預設，需重新同意才能啟用。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialog, true),
          child: const Text('確認移除'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return false;
  return _change(
    context,
    (r) => r.removeCredential(provider.id),
    removal: true,
  );
}

class AiAssistantScreen extends StatefulWidget {
  const AiAssistantScreen({super.key});
  @override
  State<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends State<AiAssistantScreen> {
  bool browse = false;
  @override
  Widget build(BuildContext context) {
    final c = context.watch<AppController>();
    final s = c.aiSettings, policy = c.activePolicy;
    final guest = c.mode == AppMode.guest;
    final own = s?.source == 'own';
    final locked = guest || !c.canWrite || s?.allowed != true;
    final showProviders = !locked && (browse || own);
    final editable = !c.busy && c.canWrite && !c.aiSettingsFailed;
    return AppPage(
      title: 'AI 助理',
      maxWidth: FutureMintTokens.contentNarrow,
      bottomAction: guest
          ? null
          : c.aiSettingsFailed
          ? FilledButton(
              onPressed: c.busy ? null : c.retryAiSettings,
              child: const Text('重新載入'),
            )
          : c.isAiEnabled
          ? null
          : FilledButton(
              onPressed: editable && c.aiAvailable
                  ? () => showAiConsentDisclosure(context)
                  : null,
              child: Text(c.busy ? '處理中…' : '啟用 AI'),
            ),
      children: [
        SectionCard(
          title: guest
              ? '登入後可設定'
              : c.isAiEnabled
              ? 'AI 已啟用'
              : 'AI 尚未啟用',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                guest
                    ? '訪客模式不會使用個人金鑰。'
                    : c.aiSettingsFailed
                    ? '設定載入失敗，請檢查網路。'
                    : '${s?.providerName ?? policy?.aiDisplayName ?? '系統預設'} · ${s?.modelName ?? policy?.model ?? '尚未設定'}',
              ),
              const SizedBox(height: FutureMintTokens.space1),
              Text(
                guest || c.aiAvailable || c.aiSettingsFailed
                    ? 'AI 可能出錯，請核對金額與分類。'
                    : 'AI 暫時無法使用，仍可手動記帳。',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (!guest)
                InlineLink(
                  onPressed: c.busy
                      ? null
                      : () => showAiConsentDisclosure(context),
                  label: c.isAiEnabled ? '資料用途與停用' : '查看資料用途',
                ),
            ],
          ),
        ),
        _section,
        GroupedList(
          title: '使用方式',
          children: [
            ListTile(
              title: const Text('系統預設（推薦）'),
              subtitle: const Text('不用設定金鑰'),
              selected: !own && !browse,
              trailing: !own && !browse
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: !editable || guest || s == null
                  ? null
                  : () async {
                      setState(() => browse = false);
                      if (own) {
                        await _change(context, (r) => r.selectAiSource(null));
                      }
                    },
            ),
            if (guest || s != null)
              ListTile(
                title: const Text('自己的 API 金鑰'),
                subtitle: Text(
                  guest
                      ? '登入後可設定'
                      : !c.canWrite
                      ? '唯讀模式無法設定'
                      : locked
                      ? s!.lockMessage
                      : '費用由自己的帳戶支付',
                ),
                trailing: locked
                    ? const Icon(Icons.lock_outline)
                    : showProviders
                    ? const Icon(Icons.check_rounded)
                    : null,
                selected: showProviders,
                onTap: locked || !editable
                    ? null
                    : () => setState(() => browse = true),
              ),
          ],
        ),
        if (showProviders) ...[
          _section,
          GroupedList(
            title: '選擇供應商',
            children: [
              for (final p in s!.providers.where(
                (p) => p.enabled || p.stored || s.uses(p.id),
              ))
                ListTile(
                  leading: CircleAvatar(child: Text(p.label.characters.first)),
                  title: Text(p.label),
                  subtitle: Text(
                    !p.enabled
                        ? (p.stored ? '服務尚未開放，可移除金鑰' : '服務尚未開放')
                        : p.credential == null
                        ? (p.stored || s.uses(p.id) ? '請重新輸入金鑰' : '未設定')
                        : s.uses(p.id)
                        ? '使用中 ····${p.credential!.lastFour}'
                        : '已設定 ····${p.credential!.lastFour}',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: !editable
                      ? null
                      : () => context.push('/settings/ai/${p.id}'),
                ),
            ],
          ),
        ],
        if (!guest &&
            !showProviders &&
            s != null &&
            !s.allowed &&
            s.providers.any((p) => p.stored)) ...[
          _section,
          GroupedList(
            title: '先前存的金鑰',
            footer: '目前不能使用，你可以隨時移除。',
            children: [
              for (final p in s.providers.where((p) => p.stored))
                ListTile(
                  title: Text(p.label),
                  trailing: TextButton(
                    onPressed: c.busy ? null : () => _confirmRemove(context, p),
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                    ),
                    child: const Text('移除'),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class AiProviderScreen extends StatefulWidget {
  const AiProviderScreen({super.key, required this.provider});
  final String provider;
  @override
  State<AiProviderScreen> createState() => _AiProviderScreenState();
}

class _AiProviderScreenState extends State<AiProviderScreen> {
  final input = TextEditingController();
  bool visible = false, replace = false;
  String? selected, keyError, modelError;
  @override
  void dispose() {
    input.clear();
    input.dispose();
    super.dispose();
  }

  Future<void> submit(AiProvider p, String model, bool withKey) async {
    if (withKey && !validAiKey(input.text)) {
      setState(() => keyError = '請輸入 16–512 碼，限英數字與 . _ ~ + / = -');
      return;
    }
    final key = withKey ? input.text.trim() : null;
    input.clear();
    setState(() {
      visible = false;
      keyError = null;
      modelError = null;
    });
    final ok = await _change(
      context,
      (r) => r.saveCredential(p.id, model, apiKey: key),
    );
    if (!mounted) return;
    if (ok) {
      setState(() {
        replace = false;
        selected = null;
      });
    } else {
      _fieldError();
    }
  }

  void _fieldError() {
    final code = context.read<AppController>().aiFieldError;
    setState(() {
      if (code == 'ai_key_invalid') {
        replace = true;
        keyError = aiErrorMessage(code!);
      }
      if (code == 'ai_model_unavailable') modelError = aiErrorMessage(code!);
    });
  }

  Future<void> remove(AiProvider p) async {
    if (!await _confirmRemove(context, p) || !mounted) return;
    input.clear();
    setState(() {
      selected = null;
      replace = false;
      visible = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<AppController>(), s = c.aiSettings;
    final p = s?.providers.where((p) => p.id == widget.provider).firstOrNull;
    if (c.aiSettingsFailed ||
        p == null ||
        s == null ||
        !s.allowed ||
        !c.canWrite ||
        c.mode == AppMode.guest) {
      return AppPage(
        title: 'AI 助理',
        maxWidth: FutureMintTokens.contentNarrow,
        bottomAction: c.aiSettingsFailed && c.mode != AppMode.guest
            ? FilledButton(
                onPressed: c.busy ? null : c.retryAiSettings,
                child: const Text('重新載入'),
              )
            : null,
        children: [
          Text(
            c.mode == AppMode.guest
                ? '登入後可設定'
                : c.aiSettingsFailed
                ? '設定載入失敗，請檢查網路。'
                : !c.canWrite
                ? '唯讀模式無法設定'
                : s?.lockMessage ?? '請使用系統預設',
          ),
        ],
      );
    }
    final withKey = p.credential == null || replace;
    final model =
        selected ??
        p.credential?.model ??
        p.models.where((m) => m.recommended).firstOrNull?.id ??
        p.models.firstOrNull?.id;
    final busy = c.busy;
    final enabled = !busy && p.enabled;
    return AppPage(
      title: p.label,
      maxWidth: FutureMintTokens.contentNarrow,
      bottomAction: FilledButton(
        onPressed:
            !enabled || model == null || !p.models.any((m) => m.id == model)
            ? null
            : () => submit(p, model, withKey),
        child: Text(busy ? '驗證中…' : '驗證並儲存'),
      ),
      children: [
        if (!p.enabled) const NoticeCard(title: '服務尚未開放'),
        SectionCard(
          title: '1  建立金鑰',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(p.notice),
              InlineLink(
                onPressed: () =>
                    openPublicLink(context, p.keyUrl, label: '金鑰管理頁'),
                icon: Icons.open_in_new_rounded,
                label: '到官網建立金鑰',
              ),
            ],
          ),
        ),
        _gap,
        SectionCard(
          title: '2  貼上金鑰',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (withKey)
                TextField(
                  key: const Key('ai-key'),
                  controller: input,
                  enabled: enabled,
                  obscureText: !visible,
                  autocorrect: false,
                  enableSuggestions: false,
                  enableIMEPersonalizedLearning: false,
                  autofillHints: null,
                  smartDashesType: SmartDashesType.disabled,
                  smartQuotesType: SmartQuotesType.disabled,
                  onChanged: (_) {
                    if (keyError != null) setState(() => keyError = null);
                  },
                  decoration: InputDecoration(
                    labelText: 'API 金鑰',
                    errorText: keyError,
                    errorMaxLines: 6,
                    suffixIcon: IconButton(
                      tooltip: visible ? '隱藏金鑰' : '顯示金鑰',
                      icon: Icon(
                        visible
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                      onPressed: () => setState(() => visible = !visible),
                    ),
                  ),
                )
              else
                Text('已設定 ····${p.credential!.lastFour}'),
              if (p.credential != null) ...[
                TextButton(
                  onPressed: !enabled
                      ? null
                      : () => setState(() {
                          input.clear();
                          visible = false;
                          replace = !replace;
                          keyError = null;
                        }),
                  child: Text(replace ? '取消更換' : '更換金鑰'),
                ),
                TextButton(
                  onPressed: !enabled
                      ? null
                      : () async {
                          if (!await _change(
                                context,
                                (r) => r.testCredential(p.id),
                              ) &&
                              mounted) {
                            _fieldError();
                          }
                        },
                  child: const Text('重新驗證'),
                ),
                if (!s.uses(p.id))
                  OutlinedButton(
                    onPressed: !enabled
                        ? null
                        : () async {
                            if (!await _change(
                                  context,
                                  (r) => r.selectAiSource(p.id),
                                ) &&
                                mounted) {
                              _fieldError();
                            }
                          },
                    child: const Text('設為使用中'),
                  )
                else
                  const Text('使用中'),
              ] else if (p.stored)
                const Text('先前存的金鑰已無法使用，請重新輸入或移除。'),
              if (p.stored)
                TextButton(
                  onPressed: busy ? null : () => remove(p),
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                  child: const Text('移除金鑰'),
                ),
            ],
          ),
        ),
        _gap,
        SectionCard(
          title: '3  選擇模型',
          flushBody: true,
          child: Column(
            children: [
              for (final (index, m) in p.models.indexed) ...[
                if (index > 0) const Divider(indent: FutureMintTokens.space4),
                ListTile(
                  selected: model == m.id,
                  title: Text('${m.name}${m.recommended ? '（推薦）' : ''}'),
                  subtitle: Text(m.description),
                  trailing: model == m.id
                      ? const Icon(Icons.check_rounded)
                      : null,
                  onTap: !enabled
                      ? null
                      : () => setState(() {
                          selected = m.id;
                          modelError = null;
                        }),
                ),
              ],
              if (p.models.isEmpty) const ListTile(title: Text('目前沒有可用模型')),
              if (modelError != null)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: FutureMintTokens.space4,
                    vertical: FutureMintTokens.space2,
                  ),
                  child: Text(
                    modelError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
        _gap,
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: FutureMintTokens.space4,
          ),
          child: Text(
            '驗證時會將金鑰交由伺服器向供應商驗證，成功後加密保存。接收方：${p.policy.dataRecipients.join('、')}。\n${p.policy.dataTerms}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}
