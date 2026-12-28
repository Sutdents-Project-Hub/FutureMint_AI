import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/ai_settings.dart';
import '../../core/chatgpt_oauth.dart';
import '../../core/models.dart';
import '../../data/api_repository.dart';
import '../../design/soft_components.dart';
import '../../design/tokens.dart';
import '../../shared/app_page.dart';
import '../../shared/date_text.dart';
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
  final route = ModalRoute.of(context);
  final old = c.aiSettings;
  final version = c.activePolicy?.aiPolicyVersion;
  final ok = await c.updateAiSettings(send, removal: removal);
  // A page on its way out is still mounted. Do not open anything over the next.
  if (!ok || !context.mounted || route?.isCurrent == false) return false;
  HapticFeedback.lightImpact();
  final next = c.aiSettings;
  if (old?.source != next?.source ||
      old?.provider != next?.provider ||
      old?.model != next?.model ||
      version != c.activePolicy?.aiPolicyVersion) {
    if (c.aiAvailable && c.activePolicy != null) {
      await showAiConsentDisclosure(context);
    }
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

Future<bool> _confirmDisconnectChatGpt(BuildContext context) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('中斷 ChatGPT 連結？'),
      scrollable: true,
      content: const Text('若正在使用 ChatGPT 方案，會切回系統預設。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialog, true),
          child: const Text('確認中斷'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return false;
  return _change(context, (r) => r.disconnectChatGpt(), removal: true);
}

void _pushAiSubpage(
  BuildContext context, {
  required String path,
  required Widget fallback,
}) {
  if (GoRouter.maybeOf(context) != null) {
    context.push(path);
    return;
  }
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => fallback));
}

