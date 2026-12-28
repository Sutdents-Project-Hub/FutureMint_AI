import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../design/soft_components.dart';
import '../../design/tokens.dart';
import '../../shared/app_page.dart';
import '../../shared/status_notices.dart';
import '../../state/app_controller.dart';
import 'coach_chat_card.dart';
import '../../shared/text_wrap.dart';

class LearningScreen extends StatefulWidget {
  const LearningScreen({super.key});

  @override
  State<LearningScreen> createState() => _LearningScreenState();
}

class _LearningScreenState extends State<LearningScreen> {
  static const _coachTopics = <String, String>{
    'general': '金錢困擾',
    'spending': '需要與想要',
    'subscription': '訂閱檢查',
    'compound': '複利存錢',
    'risk': '波動風險',
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final controller = context.read<AppController>();
      await controller.loadLesson();
      if (mounted) await controller.loadLearningPlan();
    });
  }

  Future<void> _refresh(AppController controller) async {
    await controller.loadLesson();
    if (mounted) await controller.loadLearningPlan();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final lesson = controller.lesson;
    final plan = controller.learningPlan;

    return AppPage(
      title: '學習',
      root: true,
      onRefresh: () => _refresh(controller),
      children: [
        if (AiConsentNotice.shouldShow(controller)) ...[
          const AiConsentNotice(),
          const SizedBox(height: FutureMintTokens.cardGap),
        ],
        _TodayLessonCard(lesson: lesson, controller: controller),
        const SizedBox(height: FutureMintTokens.sectionGap),
        _LearningPlanCard(
          plan: plan,
          completedLesson: lesson?.selectedOption == null ? null : lesson,
        ),
        const SizedBox(height: FutureMintTokens.sectionGap),
        CoachChatCard(
          key: const Key('learning-coach-card'),
          questionFieldKey: const Key('learning-coach-question'),
          sendButtonKey: const Key('ask-learning-coach'),
          replyKey: const Key('learning-coach-reply'),
          topics: _coachTopics,
          initialTopic: 'general',
          hintText: '例如：月底常不夠用，先調整哪一類比較好？',
          reply: controller.learningCoachReply,
          busy: controller.busy,
          enabled: controller.isAiEnabled,
          disabledMessage: controller.aiSettings?.activeGiftEnded == true
              ? '免費 AI 體驗已結束，手動功能與精選教材照常使用。'
              : controller.aiSettings?.activeNeedsReconnect == true
              ? 'ChatGPT 需要重新連結，完成後即可繼續提問。'
              : !controller.canWrite
              ? '目前為唯讀模式，精選教材仍可閱讀與練習。'
              : '啟用 AI 後，可針對你的消費與教材向教練提問。',
          onAsk: (topic, question, style) => controller.askLearningCoach(
            topic: topic,
            question: question,
            style: style,
          ),
        ),
        const SizedBox(height: FutureMintTokens.sectionGap),
        Text(
          '教學內容僅供理財教育，AI 可能出錯，不構成投資建議。',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _TodayLessonCard extends StatefulWidget {
  const _TodayLessonCard({required this.lesson, required this.controller});

  final Lesson? lesson;
  final AppController controller;

  @override
  State<_TodayLessonCard> createState() => _TodayLessonCardState();
}

class _TodayLessonCardState extends State<_TodayLessonCard> {
  static const _stepNames = ['重點', '情境', '選擇題', '回饋'];

  String? _lessonId;
  bool _started = false;
  int _step = 0;

  @override
  void initState() {
    super.initState();
    _syncLesson(widget.lesson, initial: true);
  }

  @override
  void didUpdateWidget(covariant _TodayLessonCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncLesson(widget.lesson);
  }

  void _syncLesson(Lesson? lesson, {bool initial = false}) {
    if (lesson == null) {
      _lessonId = null;
      return;
    }
    // Only a new lesson moves the steps here; answering moves them in
    // [_selectOption], so changing an earlier choice is not interrupted.
    if (initial || lesson.id != _lessonId) {
      _lessonId = lesson.id;
      _started = false;
      _step = lesson.selectedOption == null ? 0 : 3;
    }
  }

  String _sourceLabel(Lesson lesson) {
    if (lesson.source.isAi) return 'AI 選題 · 教學資料庫';
    if (lesson.source == CaptureSource.manual) return '精選教材';
    return '範例教材';
  }

  String _oneLineTakeaway(String concept) {
    final trimmed = concept.trim();
    final stopIndex = trimmed.indexOf('。');
    if (stopIndex > 0 && stopIndex < trimmed.length - 1) {
      return trimmed.substring(0, stopIndex + 1);
    }
    return trimmed;
  }

  Future<void> _selectOption(String option) async {
    final lessonId = widget.lesson?.id;
    await widget.controller.completeLesson(option);
    if (!mounted) return;
    if (widget.controller.errorMessage == null &&
        widget.controller.lesson?.id == lessonId &&
        widget.controller.lesson?.selectedOption == option) {
      HapticFeedback.lightImpact();
      setState(() => _step = 3);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lesson = widget.lesson;

    if (lesson == null) {
      return SectionCard(
        key: const Key('learning-today-card'),
        title: '今天的微課',
        trailing: Text('約 3 分鐘', style: theme.textTheme.bodySmall),
        child: widget.controller.busy
            ? Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: FutureMintTokens.space3,
                ),
                child: Row(
                  children: [
                    const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: FutureMintTokens.space3),
                    Expanded(
                      child: Text(
                        '正在準備今天的微課…',
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '暫時無法載入微課，請再試一次。',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: FutureMintTokens.space4),
                  FilledButton(
                    onPressed: widget.controller.loadLesson,
                    child: const Text('重新載入'),
                  ),
                ],
              ),
      );
    }

    final completed = lesson.selectedOption != null;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);

    return SectionCard(
      key: const Key('learning-today-card'),
      title: '今天的微課',
      trailing: Text('約 3 分鐘', style: theme.textTheme.bodySmall),
      child: Column(
        key: const Key('learning-color-block'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: FutureMintTokens.space2,
            runSpacing: FutureMintTokens.space1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                _sourceLabel(lesson),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: FutureMintTokens.brandInk(context),
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (completed && !_started)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.check_circle_rounded,
                      size: 16,
                      color: FutureMintTokens.positiveInk(context),
                    ),
                    const SizedBox(width: FutureMintTokens.space1),
                    Text(
                      '已完成',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: FutureMintTokens.positiveInk(context),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: FutureMintTokens.space2),
          if (!_started) ...[
            Text(lesson.title, style: theme.textTheme.titleLarge),
            const SizedBox(height: FutureMintTokens.space2),
            Text(
              _oneLineTakeaway(lesson.concept),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: FutureMintTokens.space4),
            FilledButton(
              key: const Key('learning-start-button'),
              onPressed: () => setState(() {
                _started = true;
                _step = completed ? 3 : 0;
              }),
              child: Text(completed ? '查看回饋' : '開始'),
            ),
          ] else ...[
            Text(
              lesson.title,
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: FutureMintTokens.space3),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${_step + 1} / 4 · ${_stepNames[_step]}',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: FutureMintTokens.brandInk(context),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                InlineLink(
                  onPressed: () => setState(() => _started = false),
                  label: '收起',
                  atEnd: true,
                ),
              ],
            ),
            LinearProgressIndicator(
              value: (_step + 1) / 4,
              minHeight: 8,
              borderRadius: BorderRadius.circular(4),
              semanticsLabel: '微課進度，第 ${_step + 1} 步，共 4 步',
            ),
            const SizedBox(height: FutureMintTokens.space4),
            AnimatedSwitcher(
              duration: reducedMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              transitionBuilder: (child, animation) =>
                  FadeTransition(opacity: animation, child: child),
              child: KeyedSubtree(
                key: ValueKey('lesson-step-$_step'),
                child: _buildStepBody(context, lesson),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStepBody(BuildContext context, Lesson lesson) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    switch (_step) {
      case 0:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(lesson.concept, style: theme.textTheme.bodyLarge),
            const SizedBox(height: FutureMintTokens.space4),
            FilledButton(
              key: const Key('learning-next-button'),
              onPressed: () => setState(() => _step = 1),
              child: const Text('下一步'),
            ),
          ],
        );
      case 1:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(lesson.example, style: theme.textTheme.bodyLarge),
            const SizedBox(height: FutureMintTokens.space4),
            Row(
              children: [
                OutlinedButton(
                  onPressed: () => setState(() => _step = 0),
                  child: const Text('上一步'),
                ),
                const SizedBox(width: FutureMintTokens.space3),
                Expanded(
                  child: FilledButton(
                    key: const Key('learning-next-button'),
                    onPressed: () => setState(() => _step = 2),
                    child: const Text('下一步'),
                  ),
                ),
              ],
            ),
          ],
        );
      case 2:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(lesson.question, style: theme.textTheme.titleMedium),
            const SizedBox(height: FutureMintTokens.space1),
            Text('選一個這週做得到的做法，沒有標準答案。', style: theme.textTheme.bodySmall),
            const SizedBox(height: FutureMintTokens.space3),
            for (final option in lesson.options)
              Padding(
                padding: const EdgeInsets.only(bottom: FutureMintTokens.space2),
                child: Semantics(
                  button: true,
                  selected: lesson.selectedOption == option,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      alignment: Alignment.centerLeft,
                      backgroundColor: lesson.selectedOption == option
                          ? scheme.primaryContainer
                          : scheme.surface,
                      foregroundColor: lesson.selectedOption == option
                          ? scheme.onPrimaryContainer
                          : scheme.onSurface,
                      side: BorderSide(
                        color: lesson.selectedOption == option
                            ? scheme.primary
                            : scheme.outlineVariant,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: FutureMintTokens.space4,
                        vertical: FutureMintTokens.space3,
                      ),
                    ),
                    onPressed: widget.controller.busy
                        ? null
                        : () => _selectOption(option),
                    child: Row(
                      children: [
                        Icon(
                          lesson.selectedOption == option
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          size: 20,
                        ),
                        const SizedBox(width: FutureMintTokens.space3),
                        Expanded(child: Text(option)),
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: FutureMintTokens.space2),
            Align(
              alignment: Alignment.centerLeft,
              child: InlineLink(
                onPressed: widget.controller.busy
                    ? null
                    : () => setState(() => _step = 1),
                label: '上一步',
              ),
            ),
          ],
        );
      default:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: scheme.outlineVariant),
                borderRadius: BorderRadius.circular(
                  FutureMintTokens.radiusControl,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(FutureMintTokens.space4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.check_circle_rounded,
                          color: FutureMintTokens.positiveInk(context),
                        ),
                        const SizedBox(width: FutureMintTokens.space2),
                        Expanded(
                          child: Text(
                            '已記下你的選擇，從小步開始最容易持續。',
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
                    if (lesson.selectedOption != null) ...[
                      const SizedBox(height: FutureMintTokens.space2),
                      Text(
                        '你的選擇：${lesson.selectedOption}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: FutureMintTokens.space2),
                    Text(
                      '你的下一步：${lesson.action}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: FutureMintTokens.space4),
            Wrap(
              spacing: FutureMintTokens.space3,
              runSpacing: FutureMintTokens.space2,
              children: [
                OutlinedButton(
                  onPressed: () => setState(() => _step = 2),
                  child: const Text('換個選項'),
                ),
                TextButton(
                  onPressed: () => setState(() => _step = 0),
                  child: const Text('再看一次'),
                ),
              ],
            ),
          ],
        );
    }
  }
}

class _LearningPlanCard extends StatelessWidget {
  const _LearningPlanCard({required this.plan, required this.completedLesson});

  final LearningPlan? plan;
  final Lesson? completedLesson;

  /// Ticks only the module the finished lesson belongs to.
  bool _isCompleted(LearningPlanModule module) {
    if (module.status == 'completed' || module.status == 'done') return true;
    final lesson = completedLesson;
    if (lesson == null) return false;
    final topic = lesson.id.endsWith('fixed-cost')
        ? 'subscription'
        : lesson.id.startsWith('catalog-')
        ? lesson.id.substring('catalog-'.length)
        : null;
    return module.id == topic || module.title == lesson.title;
  }

  static const _fallbackModules = <LearningPlanModule>[
    LearningPlanModule(
      id: 'need-want',
      title: '分清需要與想要',
      reason: '看懂購買原因，比砍掉所有娛樂更容易持續。',
      nextAction: '挑一筆本週支出，寫下當時為什麼買。',
      status: 'current',
    ),
    LearningPlanModule(
      id: 'subscription',
      title: '看懂固定支出',
      reason: '訂閱單筆金額不大，但每月都會重複扣款。',
      nextAction: '檢查一項訂閱的使用頻率與下次扣款日。',
      status: 'next',
    ),
    LearningPlanModule(
      id: 'compound',
      title: '時間與複利',
      reason: '持續投入與時間長度會一起影響累積成果。',
      nextAction: '到未來頁跑一次三種情境比較。',
      status: 'next',
    ),
    LearningPlanModule(
      id: 'risk',
      title: '波動與分散風險',
      reason: '平均報酬不代表每年都上漲，先看懂回落再看成長。',
      nextAction: '比較三條曲線的最大回落幅度。',
      status: 'next',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cardPadding = FutureMintTokens.cardPadding(context);
    final modules = (plan != null && plan!.modules.isNotEmpty)
        ? plan!.modules.take(4).toList()
        : _fallbackModules;
    final currentIndex = modules.indexWhere((module) => !_isCompleted(module));
    final sourceText = plan == null
        ? '精選路線'
        : (plan!.source.isAi ? 'AI 依你的紀錄安排' : '內建路線');

    return LayoutBuilder(
      builder: (context, constraints) {
        final showMascot = !FutureMintTokens.largeText(context);
        final compact = constraints.maxWidth < 620;
        final mascotWidth = compact ? 120.0 : 144.0;

        final card = SoftCard(
          key: const Key('learning-plan-card'),
          borderWidth: 1,
          // The character's hands hang about 10dp into the card; the heading
          // row starts below them.
          padding: showMascot
              ? cardPadding.copyWith(
                  top: cardPadding.top + FutureMintTokens.space2,
                )
              : cardPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: FutureMintTokens.space3,
                children: [
                  Semantics(
                    header: true,
                    child: Text('學習路線', style: theme.textTheme.titleLarge),
                  ),
                  Text(
                    sourceText,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: FutureMintTokens.brandInk(context),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: FutureMintTokens.space3),
              for (final (index, module) in modules.indexed) ...[
                if (index > 0)
                  const Padding(
                    padding: EdgeInsets.symmetric(
                      vertical: FutureMintTokens.space3,
                    ),
                    child: Divider(),
                  ),
                _LearningStepRow(
                  index: index,
                  module: module,
                  completed: _isCompleted(module),
                  current: index == currentIndex,
                ),
              ],
            ],
          ),
        );

        return PeekingArt.learning(
          width: mascotWidth,
          show: showMascot,
          child: card,
        );
      },
    );
  }
}

class _LearningStepRow extends StatelessWidget {
  const _LearningStepRow({
    required this.index,
    required this.module,
    required this.completed,
    required this.current,
  });

  final int index;
  final LearningPlanModule module;
  final bool completed;
  final bool current;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = FutureMintTokens.isDark(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final accent = FutureMintTokens.brandInk(context);
    final bgColor = completed
        ? FutureMintTokens.positiveInk(context)
        : current
        ? FutureMintTokens.mint
        : FutureMintTokens.softSurface(context, FutureMintTokens.mintSoft);
    final fgColor = completed
        ? (dark ? FutureMintTokens.ink : FutureMintTokens.paper)
        : current
        ? FutureMintTokens.paper
        : FutureMintTokens.brandInk(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          label: completed
              ? '第 ${index + 1} 步，已完成'
              : current
              ? '第 ${index + 1} 步，進行中'
              : '第 ${index + 1} 步',
          child: CircleAvatar(
            key: Key('learning-plan-module-$index'),
            radius: 16,
            backgroundColor: bgColor,
            foregroundColor: fgColor,
            child: completed
                ? const Icon(Icons.check_rounded, size: 18)
                : Text(
                    '${index + 1}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
          ),
        ),
        const SizedBox(width: FutureMintTokens.space3),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(
                    child: Text(
                      module.title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: current ? accent : null,
                      ),
                    ),
                  ),
                  // Said in words too, not by colour alone. The number's own
                  // label already reads it out.
                  if (current && !completed)
                    ExcludeSemantics(
                      child: Text(
                        '進行中',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: accent,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: FutureMintTokens.space1),
              Text(
                noOrphan(module.reason),
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
              const SizedBox(height: FutureMintTokens.space2),
              Semantics(
                label: '下一步：${module.nextAction}',
                excludeSemantics: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.arrow_forward_rounded,
                        size: 14,
                        color: current ? accent : muted,
                      ),
                    ),
                    const SizedBox(width: FutureMintTokens.space1 + 2),
                    Expanded(
                      child: Text(
                        noOrphan(module.nextAction),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: current ? accent : muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
