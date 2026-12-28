import 'auth_page.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../design/soft_components.dart';
import '../../design/tokens.dart';
import '../../state/session_controller.dart';
import 'account_safety_actions.dart';

class EmailVerificationScreen extends StatelessWidget {
  const EmailVerificationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    final email = session.account?.email ?? '你的電子郵件';
    final theme = Theme.of(context);
    return AuthPage(
      artwork: 'assets/images/crew_mail.webp',
      bottomAction: FilledButton.icon(
        onPressed: session.busy ? null : session.refreshEmailVerification,
        icon: const Icon(Icons.verified_outlined),
        label: Text(session.busy ? '正在確認…' : '我已完成驗證'),
      ),
      children: [
        SoftCard(
          borderWidth: 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '請先驗證你的電子郵件',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: FutureMintTokens.space2),
              Text(
                '請查看 $email 的驗證信。若未收到，可重新寄送；完成信件中的步驟後，回到 App 按「我已完成驗證」。',
                textAlign: TextAlign.center,
              ),
              if (session.message != null) ...[
                const SizedBox(height: FutureMintTokens.space3),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    session.message!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              ],
              if (session.notice != null) ...[
                const SizedBox(height: FutureMintTokens.space3),
                Semantics(
                  liveRegion: true,
                  child: Text(session.notice!, textAlign: TextAlign.center),
                ),
              ],

              const SizedBox(height: FutureMintTokens.space3),
              OutlinedButton.icon(
                onPressed: session.busy
                    ? null
                    : session.requestEmailVerification,
                icon: const Icon(Icons.forward_to_inbox_outlined),
                label: const Text('重新寄驗證信'),
              ),
            ],
          ),
        ),
        const SizedBox(height: FutureMintTokens.sectionGap),
        AccountSafetyActions(session: session),
      ],
    );
  }
}
