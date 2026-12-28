import 'package:flutter/material.dart';

import 'package:provider/provider.dart';
import '../../core/models.dart';
import '../../design/soft_components.dart';
import '../../design/tokens.dart';
import '../../shared/app_page.dart';
import '../../shared/money_text.dart';
import '../../state/app_controller.dart';
import 'package:go_router/go_router.dart';
import '../../core/release_config.dart';
import '../../shared/public_links.dart';
import 'account_actions.dart';
import 'help_sheets.dart';
import 'settings_sheet.dart';

/// One height for every row, so a single line is not squeezed around its icon.
const _rowHeight = 68.0;

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final guest = controller.mode == AppMode.guest,
        profile = controller.profile;
    final config = ReleaseConfig.current;
    const gap = SizedBox(height: FutureMintTokens.sectionGap);
    Widget? tile(IconData icon, {bool danger = false}) =>
        FutureMintTokens.largeText(context)
        ? null
        : IconTile(
            icon: icon,
            color: danger
                ? Theme.of(context).colorScheme.error
                : FutureMintTokens.mint,
          );
    Widget row(
      IconData icon,
      String label,
      VoidCallback? tap, {
      String? subtitle,
      Key? key,
      bool danger = false,
    }) => ListTile(
      key: key,
      minTileHeight: _rowHeight,
      minVerticalPadding: FutureMintTokens.space3,
      leading: tile(icon, danger: danger),
      title: Text(
        label,
        style: danger
            ? TextStyle(color: Theme.of(context).colorScheme.error)
            : null,
      ),
      subtitle: subtitle == null ? null : Text(subtitle),
      onTap: tap,
      trailing: tap == null ? null : const Icon(Icons.chevron_right_rounded),
    );
    return AppPage(
      title: '設定',
      maxWidth: FutureMintTokens.contentNarrow,
      bottomAction: guest && controller.onExit != null
          ? FilledButton(
              onPressed: controller.busy ? null : controller.onExit,
              child: const Text('建立帳號或登入'),
            )
          : null,
      children: [
        GroupedList(
          key: const Key('settings-grouped-surface'),
          footer: guest
              ? '離開或切換帳號後會清除訪客資料。'
              : !controller.canWrite
              ? '目前為唯讀模式，可查看、匯出或刪除帳號。'
              : null,
          children: [
            ListTile(
              minVerticalPadding: FutureMintTokens.space3,
              leading: Image.asset(
                'assets/images/mascot_yellow.webp',
                width: 48,
                height: 48,
                excludeFromSemantics: true,
              ),
              title: Text(guest ? '訪客模式' : controller.accountEmail ?? '已登入帳號'),
              subtitle: Text(
                profile?.accountRole == AccountRole.parent ? '家長' : '孩子',
              ),
            ),
          ],
        ),
        gap,
        GroupedList(
          title: '我的計畫',
          children: [
            row(
              Icons.savings_outlined,
              '預算與目標',
              !controller.canWrite || controller.busy
                  ? null
                  : () async {
                      if (!guest && !await controller.loadFamily()) return;
                      if (context.mounted) context.push('/settings/plan');
                    },
              subtitle: profile == null
                  ? '建立預算與目標'
                  : '每月 ${formatTwd(profile.monthlyBudgetMinor)} · ${profile.goalName}',
            ),
            row(
              Icons.family_restroom_outlined,
              '家庭',
              guest ? null : () => context.push('/settings/family'),
              subtitle: guest ? '登入後可設定' : '只分享摘要，不分享明細',
            ),
            if (!guest) ...[
              if (controller.reminders?.supported == true)
                SwitchListTile(
                  key: const Key('subscription-reminder-toggle'),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: FutureMintTokens.space4,
                    vertical: FutureMintTokens.space1,
                  ),
                  secondary: tile(Icons.notifications_active_outlined),
                  title: const Text('續訂提醒'),
                  subtitle: const Text('續訂前一天早上 9:00 通知，內容不含名稱或金額。'),
                  value: controller.reminders!.enabled,
                  onChanged: controller.busy || !controller.canWrite
                      ? null
                      : controller.setRemindersEnabled,
                ),
              if (controller.reminders?.supported == true &&
                  controller.reminders!.permission == 'denied')
                Padding(
                  key: const Key('subscription-reminder-permission'),
                  padding: const EdgeInsets.fromLTRB(
                    FutureMintTokens.space4,
                    FutureMintTokens.space3,
                    FutureMintTokens.space4,
                    FutureMintTokens.space1,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '通知權限已關閉。請在系統設定允許 FutureMint AI 通知，回到 App 後再啟用提醒；App 內仍可查看提醒。',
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
                ),
            ],
          ],
        ),
        gap,
        GroupedList(
          title: 'AI',
          children: [
            row(
              Icons.auto_awesome_outlined,
              'AI 助理',
              () => context.push('/settings/ai'),
              subtitle: guest
                  ? '登入後可設定'
                  : controller.aiSettingsFailed
                  ? '請重新載入'
                  : controller.isAiEnabled
                  ? '已啟用 · ${controller.activePolicy?.aiDisplayName ?? '系統預設'}'
                  : controller.aiSettings?.activeGiftEnded == true
                  ? '免費體驗已結束'
                  : controller.aiSettings?.activeNeedsReconnect == true
                  ? '需要重新連結'
                  : '尚未啟用',
            ),
          ],
        ),
        gap,
        GroupedList(
          title: '外觀',
          children: [
            for (final (mode, label, icon) in [
              (ThemeMode.system, '跟隨系統', Icons.brightness_auto_outlined),
              (ThemeMode.light, '淺色', Icons.light_mode_outlined),
              (ThemeMode.dark, '深色', Icons.dark_mode_outlined),
            ])
              ListTile(
                minTileHeight: _rowHeight,
                minVerticalPadding: FutureMintTokens.space3,
                leading: tile(icon),
                title: Text(label),
                selected: controller.themeMode == mode,
                trailing: controller.themeMode == mode
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () => controller.setThemeMode(mode),
              ),
          ],
        ),
        gap,
        GroupedList(
          title: '隱私與資料',
          footer:
              '請只記錄自己的預算與消費，避免輸入姓名、學校、帳號或卡號。系統無法辨識所有個資。啟用 AI 後，後端會將記帳文字交給同意頁列出的服務解析，原文不會寫入交易紀錄或一般日誌。',
          children: [
            row(
              Icons.policy_outlined,
              'AI 資料用途',
              guest ? null : () => showAiConsentDisclosure(context),
              key: const Key('settings-ai-consent'),
              subtitle: guest ? '登入後可設定' : null,
            ),
            if (!guest) ...[
              row(
                Icons.download_outlined,
                '匯出我的資料',
                controller.busy ? null : () => exportData(context, controller),
                key: const Key('export-self'),
              ),
              row(
                Icons.verified_user_outlined,
                '年齡與監護狀態',
                controller.busy ? null : controller.onViewEligibility,
              ),
              if (controller.onGuardianWithdrawn != null)
                row(
                  Icons.person_off_outlined,
                  '撤回監護人同意',
                  controller.busy
                      ? null
                      : () async {
                          final confirmed = await showDialog<bool>(
                            context: context,
                            builder: (dialog) => AlertDialog(
                              title: const Text('撤回監護人同意？'),
                              content: const Text(
                                '服務將停止寫入資料，並清除這台裝置的訂閱提醒。家庭分享與監護人同意是不同設定。',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(dialog, false),
                                  child: const Text('取消'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(dialog, true),
                                  child: const Text('撤回'),
                                ),
                              ],
                            ),
                          );
                          if (confirmed == true) {
                            await controller.onGuardianWithdrawn!();
                            if (context.mounted) {
                              Navigator.pop(context);
                            }
                          }
                        },
                  danger: true,
                ),
            ],
            row(
              Icons.privacy_tip_outlined,
              '隱私權政策',
              () => openPublicLink(
                context,
                config.privacyPolicyUri,
                label: '隱私權政策',
              ),
            ),
          ],
        ),
        gap,
        GroupedList(
          title: '說明',
          footer: 'FutureSeed 是教育模擬，使用虛擬資金，不提供真實金融交易或保證報酬，也不構成投資建議。',
          children: [
            row(
              Icons.route_outlined,
              '使用步驟',
              () => showAppWalkthrough(context),
            ),
            row(Icons.help_outline, '常見問題', () => showSupportBot(context)),
            row(
              Icons.support_agent_rounded,
              '聯絡支援',
              () => openPublicLink(context, config.supportUri, label: '聯絡支援'),
            ),
            row(
              Icons.candlestick_chart_outlined,
              '行情資料授權',
              () => showDialog<void>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: const Text('行情資料授權'),
                  content: const SingleChildScrollView(
                    child: SelectableText(
                      '正式盤後行情來源：金融監督管理委員會證券期貨局／臺灣證券交易所。'
                      '資料集：盤後資訊 > 個股日成交資訊（資料集 11549，2017 年釋出；資料日期依畫面標示）。\n\n'
                      '此開放資料依政府資料開放授權條款第 1 版進行公眾釋出；'
                      '使用者於遵守條款各項規定之前提下，得利用之。\n'
                      '資料集：https://data.gov.tw/dataset/11549\n'
                      '授權條款：https://data.gov.tw/license\n\n'
                      '本 App 選取部分標的並計算虛擬練習結果，未獲資料提供機關背書。'
                      '無法取得最新資料時改用固定的教學行情，訪客使用模擬資料，畫面都會標示，不代表即時行情。',
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      child: const Text('關閉'),
                    ),
                  ],
                ),
              ),
            ),
            row(
              Icons.code,
              '開放原始碼授權',
              () => showLicensePage(
                context: context,
                applicationName: 'FutureMint AI',
              ),
            ),
            row(Icons.info_outline, '版本', null, subtitle: appVersion),
          ],
        ),
        if (!guest) ...[
          gap,
          GroupedList(
            title: '帳號',
            children: [
              row(
                Icons.logout,
                '登出',
                controller.busy ? null : controller.onExit,
              ),
              row(
                Icons.delete_outline,
                '刪除帳號與資料',
                controller.busy || !controller.canDeleteAccount
                    ? null
                    : () => deleteAccountDialog(context, controller),
                danger: true,
                key: const Key('delete-account-action'),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
