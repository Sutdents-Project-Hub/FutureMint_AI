import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/models.dart';
import '../../design/soft_components.dart';
import '../../design/tokens.dart';
import '../../shared/app_page.dart';
import '../../shared/money_text.dart';
import '../../state/app_controller.dart';

class FamilyScreen extends StatefulWidget {
  const FamilyScreen({super.key});

  @override
  State<FamilyScreen> createState() => _FamilyScreenState();
}

class _FamilyScreenState extends State<FamilyScreen> {
  final _inviteController = TextEditingController();
  String? _actionError;
  String? _loadError;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          context.read<AppController>().mode == AppMode.authenticated) {
        _loadFamily(context.read<AppController>());
      }
    });
  }

  Future<void> _loadFamily(AppController controller) async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    final loaded = await controller.loadFamily();
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (!loaded) {
        _loadError = controller.errorMessage ?? '暫時無法確認家庭關聯，請重新載入。';
      }
    });
  }

  @override
  void dispose() {
    _inviteController.dispose();
    super.dispose();
  }

  Future<void> _createInvite(AppController controller) async {
    setState(() => _actionError = null);
    await controller.createFamilyInvite();
    if (mounted && controller.errorMessage != null) {
      setState(() => _actionError = controller.errorMessage);
    }
  }

  Future<void> _joinFamily(AppController controller) async {
    final code = _inviteController.text.trim();
    if (!RegExp(r'^[A-Za-z0-9_-]{24}$').hasMatch(code)) {
      setState(() => _actionError = '請貼上完整的 24 碼家長邀請碼，並保留英文大小寫。');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('分享摘要給這個家庭？'),
        scrollable: true,
        content: const Text(
          '請先向家長確認邀請碼來源。加入後，這個家庭的家長帳號可查看你的預算、收支、訂閱與目標進度摘要，不會看到交易明細、原始輸入、Email 或投資訂單。\n\n你可隨時離開家庭停止分享。家庭關聯不會取代監護人同意，也不會啟用 AI。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('取消'),
          ),
          FilledButton(
            key: const Key('confirm-join-family'),
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('同意並加入'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _actionError = null);
    await controller.joinFamily(code);
    if (mounted && controller.errorMessage != null) {
      setState(() => _actionError = controller.errorMessage);
    } else if (mounted && controller.familyOverview != null) {
      _inviteController.clear();
    }
  }

  Future<void> _updateInvite(
    AppController controller, {
    required bool revoke,
  }) async {
    setState(() => _actionError = null);
    if (revoke) {
      await controller.revokeFamilyInvite();
    } else {
      await controller.rotateFamilyInvite();
    }
    if (mounted && controller.errorMessage != null) {
      setState(() => _actionError = controller.errorMessage);
    }
  }

  Future<void> _leaveFamily(AppController controller) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('離開家庭關聯？'),
        scrollable: true,
        content: Text(
          controller.profile?.accountRole == AccountRole.parent
              ? '將關閉這個家庭與邀請碼。你的個人帳號和紀錄會保留；之後可重新建立家庭。'
              : '家長將無法再查看你的摘要。你的個人帳號和紀錄會保留；再次加入需要有效邀請碼。監護人同意與 AI 設定維持原狀。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('取消'),
          ),
          FilledButton(
            key: const Key('confirm-leave-family'),
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('離開並停止分享'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _actionError = null);
    await controller.leaveFamily();
    if (mounted && controller.errorMessage != null) {
      setState(() => _actionError = controller.errorMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final profile = controller.profile;
    final family = controller.familyOverview;
    final isParent = profile?.accountRole == AccountRole.parent;
    final parentHasChildren =
        isParent &&
        (family?.members.any((member) => member.role == AccountRole.child) ??
            false);
    final notCreated = !_loading && _loadError == null && family == null;
    if (controller.mode == AppMode.guest) {
      return const AppPage(
        title: '家庭',
        maxWidth: FutureMintTokens.contentNarrow,
        children: [
          EmptyState(
            key: Key('family-guest-empty'),
            image: 'assets/images/crew_family.webp',
            title: '登入後可設定',
            message: '登入後可以和家長分享預算與趨勢摘要，家長看不到交易明細。',
          ),
        ],
      );
    }
    return AppPage(
      title: '家庭',
      maxWidth: FutureMintTokens.contentNarrow,
      bottomAction: _loading || _loadError != null || family != null
          ? null
          : isParent
          ? FilledButton.icon(
              key: const Key('create-family-invite'),
              onPressed: controller.busy || !controller.canWrite
                  ? null
                  : () => _createInvite(controller),
              icon: const Icon(Icons.vpn_key_outlined),
              label: const Text('建立家庭邀請碼'),
            )
          : FilledButton.icon(
              key: const Key('join-family'),
              onPressed: controller.busy || !controller.canWrite
                  ? null
                  : () => _joinFamily(controller),
              icon: const Icon(Icons.link_outlined),
              label: const Text('加入家庭'),
            ),
      children: [
        if (notCreated) ...[
          EmptyState(
            key: const Key('family-empty'),
            image: 'assets/images/crew_family.webp',
            title: isParent ? '還沒有建立家庭' : '還沒有加入家庭',
            message: '家長只看得到孩子的預算與趨勢摘要，看不到交易明細、輸入內容、帳號信箱或投資練習。',
          ),
          const SizedBox(height: FutureMintTokens.cardGap),
        ],
        SoftCard(
          key: const Key('family-section'),
          borderWidth: 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!notCreated) ...[
                Row(
                  children: [
                    const Icon(Icons.family_restroom_outlined),
                    const SizedBox(width: FutureMintTokens.space2),
                    Expanded(
                      child: Text(
                        '家庭共學關聯',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: FutureMintTokens.space2),
                const Text('家長只看得到孩子的預算與趨勢摘要，看不到交易明細、輸入內容、帳號信箱或投資練習。'),
                const SizedBox(height: FutureMintTokens.space3),
              ],
              if (_loading)
                const Text('正在確認家庭關聯…')
              else if (_loadError != null) ...[
                InlineLink(
                  key: const Key('retry-family'),
                  onPressed: controller.busy
                      ? null
                      : () => _loadFamily(controller),
                  icon: Icons.refresh_rounded,
                  label: '重新載入家庭',
                ),
              ] else if (family == null && isParent) ...[
                const Text(
                  '1. 建立邀請碼並交給孩子。\n2. 孩子使用自己的 Email 註冊，完成年齡／監護人確認與個人設定。\n3. 孩子在這裡輸入邀請碼，同意分享後即可查看摘要。\n\n家長不會在自己的帳號內代建孩子帳號；邀請碼不代表監護人同意。',
                ),
                const SizedBox(height: FutureMintTokens.space2),
              ] else if (family == null) ...[
                const Text('家庭分享可自由選擇。先向家長取得邀請碼；不加入也能使用自己的帳號。'),
                const SizedBox(height: FutureMintTokens.space4),
                TextField(
                  key: const Key('family-invite-code'),
                  controller: _inviteController,
                  maxLength: 24,
                  maxLengthEnforcement: MaxLengthEnforcement.none,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: const InputDecoration(
                    labelText: '家長邀請碼',
                    hintText: '貼上 24 碼邀請碼（區分大小寫）',
                    counterText: '',
                    border: OutlineInputBorder(),
                  ),
                ),
              ] else ...[
                Text(
                  '已連結 ${family.members.length} 個帳號',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: FutureMintTokens.space2),
                for (final member in family.members)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: Icon(
                      member.role == AccountRole.parent
                          ? Icons.shield_outlined
                          : Icons.face_outlined,
                    ),
                    title: Text(member.label),
                    subtitle: Text(
                      member.role == AccountRole.parent ? '家長權限' : '孩子權限',
                    ),
                  ),
                if (family.inviteCode != null) ...[
                  const SizedBox(height: FutureMintTokens.space2),
                  InputDecorator(
                    decoration: const InputDecoration(
                      labelText: '家長邀請碼',
                      border: OutlineInputBorder(),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: SelectableText(
                            family.inviteCode!,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              letterSpacing: 2,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: '複製邀請碼',
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(text: family.inviteCode!),
                            );
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('邀請碼已複製。')),
                              );
                            }
                          },
                          icon: const Icon(Icons.copy_outlined),
                        ),
                      ],
                    ),
                  ),
                ],
                if (isParent) ...[
                  const SizedBox(height: FutureMintTokens.space2),
                  Text(
                    family.inviteActive
                        ? '邀請碼有效至 ${family.inviteCodeExpiresAt?.toLocal().toString().substring(0, 16) ?? "到期時間未提供"}。只在建立或更新時顯示，請妥善分享。'
                        : '目前沒有有效邀請碼。',
                  ),
                  const SizedBox(height: FutureMintTokens.space2),
                  OutlinedButton.icon(
                    key: const Key('rotate-family-invite'),
                    onPressed: controller.busy || !controller.canWrite
                        ? null
                        : () => _updateInvite(controller, revoke: false),
                    icon: const Icon(Icons.refresh),
                    label: const Text('產生新邀請碼'),
                  ),
                  if (family.inviteActive)
                    TextButton.icon(
                      key: const Key('revoke-family-invite'),
                      onPressed: controller.busy
                          ? null
                          : () => _updateInvite(controller, revoke: true),
                      icon: const Icon(Icons.lock_outline),
                      label: const Text('停用邀請碼'),
                    ),
                ],
                if (family.childSummaries.isNotEmpty) ...[
                  const SizedBox(height: FutureMintTokens.space4),
                  Text(
                    '孩子的本月摘要',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: FutureMintTokens.space2),
                  for (final summary in family.childSummaries)
                    Padding(
                      padding: const EdgeInsets.only(
                        bottom: FutureMintTokens.space2,
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(
                            FutureMintTokens.space3,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                summary.label,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: FutureMintTokens.space1),
                              Text(
                                '可用 ${formatTwd(summary.availableMinor)} · 訂閱 ${formatTwd(summary.subscriptionMinor)}',
                              ),
                              Text(
                                '目標進度 ${(summary.goalProgress * 100).round()}% · ${summary.noticeCount} 個提醒',
                              ),
                              const SizedBox(height: FutureMintTokens.space1),
                              Text(summary.summary),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
                const SizedBox(height: FutureMintTokens.space2),
                if (parentHasChildren)
                  const Text('孩子仍在此家庭；請先由孩子帳號離開，家長才能關閉家庭。'),
                OutlinedButton.icon(
                  key: const Key('leave-family'),
                  onPressed: controller.busy || parentHasChildren
                      ? null
                      : () => _leaveFamily(controller),
                  icon: const Icon(Icons.link_off_outlined),
                  label: const Text('離開家庭關聯'),
                ),
              ],
              if (!_loading && _loadError == null && !controller.canWrite) ...[
                const SizedBox(height: FutureMintTokens.space2),
                const Text('唯讀模式仍可離開家庭或停用邀請碼；完成服務資格後才能新增分享。'),
              ],
              if (_actionError != null) ...[
                const SizedBox(height: FutureMintTokens.space2),
                Text(
                  _actionError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
