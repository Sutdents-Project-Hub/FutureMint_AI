import 'dart:async';

import 'package:flutter/material.dart';
import '../../core/release_config.dart';
import '../../state/session_controller.dart';
import '../../design/soft_components.dart';
import '../../design/tokens.dart';
import '../../shared/public_links.dart';
import '../settings/help_sheets.dart';

Future<void> showSessionDeleteAccount(
  BuildContext context,
  SessionController session,
) async {
  final password = TextEditingController(),
      confirmation = TextEditingController();
  var busy = false;
  String? error;
  final route = DialogRoute<void>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        title: const Text('刪除帳號'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (session.status == SessionStatus.verificationRequired)
                const Text('尚未驗證的帳號也可以刪除。'),
              const Text('帳號與目前資料庫中的個人資料將永久刪除。請輸入目前密碼及「刪除帳號」確認。'),
              const SizedBox(height: 12),
              TextField(
                controller: password,
                obscureText: true,
                enableSuggestions: false,
                autofillHints: const [AutofillHints.password],
                autocorrect: false,
                onChanged: (_) => update(() {}),
                decoration: const InputDecoration(labelText: '目前密碼'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: confirmation,
                onChanged: (_) => update(() {}),
                decoration: const InputDecoration(labelText: '輸入「刪除帳號」確認'),
              ),
              if (error != null) ...[
                const SizedBox(height: FutureMintTokens.cardGap),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(dialog),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed:
                busy ||
                    password.text.isEmpty ||
                    confirmation.text.trim() != '刪除帳號'
                ? null
                : () async {
                    update(() {
                      busy = true;
                      error = null;
                    });
                    try {
                      await session.deleteAccount(password.text);
                      if (dialog.mounted) Navigator.pop(dialog);
                    } catch (_) {
                      if (dialog.mounted) {
                        update(() {
                          busy = false;
                          error = session.message ?? '帳號尚未刪除，請再試一次。';
                        });
                      }
                    }
                  },
            child: Text(busy ? '正在刪除…' : '永久刪除帳號'),
          ),
        ],
      ),
    ),
  );
  // `completed` also fires when the navigator is torn down with the dialog open.
  unawaited(Navigator.of(context, rootNavigator: true).push(route));
  await route.completed;
  password.dispose();
  confirmation.dispose();
}

class AccountSafetyActions extends StatelessWidget {
  const AccountSafetyActions({super.key, required this.session});
  final SessionController session;
  @override
  Widget build(BuildContext context) {
    final config = ReleaseConfig.current;
    final danger = FutureMintTokens.dangerInk(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupedList(
          title: '支援與隱私',
          children: [
            ListTile(
              leading: const Icon(Icons.privacy_tip_outlined),
              title: const Text('隱私權政策'),
              onTap: () => openPublicLink(
                context,
                config.privacyPolicyUri,
                label: '隱私權政策',
              ),
            ),
            ListTile(
              leading: const Icon(Icons.support_agent_outlined),
              title: const Text('聯絡支援'),
              onTap: () =>
                  openPublicLink(context, config.supportUri, label: '支援頁面'),
            ),
            ListTile(
              leading: const Icon(Icons.help_outline_rounded),
              title: const Text('使用說明與協助'),
              onTap: () => showSupportBot(context),
            ),
          ],
        ),
        const SizedBox(height: FutureMintTokens.sectionGap),
        GroupedList(
          title: '帳號安全',
          children: [
            ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('登出'),
              enabled: !session.busy,
              onTap: session.logout,
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('刪除這個帳號'),
              textColor: danger,
              iconColor: danger,
              enabled: !session.busy && session.hasActiveToken,
              onTap: () => showSessionDeleteAccount(context, session),
            ),
          ],
        ),
      ],
    );
  }
}
