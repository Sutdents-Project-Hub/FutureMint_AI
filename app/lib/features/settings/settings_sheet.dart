import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../design/tokens.dart';
import '../../shared/public_links.dart';
import '../../state/app_controller.dart';

Future<void> showAiConsentDisclosure(BuildContext context) => showDialog<void>(
  context: context,
  builder: (_) => ChangeNotifierProvider.value(
    value: context.read<AppController>(),
    child: Consumer<AppController>(
      builder: (dialogContext, controller, _) => AlertDialog(
        key: const Key('ai-consent-disclosure'),
        title: const Text('啟用 AI 前的資料說明'),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
        actionsPadding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _AiDisclosureSection(
                  title: '使用哪個 AI',
                  children: [
                    if (controller.activePolicy != null) ...[
                      Text('第三方服務：${controller.activePolicy!.aiDisplayName}。'),
                      Text(
                        '資料接收方：${controller.activePolicy!.dataRecipients.join('、')}。',
                      ),
                    ] else
                      const Text('等待供應商資料載入。'),
                    if (controller.activePolicy?.model != null) ...[
                      Text('請求模型：${controller.activePolicy!.model}。'),
                      Text(
                        '模型 ID 不代表已驗證上游模型權重。',
                        style: Theme.of(dialogContext).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: FutureMintTokens.space5),
                const _AiDisclosureSection(
                  title: '會傳送哪些資料',
                  children: [
                    Text('依使用的功能，後端會傳送你主動輸入的記帳文字、事件分類與是否設定目標等摘要，以及教練提問。'),
                    Text('AI 協助解析記帳與選擇金融教育主題；課程與教練回覆使用固定教育內容。'),
                    Text('請勿輸入帳號、聯絡方式或其他敏感資訊。'),
                  ],
                ),
                const SizedBox(height: FutureMintTokens.space5),
                _AiDisclosureSection(
                  title: '目前啟用狀態',
                  children: [
                    if (controller.activePolicy == null ||
                        !controller.activePolicy!.reviewed)
                      const Text('供應商資料暫時無法載入，請重新連線後再決定。'),
                    Text(
                      controller.activePolicy?.dataTerms ??
                          '供應商、資料保留與處理地區等條件載入後，才可啟用第三方 AI。',
                    ),
                  ],
                ),
                const SizedBox(height: FutureMintTokens.space3),
                TextButtonTheme(
                  data: TextButtonThemeData(
                    style:
                        (Theme.of(dialogContext).textButtonTheme.style ??
                                const ButtonStyle())
                            .copyWith(
                              padding: const WidgetStatePropertyAll(
                                EdgeInsets.only(right: 12),
                              ),
                              minimumSize: const WidgetStatePropertyAll(
                                Size(48, 48),
                              ),
                              alignment: Alignment.centerLeft,
                            ),
                  ),
                  child: const SizedBox(
                    key: Key('ai-disclosure-links'),
                    width: double.infinity,
                    child: PrivacySupportLinks(),
                  ),
                ),
                const SizedBox(height: FutureMintTokens.space5),
                const _AiDisclosureSection(
                  title: '你的選擇',
                  children: [
                    Text('不會傳送你的密碼。AI 可能出錯，請確認回覆。'),
                    Text(
                      '你可以拒絕，預算、紀錄、FutureSeed 與虛擬投資等非 AI 功能仍可使用；之後也可在設定隨時撤回。',
                    ),
                  ],
                ),
                if (controller.activePolicy != null) ...[
                  const SizedBox(height: FutureMintTokens.space3),
                  ExpansionTile(
                    key: const Key('ai-disclosure-details'),
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: const EdgeInsets.only(bottom: 12),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    title: const Text('詳細資訊'),
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '同意版本：${controller.activePolicy!.aiPolicyVersion}',
                          style: Theme.of(dialogContext).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ],
                if (controller.errorMessage != null) ...[
                  const SizedBox(height: FutureMintTokens.space3),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      controller.errorMessage!,
                      style: TextStyle(
                        color: Theme.of(dialogContext).colorScheme.error,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(controller.aiConsent.granted ? '關閉' : '暫不啟用'),
          ),
          if (controller.aiConsent.granted)
            TextButton(
              key: const Key('revoke-ai-consent'),
              onPressed: controller.busy
                  ? null
                  : () async {
                      if (await controller.revokeAiConsent() &&
                          dialogContext.mounted) {
                        Navigator.pop(dialogContext);
                      }
                    },
              child: const Text('撤回 AI 同意'),
            )
          else
            FilledButton(
              key: const Key('enable-ai-consent'),
              onPressed:
                  controller.busy ||
                      !controller.canWrite ||
                      !controller.aiAvailable ||
                      !controller.canManageAiConsent ||
                      (controller.activePolicy == null ||
                          !controller.activePolicy!.reviewed)
                  ? null
                  : () async {
                      final enabled = await controller.updateAiConsent(true);
                      if (enabled && dialogContext.mounted) {
                        Navigator.of(dialogContext).pop();
                      }
                    },
              child: const Text('同意並啟用'),
            ),
        ],
      ),
    ),
  ),
);

class _AiDisclosureSection extends StatelessWidget {
  const _AiDisclosureSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: Theme.of(
          context,
        ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: FutureMintTokens.space2),
      DefaultTextStyle.merge(
        style: const TextStyle(height: 1.5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var index = 0; index < children.length; index++) ...[
              if (index > 0) const SizedBox(height: FutureMintTokens.space2),
              children[index],
            ],
          ],
        ),
      ),
    ],
  );
}
