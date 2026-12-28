import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../design/soft_components.dart';
import '../../design/tokens.dart';
import '../../shared/app_page.dart';
import '../../shared/category_style.dart';
import '../../shared/money_text.dart';
import '../../shared/status_notices.dart';
import '../../state/app_controller.dart';
import 'draft_editor.dart';

const _examples = ['今天買珍奶 75', '打工薪水 1500', 'Netflix 390 四個人分'];
const _maxInputLength = 500;

class CaptureScreen extends StatefulWidget {
  const CaptureScreen({super.key});

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends State<CaptureScreen> {
  final inputController = TextEditingController();
  final _focusNode = FocusNode();
  final _scrollController = ScrollController();
  final _draftKey = GlobalKey();
  final _editorKeys = <String, GlobalKey<DraftEditorState>>{};
  String? _dismissedSavedId;

  /// The input text the current drafts came from.
  String? _draftText;

  /// Part of this batch is saved, so reading the same text again would record
  /// it twice.
  bool _batchPartlySaved = false;

  @override
  void initState() {
    super.initState();
    inputController.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    inputController
      ..removeListener(_onTextChanged)
      ..dispose();
    _focusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onTextChanged() => setState(() {});

  Future<void> _parse(AppController controller) async {
    if (controller.busy) return;
    final text = inputController.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('請先輸入一筆收入、支出或訂閱。')));
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    if (controller.captureResult != null &&
        (_batchPartlySaved || controller.hasUnconfirmedDraft)) {
      _showDraft();
      return;
    }
    if (!await controller.parseCapture(text)) return;
    _draftText = text;
    _batchPartlySaved = false;
    _showDraft();
  }

  void _manual(AppController controller) {
    if (controller.busy || controller.hasUnconfirmedDraft) return;
    FocusManager.instance.primaryFocus?.unfocus();
    _draftText = inputController.text.trim();
    _batchPartlySaved = false;
    controller.startManualCapture();
    _showDraft();
  }

  Future<void> _save(AppController controller, CaptureDraft draft) async {
    final saved = await controller.saveDraft(draft);
    if (!mounted || !saved) return;
    HapticFeedback.lightImpact();
    // Keep anything typed after these drafts were made: it is not saved yet.
    if (inputController.text.trim() == _draftText) inputController.clear();
    if (controller.captureResult == null) {
      _batchPartlySaved = false;
      _scrollToTop();
      return;
    }
    setState(() => _batchPartlySaved = true);
    _showDraft();
  }

