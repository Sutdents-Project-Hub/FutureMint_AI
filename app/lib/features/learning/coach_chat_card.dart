import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/models.dart';
import '../../design/soft_components.dart';
import '../../design/tokens.dart';

typedef CoachQuickPrompt = ({String label, String topic, String question});

/// Conversational AI coach section shared by Learning and FutureSeed.
///
/// Uses flat white/dark surface cards without nesting a second [SoftCard],
/// keeping chat bubbles distinct through alignment, shape and hairline borders.
class CoachChatCard extends StatefulWidget {
  const CoachChatCard({
    super.key,
    required this.topics,
    required this.initialTopic,
    required this.reply,
    required this.busy,
    required this.onAsk,
    this.title = '問教練',
    this.hintText = '輸入你想問的金錢問題…',
    this.quickPrompts = const [],
    this.questionFieldKey,
    this.sendButtonKey,
    this.replyKey,
    this.enabled = true,
    this.disabledMessage,
  });

  final String title;
  final Map<String, String> topics;
  final String initialTopic;
  final List<CoachQuickPrompt> quickPrompts;
  final CoachReply? reply;
  final bool busy;
  final String hintText;
  final bool enabled;
  final String? disabledMessage;

  /// Returns whether an answer arrived.
  final Future<bool> Function(String topic, String question, String style)
  onAsk;
  final Key? questionFieldKey;
  final Key? sendButtonKey;
  final Key? replyKey;

  static const styles = <String, String>{
    'brief': '一句話',
    'example': '例子',
    'steps': '一步一步',
  };

  @override
  State<CoachChatCard> createState() => _CoachChatCardState();
}

class _CoachChatCardState extends State<CoachChatCard> {
  final _questionController = TextEditingController();
  late String _topic = widget.initialTopic;
  String _style = 'example';
  String? _lastAskedQuestion;
  bool _asking = false;

  @override
  void dispose() {
    _questionController.dispose();
    super.dispose();
  }

