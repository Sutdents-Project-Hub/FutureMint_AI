import 'package:flutter/material.dart';

import '../../design/soft_components.dart';
import '../../design/tokens.dart';

Future<void> showAppWalkthrough(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => const _WalkthroughSheet(),
    );

Future<void> showSupportBot(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => const _SupportBotSheet(),
);

class _WalkthroughSheet extends StatelessWidget {
  const _WalkthroughSheet();

  @override
  Widget build(BuildContext context) => const _HelpFrame(
    title: '四步開始使用',
    children: [
      _Step(
        index: 1,
        icon: Icons.edit_note_rounded,
        title: '輸入一筆',
        body: '用一句話輸入已發生的收入、支出或訂閱。',
      ),
      _Step(
        index: 2,
        icon: Icons.rule_rounded,
        title: '確認 AI 草稿',
        body: '檢查金額、日期與需要／想要建議，再由你決定是否保存。',
      ),
      _Step(
        index: 3,
        icon: Icons.analytics_outlined,
        title: '先看分析',
        body: '從紀錄頁觀察收支、固定成本與自己的選擇模式。',
      ),
      _Step(
        index: 4,
        icon: Icons.trending_up_rounded,
        title: '把省下的錢放進時間',
        body: '比較三種模擬的成長路徑，搭配教材看懂曲線與風險。',
      ),
    ],
  );
}

class _SupportBotSheet extends StatelessWidget {
  const _SupportBotSheet();

  static const _answers = {
    '如何記帳？': '到「記一筆」輸入已發生的交易，確認 AI 草稿後才會保存。',
    '資料存在哪？': '訪客資料只留在這次使用期間；登入後依帳號保存。本服務不串接銀行或付款。',
    '訂閱提醒怎麼看？': '提醒是請你檢查使用頻率、重複方案與續訂日，不會直接判定為浪費。',
    '模擬投資是真的嗎？': '不是。三條曲線使用固定的模擬報酬，只用來理解時間、紀律與風險。',
    'AI 沒有回應': '請確認網路後再試一次。沒有 AI 時，仍可手動記帳與閱讀教材。',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _HelpFrame(
      title: '常見問題',
      children: [
        GroupedList(
          footer: '回答是固定內容，不會讀取你的交易明細。',
          children: [
            // The answer opens right under its question, so it is never below
            // the fold.
            for (final MapEntry(key: question, value: answer)
                in _answers.entries)
              ExpansionTile(
                title: Text(question),
                shape: const Border(),
                collapsedShape: const Border(),
                tilePadding: const EdgeInsets.symmetric(
                  horizontal: FutureMintTokens.space4,
                ),
                childrenPadding: const EdgeInsets.fromLTRB(
                  FutureMintTokens.space4,
                  0,
                  FutureMintTokens.space4,
                  FutureMintTokens.space4,
                ),
                expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    answer,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

class _HelpFrame extends StatelessWidget {
  const _HelpFrame({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        FutureMintTokens.space5,
        FutureMintTokens.space1,
        FutureMintTokens.space5,
        FutureMintTokens.space6 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: FutureMintTokens.space5),
              ...children,
            ],
          ),
        ),
      ),
    ),
  );
}

class _Step extends StatelessWidget {
  const _Step({
    required this.index,
    required this.icon,
    required this.title,
    required this.body,
  });

  final int index;
  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: FutureMintTokens.space4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IconTile(icon: icon, color: FutureMintTokens.mint),
        const SizedBox(width: FutureMintTokens.space3),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$index. $title',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: FutureMintTokens.space1),
              Text(body),
            ],
          ),
        ),
      ],
    ),
  );
}