  void _scrollToTop() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.animateTo(
        0,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _showDraft() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final draftContext = _draftKey.currentContext;
      if (draftContext != null) {
        Scrollable.ensureVisible(
          draftContext,
          alignment: 0,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 200),
        );
      }
    });
  }

  GlobalKey<DraftEditorState> _editorKey(String draftId) =>
      _editorKeys.putIfAbsent(draftId, () => GlobalKey<DraftEditorState>());

  void _recordAnother(MoneyEvent saved) {
    setState(() => _dismissedSavedId = saved.id);
    _focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final result = controller.captureResult;
    final saved = controller.lastSavedEvent;
    final drafts = result?.drafts ?? const <CaptureDraft>[];
    final hasDrafts = drafts.isNotEmpty;
    final aiEnabled = controller.isAiEnabled;
    final showSaved =
        saved != null && result == null && saved.id != _dismissedSavedId;
    final showEmpty =
        !hasDrafts &&
        !showSaved &&
        inputController.text.isEmpty &&
        result?.rejectedReason == null &&
        result?.clarificationQuestion == null;
    const gap = SizedBox(height: FutureMintTokens.cardGap);

    return AppPage(
      title: '記一筆',
      root: true,
      maxWidth: FutureMintTokens.contentNarrow,
      scrollController: _scrollController,
      bottomAction: _bottomAction(controller, drafts),
      children: [
        if (AiConsentNotice.shouldShow(controller)) ...[
          const AiConsentNotice(),
          gap,
        ],
        if (!controller.canWrite) ...[
          const NoticeCard(
            tone: NoticeTone.warning,
            title: '目前是唯讀模式',
            message: '完成年齡與監護人確認後，才能新增紀錄。',
          ),
          gap,
        ],
        if (showSaved) ...[
          _SavedCard(
            event: saved,
            onAnother: () => _recordAnother(saved),
            onRecords: () => context.go('/records'),
          ),
          gap,
        ],
        if (controller.canWrite)
          _animatedHint(
            context,
            animate: !hasDrafts,
            child: showEmpty
                ? _EmptyHint(
                    aiEnabled: aiEnabled,
                    giftEnded: controller.aiSettings?.activeGiftEnded == true,
                    needsReconnect:
                        controller.aiSettings?.activeNeedsReconnect == true,
                  )
                : const SizedBox(width: double.infinity),
          ),
        if (controller.canWrite && aiEnabled) ...[
          _InputCard(
            controller: inputController,
            focusNode: _focusNode,
            busy: controller.busy,
            showReparse:
                hasDrafts &&
                !_batchPartlySaved &&
                !controller.hasUnconfirmedDraft,
            onSubmit: () => _parse(controller),
          ),
          const SizedBox(height: FutureMintTokens.space3),
          _ExampleChips(
            busy: controller.busy,
            onPick: (text) {
              inputController.text = text;
              inputController.selection = TextSelection.collapsed(
                offset: text.length,
              );
            },
          ),
        ],
        if (result?.rejectedReason != null) ...[
          gap,
          NoticeCard(
            tone: NoticeTone.warning,
            icon: Icons.do_not_disturb_alt_rounded,
            title: result!.rejectedReason!,
          ),
        ],
        if (result?.clarificationQuestion != null) ...[
          gap,
          NoticeCard(
            icon: Icons.help_outline_rounded,
            title: result!.clarificationQuestion!,
          ),
        ],
        for (var index = 0; index < drafts.length; index++) ...[
          SizedBox(
            height: index == 0
                ? FutureMintTokens.sectionGap
                : FutureMintTokens.cardGap,
          ),
          KeyedSubtree(
            key: index == 0
                ? const Key('capture-draft-focus')
                : ValueKey('capture-draft-$index'),
            child: KeyedSubtree(
              key: index == 0 ? _draftKey : null,
              child: _withBatchNotice(
                index == 0 && _batchPartlySaved ? saved : null,
                drafts.length,
                DraftEditor(
                  key: _editorKey(drafts[index].draftId),
                  draft: drafts[index],
                  busy: controller.busy,
                  unconfirmed: controller.isUnconfirmed(drafts[index]),
                  showSubmitButton: drafts.length > 1,
                  onConfirm: (draft) => _save(controller, draft),
                  onDiscard: () =>
                      controller.discardDraft(drafts[index].draftId),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  /// Says what was just saved and what is left. It stays inline because a
  /// snack bar would cover the pinned save button for the next draft.
  Widget _withBatchNotice(MoneyEvent? saved, int left, Widget editor) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (saved != null) ...[
        NoticeCard(
          key: const Key('capture-batch-notice'),
          tone: NoticeTone.success,
          title:
              '已記下 ${saved.merchant ?? categoryLabel(saved.category)} '
              '${formatTwd(saved.effectiveAmountMinor)}',
          message: '還有 $left 筆待確認，儲存或捨棄後就能整理新的內容。',
        ),
        const SizedBox(height: FutureMintTokens.cardGap),
      ],
      editor,
    ],
  );

  /// Fades the hint away while typing. It collapses instantly once a draft
  /// exists so the scroll to the draft is measured against its final spot.
  Widget _animatedHint(
    BuildContext context, {
    required bool animate,
    required Widget child,
  }) {
    if (!animate || MediaQuery.disableAnimationsOf(context)) return child;
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: child,
    );
  }

  Widget? _bottomAction(AppController controller, List<CaptureDraft> drafts) {
    if (!controller.canWrite) return null;
    final busy = controller.busy;
    if (drafts.length == 1) {
      final editor = _editorKey(drafts.single.draftId);
      return FilledButton(
        key: const Key('capture-confirm'),
        onPressed: busy ? null : () => editor.currentState?.submit(),
        child: _ButtonLabel(
          busy: busy,
          busyText: '正在儲存…',
          text: controller.hasUnconfirmedDraft ? '再次確認' : '確認儲存',
        ),
      );
    }
    if (drafts.length > 1) return null;
    if (!controller.isAiEnabled) {
      return FilledButton(
        key: const Key('manual-capture'),
        onPressed: busy ? null : () => _manual(controller),
        child: const Text('手動輸入'),
      );
    }
    return ActionPair(
      first: OutlinedButton(
        key: const Key('manual-capture'),
        onPressed: busy ? null : () => _manual(controller),
        child: const Text('手動輸入', textAlign: TextAlign.center),
      ),
      second: FilledButton(
        key: const Key('ai-capture'),
        onPressed: busy ? null : () => _parse(controller),
        child: _ButtonLabel(busy: busy, busyText: '正在整理…', text: '幫我整理'),
      ),
    );
  }
}

class _ButtonLabel extends StatelessWidget {
  const _ButtonLabel({
    required this.busy,
    required this.busyText,
    required this.text,
  });
  final bool busy;
  final String busyText;
  final String text;

  @override
  Widget build(BuildContext context) {
    if (!busy) return Text(text, textAlign: TextAlign.center);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox.square(
          dimension: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        const SizedBox(width: FutureMintTokens.space2),
        Flexible(child: Text(busyText, textAlign: TextAlign.center)),
      ],
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({
    required this.aiEnabled,
    this.giftEnded = false,
    this.needsReconnect = false,
  });
  final bool aiEnabled;
  final bool giftEnded;
  final bool needsReconnect;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(
      top: FutureMintTokens.space2,
      bottom: FutureMintTokens.space4,
    ),
    child: Column(
      children: [
        Image.asset(
          'assets/images/mascot_note_star.webp',
          width: 96,
          height: 96,
          excludeFromSemantics: true,
        ),
        const SizedBox(height: FutureMintTokens.space2),
        Text(
          aiEnabled
              ? '一句話就能記一筆'
              : giftEnded
              ? '免費 AI 體驗已結束，用手動輸入也很快'
              : needsReconnect
              ? '重新連結前，用手動輸入也很快'
              : 'AI 還沒開啟，用手動輸入也很快',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ],
    ),
  );
}

class _InputCard extends StatelessWidget {
  const _InputCard({
    required this.controller,
    required this.focusNode,
    required this.busy,
    required this.showReparse,
    required this.onSubmit,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool busy;
  final bool showReparse;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return SoftCard(
      key: const Key('capture-hero'),
      borderWidth: 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('capture-input'),
            controller: controller,
            focusNode: focusNode,
            enabled: !busy,
            minLines: 3,
            maxLines: 6,
            maxLength: _maxInputLength,
            textInputAction: TextInputAction.done,
            onSubmitted: busy ? null : (_) => onSubmit(),
            style: theme.textTheme.bodyLarge?.copyWith(fontSize: 18),
            buildCounter:
                (
                  context, {
                  required currentLength,
                  required isFocused,
                  required maxLength,
                }) => null,
            decoration: InputDecoration(
              hintText: '例如：今天買珍奶 75',
              hintStyle: theme.textTheme.bodyLarge?.copyWith(
                fontSize: 18,
                color: muted.withValues(alpha: .8),
              ),
              filled: false,
              isCollapsed: true,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
              contentPadding: EdgeInsets.zero,
            ),
          ),
          const SizedBox(height: FutureMintTokens.space3),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  '不要輸入姓名、帳號或卡號',
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                ),
              ),
              const SizedBox(width: FutureMintTokens.space3),
              Text(
                '${controller.text.characters.length}/$_maxInputLength',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: muted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          if (showReparse)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                key: const Key('capture-reparse'),
                onPressed: busy || controller.text.trim().isEmpty
                    ? null
                    : onSubmit,
                child: const Text('重新整理'),
              ),
            ),
        ],
      ),
    );
  }
}

