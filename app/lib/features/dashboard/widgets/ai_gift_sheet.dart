import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/ai_settings.dart';
import '../../../design/tokens.dart';
import '../../../shared/date_text.dart';
import '../../../state/app_controller.dart';

Future<bool?> showAiGiftNotice(
  BuildContext context, {
  required AppController controller,
  required AiGift gift,
}) {
  final wide =
      MediaQuery.sizeOf(context).width >= FutureMintTokens.railBreakpoint;
  final reducedMotion = MediaQuery.disableAnimationsOf(context);
  Widget wrap(BuildContext modalContext) => ChangeNotifierProvider.value(
    value: controller,
    child: _AiGiftModalSurface(gift: gift, isDialog: wide),
  );

  if (!wide) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      sheetAnimationStyle: reducedMotion ? AnimationStyle.noAnimation : null,
      builder: wrap,
    );
  }

  if (reducedMotion) {
    return showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black54,
      transitionDuration: Duration.zero,
      pageBuilder: (dialogContext, _, _) => wrap(dialogContext),
    );
  }
  return showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: wrap,
  );
}

class _AiGiftModalSurface extends StatelessWidget {
  const _AiGiftModalSurface({required this.gift, required this.isDialog});

  final AiGift gift;
  final bool isDialog;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final pad = size.width < 360
        ? FutureMintTokens.space4
        : FutureMintTokens.space5;
    final body = _AiGiftContent(gift: gift, padding: pad);
    if (!isDialog) {
      return ConstrainedBox(
        key: const Key('ai-gift-bottom-sheet'),
        constraints: BoxConstraints(maxHeight: size.height * 0.88),
        child: SafeArea(top: false, child: body),
      );
    }
    return Dialog(
      key: const Key('ai-gift-dialog'),
      insetPadding: EdgeInsets.all(pad),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 440,
          maxHeight: size.height - pad * 2,
        ),
        child: body,
      ),
    );
  }
}

class _AiGiftContent extends StatelessWidget {
  const _AiGiftContent({required this.gift, required this.padding});

  final AiGift gift;
  final double padding;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final theme = Theme.of(context);
    final consented = controller.aiConsent.granted;
    // The settings can change while this notice is open.
    final usable = controller.aiSettings?.giftUsable == true;
    final endDate = formatTaipeiMonthDay(gift.endsAt);
    final title = gift.days == 30
        ? '送你 1 個月 AI 免費使用'
        : '送你 ${gift.days} 天 AI 免費使用';
    final mascotSize = FutureMintTokens.largeText(context) ? 72.0 : 96.0;

    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Padding(
        key: const Key('ai-gift-notice'),
        padding: EdgeInsets.all(padding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image.asset(
                      'assets/images/mascot_trio.webp',
                      width: mascotSize,
                      height: mascotSize,
                      fit: BoxFit.contain,
                      excludeFromSemantics: true,
                    ),
                    const SizedBox(height: FutureMintTokens.space3),
                    Text(
                      '慶祝 FutureMint AI 上架',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: FutureMintTokens.brandInk(context),
                      ),
                    ),
                    const SizedBox(height: FutureMintTokens.space2),
                    Semantics(
                      header: true,
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall,
                      ),
                    ),
                    const SizedBox(height: FutureMintTokens.space3),
                    Text(
                      '即日起到 $endDate，記帳整理、學習建議和問答都能直接用，不用設定金鑰。',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: FutureMintTokens.space3),
                    Text(
                      '啟用前會先說明資料用途，由你決定。到期後，手動記帳和教材照常使用。',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: FutureMintTokens.space4),
            if (consented || !usable)
              FilledButton(
                key: const Key('ai-gift-start'),
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(
                  usable ? '開始使用' : '知道了',
                  textAlign: TextAlign.center,
                ),
              )
            else ...[
              FilledButton(
                key: const Key('ai-gift-enable'),
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('啟用 AI', textAlign: TextAlign.center),
              ),
              const SizedBox(height: FutureMintTokens.space2),
              OutlinedButton(
                key: const Key('ai-gift-later'),
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('稍後再說', textAlign: TextAlign.center),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