  Future<void> _submit([String? presetQuestion, String? presetTopic]) async {
    if (widget.busy || _asking) return;
    final question = (presetQuestion ?? _questionController.text).trim();
    if (question.isEmpty) return;
    if (presetTopic != null) {
      _topic = presetTopic;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _lastAskedQuestion = question;
      _asking = true;
    });
    if (presetQuestion == null) {
      _questionController.clear();
    }
    try {
      final answered = await widget.onAsk(_topic, question, _style);
      if (!mounted) return;
      if (answered) {
        HapticFeedback.lightImpact();
      } else {
        // Give the question back so it can be sent again without retyping.
        _lastAskedQuestion = null;
        if (_questionController.text.trim().isEmpty) {
          _questionController.text = question;
        }
      }
    } finally {
      if (mounted) {
        setState(() => _asking = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final reply = widget.reply;
    final showThread = _lastAskedQuestion != null || _asking || reply != null;

    if (!widget.enabled) {
      return SectionCard(
        title: widget.title,
        child: Text(
          widget.disabledMessage ?? '啟用 AI 後，可向教練提問。',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      );
    }

    return SectionCard(
      title: widget.title,
      trailing: reply == null
          ? null
          : Text(
              reply.source.isAi ? 'AI 選題 · 教學資料庫' : '教學資料庫',
              style: theme.textTheme.bodySmall?.copyWith(
                color: FutureMintTokens.brandInk(context),
                fontWeight: FontWeight.w700,
              ),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _ChipLabel('主題'),
          // Chips already reserve a 48dp tap height, so rows need no extra gap.
          Wrap(
            spacing: FutureMintTokens.space2,
            children: [
              for (final entry in widget.topics.entries)
                ChoiceChip(
                  avatar: _topic == entry.key
                      ? const Icon(Icons.check_rounded, size: 16)
                      : null,
                  label: Text(entry.value),
                  selected: _topic == entry.key,
                  onSelected: widget.busy || _asking
                      ? null
                      : (_) => setState(() => _topic = entry.key),
                ),
            ],
          ),
          const SizedBox(height: FutureMintTokens.space3),
          const _ChipLabel('解釋方式'),
          Wrap(
            spacing: FutureMintTokens.space2,
            children: [
              for (final entry in CoachChatCard.styles.entries)
                ChoiceChip(
                  avatar: _style == entry.key
                      ? const Icon(Icons.check_rounded, size: 16)
                      : null,
                  label: Text(entry.value),
                  selected: _style == entry.key,
                  onSelected: widget.busy || _asking
                      ? null
                      : (_) => setState(() => _style = entry.key),
                ),
            ],
          ),
          if (widget.quickPrompts.isNotEmpty) ...[
            const SizedBox(height: FutureMintTokens.space3),
            const _ChipLabel('可以這樣問'),
            Wrap(
              spacing: FutureMintTokens.space2,
              children: [
                for (final prompt in widget.quickPrompts)
                  ActionChip(
                    label: Text(prompt.label),
                    onPressed: widget.busy || _asking
                        ? null
                        : () => _submit(prompt.question, prompt.topic),
                  ),
              ],
            ),
          ],
          if (showThread) ...[
            const SizedBox(height: FutureMintTokens.space4),
            if (_lastAskedQuestion != null)
              Align(
                alignment: Alignment.centerRight,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Semantics(
                    label: '你的提問：$_lastAskedQuestion',
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(
                            FutureMintTokens.radiusMedium,
                          ),
                          topRight: Radius.circular(
                            FutureMintTokens.radiusMedium,
                          ),
                          bottomLeft: Radius.circular(
                            FutureMintTokens.radiusMedium,
                          ),
                          bottomRight: Radius.circular(FutureMintTokens.space1),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: FutureMintTokens.space4,
                          vertical: FutureMintTokens.space3,
                        ),
                        child: Text(
                          _lastAskedQuestion!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (_lastAskedQuestion != null && (_asking || reply != null))
              const SizedBox(height: FutureMintTokens.space3),
            if (_asking)
              Semantics(
                liveRegion: true,
                label: '教練正在整理回覆',
                child: Row(
                  key: const Key('coach-waiting-indicator'),
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (!FutureMintTokens.largeText(context)) ...[
                      const IconTile(
                        icon: Icons.auto_awesome_rounded,
                        color: FutureMintTokens.lavender,
                        size: 36,
                      ),
                      const SizedBox(width: FutureMintTokens.space2),
                    ],
                    Flexible(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border.all(color: scheme.outlineVariant),
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(FutureMintTokens.space1),
                            topRight: Radius.circular(
                              FutureMintTokens.radiusMedium,
                            ),
                            bottomLeft: Radius.circular(
                              FutureMintTokens.radiusMedium,
                            ),
                            bottomRight: Radius.circular(
                              FutureMintTokens.radiusMedium,
                            ),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: FutureMintTokens.space4,
                            vertical: FutureMintTokens.space3,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                              const SizedBox(width: FutureMintTokens.space3),
                              Flexible(
                                child: Text(
                                  '教練正在整理回覆…',
                                  style: theme.textTheme.bodyMedium,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else if (reply != null) ...[
              Row(
                key: widget.replyKey,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!FutureMintTokens.largeText(context)) ...[
                    const Padding(
                      padding: EdgeInsets.only(top: FutureMintTokens.space1),
                      child: IconTile(
                        icon: Icons.auto_awesome_rounded,
                        color: FutureMintTokens.lavender,
                        size: 36,
                      ),
                    ),
                    const SizedBox(width: FutureMintTokens.space2),
                  ],
                  Expanded(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(color: scheme.outlineVariant),
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(FutureMintTokens.space1),
                          topRight: Radius.circular(
                            FutureMintTokens.radiusMedium,
                          ),
                          bottomLeft: Radius.circular(
                            FutureMintTokens.radiusMedium,
                          ),
                          bottomRight: Radius.circular(
                            FutureMintTokens.radiusMedium,
                          ),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(FutureMintTokens.space4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              reply.answer,
                              style: theme.textTheme.bodyMedium,
                            ),
                            const SizedBox(height: FutureMintTokens.space2),
                            Text(
                              '重點：${reply.takeaway}',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (reply.suggestions.isNotEmpty) ...[
                const SizedBox(height: FutureMintTokens.space2),
                Wrap(
                  spacing: FutureMintTokens.space2,
                  runSpacing: FutureMintTokens.space2,
                  children: [
                    for (final suggestion in reply.suggestions)
                      ActionChip(
                        // Suggestions are full sentences; chips clip to one line.
                        label: Text(suggestion, softWrap: true, maxLines: 3),
                        onPressed: widget.busy || _asking
                            ? null
                            : () {
                                _questionController.value = TextEditingValue(
                                  text: suggestion,
                                  selection: TextSelection.collapsed(
                                    offset: suggestion.length,
                                  ),
                                );
                              },
                      ),
                  ],
                ),
              ],
            ],
          ],
          const SizedBox(height: FutureMintTokens.space3),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  key: widget.questionFieldKey,
                  controller: _questionController,
                  enabled: !widget.busy && !_asking,
                  minLines: 1,
                  maxLines: 3,
                  textInputAction: TextInputAction.send,
                  inputFormatters: [LengthLimitingTextInputFormatter(300)],
                  onSubmitted: (_) => _submit(),
                  decoration: InputDecoration(hintText: widget.hintText),
                ),
              ),
              const SizedBox(width: FutureMintTokens.space2),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _questionController,
                builder: (context, value, _) {
                  final canSend =
                      !widget.busy && !_asking && value.text.trim().isNotEmpty;
                  return IconButton(
                    key: widget.sendButtonKey,
                    tooltip: '送出問題',
                    onPressed: canSend ? _submit : null,
                    style: IconButton.styleFrom(
                      minimumSize: const Size(
                        FutureMintTokens.controlHeight,
                        FutureMintTokens.controlHeight,
                      ),
                      backgroundColor: canSend
                          ? scheme.primaryContainer
                          : scheme.surface,
                      foregroundColor: canSend
                          ? scheme.onPrimaryContainer
                          : scheme.onSurfaceVariant,
                      side: BorderSide(
                        color: canSend
                            ? Colors.transparent
                            : scheme.outlineVariant,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          FutureMintTokens.radiusControl,
                        ),
                      ),
                    ),
                    icon: _asking
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_rounded, size: 22),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: FutureMintTokens.space2),
          Text('請勿輸入姓名、帳號或卡號等個資。', style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}

/// Names a row of chips so the choices are not mistaken for each other.
class _ChipLabel extends StatelessWidget {
  const _ChipLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700),
  );
}