class AiAssistantScreen extends StatefulWidget {
  const AiAssistantScreen({super.key, this.isWeb = kIsWeb});
  final bool isWeb;
  @override
  State<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends State<AiAssistantScreen> {
  bool browse = false;

  String _systemSubtitle(AiSettings? s) {
    final gift = s?.gift;
    if (gift != null && gift.active) {
      return '免費使用到 ${formatTaipeiMonthDay(gift.endsAt)}，每天最多 ${gift.dailyLimit} 次';
    }
    if (s?.systemGiftEnded == true) {
      return '免費體驗已結束';
    }
    return '不用設定金鑰';
  }

  String _chatGptSubtitle({
    required AppController controller,
    required AiSettings settings,
    required AiChatGpt chatgpt,
    required bool locked,
  }) {
    if (!controller.canWrite) return '唯讀模式無法設定';
    if (locked) return settings.lockMessage;
    if (!controller.supportsChatGptHttpsCallback) return '需要 iOS 17.4 以上';
    if (chatgpt.needsReconnect) return '需要重新連結';
    if (chatgpt.connected) {
      final model = chatgpt.modelName ?? chatgpt.model;
      return model != null && model.isNotEmpty ? '已連結 · $model' : '已連結';
    }
    return '用你的 ChatGPT 方案，不用 API 金鑰';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<AppController>();
    final s = c.aiSettings, policy = c.activePolicy;
    final guest = c.mode == AppMode.guest;
    final own = s?.source == 'own';
    final usesChatGpt = s?.uses('chatgpt') == true;
    final ownApiKey = own && !usesChatGpt;
    final locked = guest || !c.canWrite || s?.allowed != true;
    final showProviders = !locked && (browse || ownApiKey);
    final editable = !c.busy && c.canWrite && !c.aiSettingsFailed;
    final systemEnded = s?.systemGiftEnded == true;
    final linkHost = c.chatGptLinkHost;
    final chatgpt =
        !widget.isWeb && linkHost != null && (s?.chatgpt?.enabled ?? false)
        ? s!.chatgpt!
        : null;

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
          : c.isAiEnabled || !c.canWrite || !c.aiAvailable
          ? null
          : FilledButton(
              onPressed: editable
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
              : s?.activeGiftEnded == true
              ? '免費 AI 體驗已結束'
              : s?.activeNeedsReconnect == true
              ? 'ChatGPT 需要重新連結'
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
              if (!guest && !c.aiSettingsFailed && usesChatGpt) ...[
                const SizedBox(height: FutureMintTokens.space1),
                Text(
                  '使用 ChatGPT 方案',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: FutureMintTokens.brandInk(context),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              const SizedBox(height: FutureMintTokens.space1),
              Text(
                guest || c.aiAvailable || c.aiSettingsFailed
                    ? 'AI 可能出錯，請核對金額與分類。'
                    : s?.activeGiftEnded == true
                    ? '手動功能照常使用。'
                    : s?.activeNeedsReconnect == true
                    ? chatgpt != null
                          ? '請重新連結 ChatGPT，手動功能照常使用。'
                          : '請改選其他方式，手動功能照常使用。'
                    : 'AI 暫時無法使用，仍可手動記帳。',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (!guest && (c.isAiEnabled || c.aiAvailable || policy != null))
                InlineLink(
                  onPressed: c.busy
                      ? null
                      : () => showAiConsentDisclosure(context),
                  label: c.isAiEnabled ? '資料用途與停用' : '查看資料用途',
                ),
              if (!guest && !c.aiSettingsFailed && usesChatGpt)
                InlineLink(
                  onPressed: () => openPublicLink(
                    context,
                    chatGptUsageUri,
                    label: 'ChatGPT 用量設定',
                  ),
                  icon: Icons.open_in_new_rounded,
                  label: '管理用量',
                ),
            ],
          ),
        ),
        _section,
        GroupedList(
          title: '使用方式',
          children: [
            ListTile(
              title: Text(systemEnded ? '系統預設' : '系統預設（推薦）'),
              subtitle: Text(_systemSubtitle(s)),
              selected: !own && !browse && !systemEnded,
              trailing: !own && !browse && !systemEnded
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: !editable || guest || s == null || systemEnded
                  ? null
                  : () async {
                      setState(() => browse = false);
                      if (own) {
                        await _change(context, (r) => r.selectAiSource(null));
                      }
                    },
            ),
            if (chatgpt != null)
              ListTile(
                title: const Text('ChatGPT 方案'),
                subtitle: Text(
                  _chatGptSubtitle(
                    controller: c,
                    settings: s!,
                    chatgpt: chatgpt,
                    locked: locked,
                  ),
                ),
                selected: !locked && usesChatGpt && !browse,
                trailing: locked
                    ? const Icon(Icons.lock_outline)
                    : usesChatGpt && !browse
                    ? const Icon(Icons.check_rounded)
                    : const Icon(Icons.chevron_right_rounded),
                onTap: locked || !editable
                    ? null
                    : () {
                        setState(() => browse = false);
                        _pushAiSubpage(
                          context,
                          path: '/settings/ai/chatgpt',
                          fallback: AiChatGptScreen(isWeb: widget.isWeb),
                        );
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
                      : () => _pushAiSubpage(
                          context,
                          path: '/settings/ai/${p.id}',
                          fallback: AiProviderScreen(provider: p.id),
                        ),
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

class AiChatGptScreen extends StatefulWidget {
  const AiChatGptScreen({super.key, this.isWeb = kIsWeb});
  final bool isWeb;

  @override
  State<AiChatGptScreen> createState() => _AiChatGptScreenState();
}

class _AiChatGptScreenState extends State<AiChatGptScreen> {
  bool _connecting = false;
  bool _showFirstConnectNotice = false;

  /// Still the same account, with this page on top.
  bool _isHere(AppController controller, String? owner) =>
      mounted &&
      ModalRoute.of(context)?.isCurrent != false &&
      !controller.isDisposed &&
      identical(context.read<AppController>(), controller) &&
      controller.noticeAccountId == owner;

  Future<void> _connect() async {
    final controller = context.read<AppController>();
    final linkHost = controller.chatGptLinkHost;
    if (_connecting ||
        controller.busy ||
        controller.isDisposed ||
        linkHost == null ||
        !controller.supportsChatGptHttpsCallback) {
      return;
    }
    final owner = controller.noticeAccountId;
    final wasConnected = controller.aiSettings?.chatgpt?.connected == true;
    setState(() => _connecting = true);
    try {
      final auth = await controller.authorizeChatGpt();
      if (auth == null || !_isHere(controller, owner)) return;
      final authUri = validateChatGptAuthorization(
        auth,
        expectedHost: linkHost,
      );
      final String callbackUrl;
      try {
        callbackUrl = await controller.webAuth.authenticate(
          authorizationUri: authUri,
          httpsHost: linkHost,
          httpsPath: chatGptReturnPath,
        );
      } catch (error) {
        if (isChatGptWebAuthCancelled(error)) return;
        throw FormatException(aiErrorMessage('ai_chatgpt_connect_failed')!);
      }
      await controller.whenIdle();
      if (!mounted || !_isHere(controller, owner)) return;
      final parsed = parseChatGptCallbackUrl(
        callbackUrl,
        expectedHost: linkHost,
      );
      if (parsed.cancelled) return;
      final ok = await _change(context, (r) => r.completeChatGpt(parsed.code!));
      if (!ok || !_isHere(controller, owner)) return;
      if (!wasConnected &&
          await controller.consumeChatGptFirstConnectNotice() &&
          mounted) {
        setState(() => _showFirstConnectNotice = true);
      }
    } on ApiException catch (e) {
      if (_isHere(controller, owner)) controller.reportAiError(e.message);
    } on FormatException catch (e) {
      if (_isHere(controller, owner)) controller.reportAiError(e.message);
    } finally {
      if (mounted) {
        setState(() => _connecting = false);
      }
    }
  }

  Future<void> _disconnect() async {
    final ok = await _confirmDisconnectChatGpt(context);
    if (ok && mounted) {
      setState(() => _showFirstConnectNotice = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<AppController>();
    final s = c.aiSettings;
    final chatgpt = s?.chatgpt;
    final linkHost = c.chatGptLinkHost;
    if (c.mode == AppMode.guest ||
        c.aiSettingsFailed ||
        s == null ||
        chatgpt == null ||
        !chatgpt.enabled ||
        widget.isWeb ||
        linkHost == null ||
        !c.canWrite ||
        !s.allowed) {
      return AppPage(
        title: 'ChatGPT 方案',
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
                : widget.isWeb
                ? '網頁測試版不支援連結 ChatGPT 方案，請改用手機版。'
                : !c.canWrite
                ? '唯讀模式無法設定'
                : s != null && !s.allowed
                ? s.lockMessage
                : '這項服務暫未開放。',
          ),
        ],
      );
    }

    final busy = c.busy || _connecting;
    final httpsSupported = c.supportsChatGptHttpsCallback;
    final canConnect = !busy && httpsSupported;
    final linked = chatgpt.connected || chatgpt.needsReconnect;
    final active = s.uses('chatgpt');
    final modelLabel = chatgpt.modelName ?? chatgpt.model;

    Widget? bottomAction;
    if (!linked) {
      bottomAction = FilledButton(
        key: const Key('chatgpt-continue'),
        onPressed: canConnect ? _connect : null,
        child: Text(busy ? '連結中…' : '使用 ChatGPT 繼續'),
      );
    } else if (chatgpt.needsReconnect) {
      bottomAction = FilledButton(
        key: const Key('chatgpt-reconnect-primary'),
        onPressed: canConnect ? _connect : null,
        child: Text(busy ? '連結中…' : '重新連結'),
      );
    }

    return AppPage(
      title: 'ChatGPT 方案',
      maxWidth: FutureMintTokens.contentNarrow,
      bottomAction: bottomAction,
      children: [
        if (!httpsSupported) ...[
          const NoticeCard(
            key: Key('chatgpt-ios-unsupported-notice'),
            tone: NoticeTone.warning,
            title: '需要 iOS 17.4 以上',
            message: '請更新 iOS 版本後，再使用 ChatGPT 方案連結。',
          ),
          _gap,
        ],
        if (_showFirstConnectNotice) ...[
          NoticeCard(
            key: const Key('chatgpt-first-connect-notice'),
            tone: NoticeTone.success,
            title: '已使用你的 ChatGPT 方案',
            message: '可隨時在 ChatGPT 設定管理用量。',
            onClose: () => setState(() => _showFirstConnectNotice = false),
          ),
          _gap,
        ],
        if (chatgpt.needsReconnect) ...[
          const NoticeCard(
            key: Key('chatgpt-reconnect-notice'),
            tone: NoticeTone.warning,
            title: '需要重新連結',
            message: '登入憑證已失效，請重新連結後再使用。',
          ),
          _gap,
        ],
        if (linked) ...[
          SectionCard(
            title: '連結狀態',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  chatgpt.needsReconnect
                      ? '需要重新連結'
                      : active
                      ? '使用中${modelLabel != null && modelLabel.isNotEmpty ? ' · $modelLabel' : ''}'
                      : '已連結${modelLabel != null && modelLabel.isNotEmpty ? ' · $modelLabel' : ''}',
                ),
                const SizedBox(height: FutureMintTokens.space3),
                if (chatgpt.connected &&
                    !chatgpt.needsReconnect &&
                    !active) ...[
                  OutlinedButton(
                    onPressed: busy
                        ? null
                        : () => _change(
                            context,
                            (r) => r.selectAiSource('chatgpt'),
                          ),
                    child: const Text('設為使用中'),
                  ),
                  const SizedBox(height: FutureMintTokens.space2),
                ],
                if (!chatgpt.needsReconnect) ...[
                  OutlinedButton(
                    onPressed: canConnect ? _connect : null,
                    child: const Text('重新連結'),
                  ),
                  const SizedBox(height: FutureMintTokens.space1),
                ],
                InlineLink(
                  onPressed: () => openPublicLink(
                    context,
                    chatGptUsageUri,
                    label: 'ChatGPT 用量設定',
                  ),
                  icon: Icons.open_in_new_rounded,
                  label: '管理用量',
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: busy ? null : _disconnect,
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      alignment: AlignmentDirectional.centerStart,
                      foregroundColor: Theme.of(context).colorScheme.error,
                    ),
                    child: const Text('中斷連結'),
                  ),
                ),
              ],
            ),
          ),
          _gap,
        ],
        SectionCard(
          title: '方案與隱私說明',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Text('• 用量計入你的 ChatGPT 方案，不另外收取 API 費用。'),
              SizedBox(height: FutureMintTokens.space2),
              Text('• 適用 ChatGPT Go、Plus、Pro 與 Business 方案。'),
              SizedBox(height: FutureMintTokens.space2),
              Text('• 伺服器會加密保存登入憑證，另記錄模型與連結時間，不保存你的密碼。'),
              SizedBox(height: FutureMintTokens.space2),
              Text('• FutureMint AI 看不到你在 ChatGPT 的對話紀錄。'),
            ],
          ),
        ),
        _gap,
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: FutureMintTokens.space4,
          ),
          child: Text(
            '接收方：${chatgpt.policy.dataRecipients.join('、')}。\n${chatgpt.policy.dataTerms}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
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
          EmptyState(
            image: 'assets/images/crew_offline.webp',
            title: c.aiSettingsFailed && c.mode != AppMode.guest
                ? '設定載入失敗'
                : '目前無法設定金鑰',
            message: c.mode == AppMode.guest
                ? '登入後可設定'
                : c.aiSettingsFailed
                ? '請檢查網路後再試一次'
                : !c.canWrite
                ? '唯讀模式無法設定'
                : s?.lockMessage ?? '請使用系統預設，不用自己準備金鑰',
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
