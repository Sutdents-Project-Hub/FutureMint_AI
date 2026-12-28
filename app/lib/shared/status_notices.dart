import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/models.dart';
import '../design/soft_components.dart';
import '../features/settings/ai_assistant_screen.dart';
import '../features/settings/settings_sheet.dart';
import '../state/app_controller.dart';

/// Shown once on the home page, not on every tab.
class GuestNotice extends StatelessWidget {
  const GuestNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    if (controller.mode != AppMode.guest) return const SizedBox.shrink();
    return NoticeCard(
      icon: Icons.person_outline_rounded,
      title: '訪客資料不會儲存',
      message: '關閉 App 後會清除',
      actionLabel: controller.onExit == null ? null : '登入',
      onAction: controller.busy ? null : controller.onExit,
    );
  }
}

/// Shown on pages that can use AI while consent is missing or AI is unavailable.
class AiConsentNotice extends StatelessWidget {
  const AiConsentNotice({super.key = const Key('ai-consent-notice')});

  static bool shouldShow(AppController controller) =>
      controller.mode == AppMode.authenticated &&
      (!controller.aiConsent.granted || !controller.aiAvailable);

  void _openAiSettings(BuildContext context, {bool toChatGpt = false}) {
    final path = toChatGpt ? '/settings/ai/chatgpt' : '/settings/ai';
    if (GoRouter.maybeOf(context) != null) {
      context.push(path);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            toChatGpt ? const AiChatGptScreen() : const AiAssistantScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    if (!shouldShow(controller)) {
      return const SizedBox.shrink();
    }
    final settings = controller.aiSettings;
    final canChooseOther = controller.canWrite && settings?.allowed == true;

    if (settings?.activeGiftEnded == true) {
      return NoticeCard(
        icon: Icons.auto_awesome_outlined,
        title: '免費 AI 體驗已結束',
        message: '手動功能照常使用',
        actionLabel: canChooseOther ? '選擇其他方式' : null,
        onAction: canChooseOther ? () => _openAiSettings(context) : null,
      );
    }

    if (settings?.activeNeedsReconnect == true) {
      final canReconnect = canChooseOther && controller.canLinkChatGpt;
      return NoticeCard(
        icon: Icons.link_off_rounded,
        tone: NoticeTone.warning,
        title: 'ChatGPT 需要重新連結',
        message: '手動功能照常使用',
        actionLabel: canReconnect
            ? '重新連結'
            : canChooseOther
            ? '選擇其他方式'
            : null,
        onAction: canChooseOther
            ? () => _openAiSettings(context, toChatGpt: canReconnect)
            : null,
      );
    }

    if (!controller.aiAvailable) {
      return NoticeCard(
        icon: Icons.auto_awesome_outlined,
        title: controller.aiSettingsFailed ? 'AI 設定載入失敗' : 'AI 暫時無法使用',
        message: '手動功能照常使用',
        actionLabel: controller.aiSettingsFailed
            ? '前往設定'
            : (canChooseOther ? '選擇其他方式' : null),
        onAction: controller.aiSettingsFailed || canChooseOther
            ? () => _openAiSettings(context)
            : null,
      );
    }

    return NoticeCard(
      icon: Icons.auto_awesome_outlined,
      title: 'AI 尚未啟用',
      message: '手動功能照常使用',
      actionLabel: '查看資料用途',
      onAction: () => showAiConsentDisclosure(context),
    );
  }
}
