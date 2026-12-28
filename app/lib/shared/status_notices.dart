import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/models.dart';
import '../design/soft_components.dart';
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

/// Shown on pages that can use AI while consent is missing.
class AiConsentNotice extends StatelessWidget {
  const AiConsentNotice({super.key = const Key('ai-consent-notice')});

  static bool shouldShow(AppController controller) =>
      controller.mode == AppMode.authenticated && !controller.aiConsent.granted;

  @override
  Widget build(BuildContext context) {
    if (!shouldShow(context.watch<AppController>())) {
      return const SizedBox.shrink();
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
