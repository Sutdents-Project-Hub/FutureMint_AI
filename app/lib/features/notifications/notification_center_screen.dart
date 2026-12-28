import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/app_router.dart';
import '../../core/models.dart';
import '../../design/soft_components.dart';
import '../../design/tokens.dart';
import '../../shared/app_page.dart';
import '../../shared/money_text.dart';
import '../../state/app_controller.dart';
import '../../shared/text_wrap.dart';

class NotificationCenterScreen extends StatelessWidget {
  const NotificationCenterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final notices =
        context.watch<AppController>().insights?.notices ??
        const <InsightNotice>[];
    return AppPage(
      title: '提醒',
      maxWidth: FutureMintTokens.contentReading,
      children: [
        if (notices.isEmpty)
          const SoftCard(
            key: Key('notifications-empty'),
            borderWidth: 1,
            child: EmptyState(
              image: 'assets/images/crew_all_clear.webp',
              title: '目前沒有提醒',
              message: '有需要留意的地方，會出現在這裡。',
            ),
          )
        else
          GroupedList(
            footer: '提醒只是請你檢查一下，不代表一定要改。',
            dividerIndent:
                FutureMintTokens.space4 + 44 + FutureMintTokens.space3,
            children: [
              for (final notice in notices) _NoticeRow(notice: notice),
            ],
          ),
      ],
    );
  }
}

/// Severity shown as an icon and a word, never colour alone.
({String label, IconData icon, Color color}) _levelStyle(
  BuildContext context,
  InsightLevel level,
) => switch (level) {
  InsightLevel.attention => (
    label: '需要留意',
    icon: Icons.priority_high_rounded,
    color: FutureMintTokens.isDark(context)
        ? FutureMintTokens.sun
        : FutureMintTokens.amber,
  ),
  InsightLevel.positive => (
    label: '做得好',
    icon: Icons.check_circle_outline_rounded,
    color: FutureMintTokens.positiveInk(context),
  ),
  InsightLevel.info => (
    label: '小提醒',
    icon: Icons.info_outline_rounded,
    color: FutureMintTokens.accentInk(context, FutureMintTokens.skyInk),
  ),
};

class _NoticeRow extends StatelessWidget {
  const _NoticeRow({required this.notice});
  final InsightNotice notice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final level = _levelStyle(context, notice.level);
    final tileColor = switch (notice.level) {
      InsightLevel.attention => FutureMintTokens.orange,
      InsightLevel.positive => FutureMintTokens.positive,
      InsightLevel.info => FutureMintTokens.sky,
    };
    final icon = switch (notice.kind) {
      InsightKind.subscription => Icons.autorenew_rounded,
      InsightKind.spending => Icons.donut_small_rounded,
      InsightKind.saving => Icons.savings_rounded,
      InsightKind.learning => Icons.school_outlined,
    };
    final amount = notice.amountMinor == null
        ? null
        : MoneyText(notice.amountMinor!, style: theme.textTheme.titleMedium);
    return Semantics(
      button: true,
      child: InkWell(
        onTap: () => openAppPath(context, notice.actionPath),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 72),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              FutureMintTokens.space4,
              FutureMintTokens.space4,
              FutureMintTokens.space2,
              FutureMintTokens.space4,
            ),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.topCenter,
                    child: IconTile(icon: icon, color: tileColor),
                  ),
                  const SizedBox(width: FutureMintTokens.space3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(level.icon, size: 14, color: level.color),
                            const SizedBox(width: FutureMintTokens.space1),
                            Flexible(
                              child: Text(
                                level.label,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: level.color,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: FutureMintTokens.space1),
                        Text(
                          noOrphan(notice.title),
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: FutureMintTokens.space1),
                        Text(
                          noOrphan(notice.message),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (amount != null) ...[
                          const SizedBox(height: FutureMintTokens.space2),
                          amount,
                        ],
                      ],
                    ),
                  ),
                  // Only the arrow sits on the right, centred on the row.
                  Align(
                    child: Icon(
                      Icons.chevron_right_rounded,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