/// One horizontal row of examples. It starts on the content gutter but scrolls
/// all the way to the screen edges.
class _ExampleChips extends StatelessWidget {
  const _ExampleChips({required this.busy, required this.onPick});
  final bool busy;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final gutter = FutureMintTokens.pageGutter(context);
    return LayoutBuilder(
      builder: (context, constraints) => SizedBox(
        height: 48,
        child: OverflowBox(
          minWidth: constraints.maxWidth + gutter * 2,
          maxWidth: constraints.maxWidth + gutter * 2,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: gutter),
            child: Row(
              children: [
                for (final text in _examples) ...[
                  ActionChip(
                    label: Text(text),
                    onPressed: busy ? null : () => onPick(text),
                  ),
                  const SizedBox(width: FutureMintTokens.space2),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SavedCard extends StatelessWidget {
  const _SavedCard({
    required this.event,
    required this.onAnother,
    required this.onRecords,
  });

  final MoneyEvent event;
  final VoidCallback onAnother;
  final VoidCallback onRecords;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final income = event.type == MoneyEventType.income;
    final name = event.merchant ?? categoryLabel(event.category);
    final stacked = FutureMintTokens.largeText(context);
    final amount = MoneyText(
      income ? event.effectiveAmountMinor : -event.effectiveAmountMinor,
      showPlus: income,
      style: theme.textTheme.titleMedium,
    );
    return Semantics(
      container: true,
      liveRegion: true,
      child: SoftCard(
        key: const Key('capture-saved'),
        borderWidth: 1,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconTile(
                  icon: Icons.check_rounded,
                  color: FutureMintTokens.positive,
                ),
                const SizedBox(width: FutureMintTokens.space3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('已記下', style: theme.textTheme.titleMedium),
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                      if (stacked) amount,
                    ],
                  ),
                ),
                if (!stacked) ...[
                  const SizedBox(width: FutureMintTokens.space3),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.sizeOf(context).width * .4,
                    ),
                    child: amount,
                  ),
                ],
              ],
            ),
            const SizedBox(height: FutureMintTokens.space3),
            ActionPair(
              first: OutlinedButton(
                key: const Key('capture-another'),
                onPressed: onAnother,
                child: const Text('再記一筆', textAlign: TextAlign.center),
              ),
              second: OutlinedButton(
                key: const Key('capture-view-records'),
                onPressed: onRecords,
                child: const Text('查看紀錄', textAlign: TextAlign.center),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
