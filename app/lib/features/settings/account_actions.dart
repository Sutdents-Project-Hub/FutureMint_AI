import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../export/export_plaintext.dart';
import '../../design/tokens.dart';
import '../../state/app_controller.dart';

Future<void> exportData(BuildContext context, AppController controller) async {
  final data = await controller.exportSelf();
  if (data == null || !context.mounted) return;
  final text = const JsonEncoder.withIndent('  ').convert(data);
  await showDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('匯出自己的資料'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 420),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('這是含個人紀錄的純文字 JSON。分享或儲存前請自行確認內容及存放位置。'),
              SelectableText(text),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: const Text('關閉'),
        ),
        FilledButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: text));
          },
          child: const Text('複製 JSON'),
        ),
        if (kIsWeb)
          TextButton(
            onPressed: () => downloadJson(text),
            child: const Text('下載 JSON 檔案'),
          ),
        if (!kIsWeb &&
            {
              TargetPlatform.iOS,
              TargetPlatform.android,
            }.contains(defaultTargetPlatform))
          TextButton(
            onPressed: () async {
              try {
                await const MethodChannel(
                  'futuremint/subscription-reminders',
                ).invokeMethod<void>('shareExport', {'text': text});
              } catch (_) {
                if (dialog.mounted) {
                  ScaffoldMessenger.of(dialog).showSnackBar(
                    const SnackBar(content: Text('無法分享，請改用複製 JSON。')),
                  );
                }
              }
            },
            child: const Text('分享／儲存檔案'),
          ),
      ],
    ),
  );
}

Future<void> deleteAccountDialog(
  BuildContext sheetContext,
  AppController controller,
) async {
  final password = TextEditingController();
  final confirmation = TextEditingController();
  var deleting = false;
  String? actionError;
  await showDialog<void>(
    context: sheetContext,
    builder: (dialogContext) => _SettingsDialogBody(
      controllers: [password, confirmation],
      builder: (context, setDialogState) {
        final ready =
            password.text.isNotEmpty && confirmation.text.trim() == '刪除帳號';
        return AlertDialog(
          key: const Key('delete-account-dialog'),
          title: const Text('刪除帳號'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '此操作會立即刪除 FutureMint 目前資料庫中的帳號、預算、紀錄、課程、虛擬投資與家庭關聯，之後無法由 App 復原。正式服務仍須另行公布備份與第三方服務的保留、刪除期限。',
                  ),
                  const SizedBox(height: FutureMintTokens.space3),
                  TextField(
                    key: const Key('delete-account-password'),
                    controller: password,
                    obscureText: true,
                    enableSuggestions: false,
                    autocorrect: false,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: const InputDecoration(
                      labelText: '目前密碼',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: FutureMintTokens.space3),
                  TextField(
                    key: const Key('delete-account-confirmation'),
                    controller: confirmation,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: const InputDecoration(
                      labelText: '輸入「刪除帳號」確認',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (actionError != null) ...[
                    const SizedBox(height: FutureMintTokens.space2),
                    Text(
                      actionError!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: deleting
                  ? null
                  : () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            FilledButton.icon(
              key: const Key('confirm-delete-account'),
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
                foregroundColor: Theme.of(context).colorScheme.onError,
              ),
              onPressed: !ready || deleting || !controller.canDeleteAccount
                  ? null
                  : () async {
                      setDialogState(() {
                        deleting = true;
                        actionError = null;
                      });
                      final deleted = await controller.deleteAccount(
                        password.text,
                      );
                      if (!dialogContext.mounted) return;
                      if (deleted) {
                        Navigator.of(dialogContext).pop();
                        if (sheetContext.mounted &&
                            Navigator.canPop(sheetContext)) {
                          Navigator.of(sheetContext).pop();
                        }
                      } else {
                        setDialogState(() {
                          deleting = false;
                          actionError =
                              controller.errorMessage ?? '帳號尚未刪除，請確認目前密碼後再試一次。';
                          controller.clearMessages();
                        });
                      }
                    },
              icon: const Icon(Icons.delete_forever_outlined),
              label: Text(deleting ? '正在刪除…' : '永久刪除帳號'),
            ),
          ],
        );
      },
    ),
  );
}

// A dialog's popped Future resolves while its reverse transition is running.
// Release field controllers when the dialog subtree actually unmounts.
class _SettingsDialogBody extends StatefulWidget {
  const _SettingsDialogBody({required this.controllers, required this.builder});

  final List<TextEditingController> controllers;
  final StatefulWidgetBuilder builder;

  @override
  State<_SettingsDialogBody> createState() => _SettingsDialogBodyState();
}

class _SettingsDialogBodyState extends State<_SettingsDialogBody> {
  @override
  void dispose() {
    for (final controller in widget.controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, setState);
}
