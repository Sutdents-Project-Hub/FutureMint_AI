import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremint_app/app/future_mint_app.dart';
import 'package:futuremint_app/core/models.dart';
import 'package:futuremint_app/data/demo_repository.dart';
import 'package:futuremint_app/design/soft_components.dart';
import 'package:futuremint_app/design/theme.dart';
import 'package:futuremint_app/design/tokens.dart';
import 'package:futuremint_app/features/learning/learning_screen.dart';
import 'package:futuremint_app/state/app_controller.dart';
import 'package:provider/provider.dart';

import '../widget_test.dart';

class DelayedCoachRepository extends GuestRepository {
  DelayedCoachRepository(this.profile) : super.transient();

  final UserProfile profile;
  final Completer<CoachReply> replyCompleter = Completer<CoachReply>();
  String? lastTopic;
  String? lastQuestion;
  String? lastStyle;

  @override
  Future<UserProfile> getProfile() async => profile;

  @override
  Future<List<MoneyEvent>> listMoneyEvents() async => const [];

  @override
  Future<CoachReply> askCoach({
    required String topic,
    required String question,
    String style = 'example',
    InvestmentScenarioId? scenarioId,
    int? selectedYear,
  }) {
    lastTopic = topic;
    lastQuestion = question;
    lastStyle = style;
    return replyCompleter.future;
  }
}

class FlakyCoachRepository extends GuestRepository {
  FlakyCoachRepository(this.profile) : super.transient();
  final UserProfile profile;
  bool fail = false;

  @override
  Future<UserProfile> getProfile() async => profile;

  @override
  Future<List<MoneyEvent>> listMoneyEvents() async => const [];

  @override
  Future<CoachReply> askCoach({
    required String topic,
    required String question,
    String style = 'example',
    InvestmentScenarioId? scenarioId,
    int? selectedYear,
  }) => fail
      ? throw const FormatException('合成測試：斷線')
      : super.askCoach(topic: topic, question: question, style: style);
}

void main() {
  testWidgets(
    'completes stepped micro-lesson, marks route step done, and aligns peek mascot to card ledge and content edge',
    (tester) async {
      final controller = await createController();
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(FutureMintApp(controller: controller));
      await tester.pumpAndSettle();
      await tester.tap(find.text('學習').last);
      await tester.pumpAndSettle();

      // No nested SoftCards anywhere on the page.
      expect(
        find.descendant(
          of: find.byType(SoftCard),
          matching: find.byType(SoftCard),
        ),
        findsNothing,
      );

      // Mascot aligns accurately to the card top edge and right content padding.
      final cardFinder = find.byKey(const Key('learning-plan-card'));
      final mascotFinder = find.byKey(const Key('learning-plan-mascot'));
      final cardRect = tester.getRect(cardFinder);
      final mascotRect = tester.getRect(mascotFinder);
      final context = tester.element(cardFinder);
      final expectedPadding = FutureMintTokens.cardPadding(context);
      expect(
        mascotRect.top + mascotRect.height * (642 / 744),
        closeTo(cardRect.top, 0.1),
      );
      expect(
        mascotRect.right,
        closeTo(cardRect.right - expectedPadding.right, 0.1),
      );

      // Step 1 in route starts as number '1', not checked yet.
      expect(
        find.descendant(
          of: find.byKey(const Key('learning-plan-module-0')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );

      // Walk through the 4 micro-lesson steps one at a time.
      expect(find.text('今天的微課'), findsOneWidget);
      expect(find.text('約 3 分鐘'), findsOneWidget);
      await tester.tap(find.byKey(const Key('learning-start-button')));
      await tester.pumpAndSettle();
      expect(find.text('1 / 4 · 重點'), findsOneWidget);

      await tester.tap(find.byKey(const Key('learning-next-button')));
      await tester.pumpAndSettle();
      expect(find.text('2 / 4 · 情境'), findsOneWidget);

      await tester.tap(find.byKey(const Key('learning-next-button')));
      await tester.pumpAndSettle();
      expect(find.text('3 / 4 · 選擇題'), findsOneWidget);

      await tester.tap(find.text('先檢查一項固定訂閱'));
      await tester.pumpAndSettle();

      expect(find.text('4 / 4 · 回饋'), findsOneWidget);
      expect(find.textContaining('你的下一步：'), findsOneWidget);
      expect(controller.lesson?.selectedOption, '先檢查一項固定訂閱');

      // Only the module this lesson belongs to (fixed costs) is ticked.
      Finder tick(int index) => find.descendant(
        of: find.byKey(Key('learning-plan-module-$index')),
        matching: find.byIcon(Icons.check_rounded),
      );
      expect(tick(0), findsNothing);
      expect(tick(1), findsOneWidget);

      // Changing the choice is not interrupted by unrelated updates.
      await tester.ensureVisible(find.text('換個選項'));
      await tester.tap(find.text('換個選項'));
      await tester.pumpAndSettle();
      controller.clearMessages();
      await tester.pumpAndSettle();
      expect(find.text('3 / 4 · 選擇題'), findsOneWidget);
      await tester.ensureVisible(find.text('設定一個小額支出上限'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('設定一個小額支出上限'));
      await tester.pumpAndSettle();
      expect(controller.lesson?.selectedOption, '設定一個小額支出上限');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'coach chat selects topic and explanation style, shows waiting state, and renders chat bubbles',
    (tester) async {
      final controller = await createController();
      final repo = DelayedCoachRepository(controller.profile!);
      controller.repository = repo;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(FutureMintApp(controller: controller));
      await tester.pumpAndSettle();
      await tester.tap(find.text('學習').last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('learning-coach-card')));
      await tester.pumpAndSettle();

      await tester.tap(find.text('訂閱檢查'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('一步一步'));
      await tester.pumpAndSettle();

      final field = find.byKey(const Key('learning-coach-question'));
      await tester.ensureVisible(field);
      await tester.enterText(field, '訂閱每個月扣款該怎麼檢查？');
      await tester.pump();

      final sendButton = find.byKey(const Key('ask-learning-coach'));
      await tester.tap(sendButton);
      await tester.pump();

      expect(repo.lastTopic, 'subscription');
      expect(repo.lastStyle, 'steps');
      expect(repo.lastQuestion, '訂閱每個月扣款該怎麼檢查？');
      expect(find.byKey(const Key('coach-waiting-indicator')), findsOneWidget);
      expect(find.text('教練正在整理回覆…'), findsOneWidget);

      repo.replyCompleter.complete(
        const CoachReply(
          answer: '先列出所有每月自動扣款，再看過去兩週有沒有實際打開使用。',
          takeaway: '先看使用頻率，再決定保留或調整。',
          suggestions: ['怎麼算出每年總共花多少？', '選一筆紀錄，寫下當時的用途；有新的理解時，可以重新分類。'],
          source: CaptureSource.deterministicDemo,
          disclaimer: '教育內容',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('coach-waiting-indicator')), findsNothing);
      expect(find.byKey(const Key('learning-coach-reply')), findsOneWidget);
      expect(find.textContaining('先列出所有每月自動扣款'), findsOneWidget);
      expect(find.text('重點：先看使用頻率，再決定保留或調整。'), findsOneWidget);

      // A long suggestion wraps instead of being clipped to one line.
      final wrapped = tester.renderObject<RenderParagraph>(
        find.textContaining('選一筆紀錄，寫下當時的用途'),
      );
      expect(wrapped.didExceedMaxLines, isFalse);
      expect(wrapped.size.height, greaterThan(20));

      // Tapping suggestion chip populates the input field for follow-up.
      await tester.ensureVisible(find.text('怎麼算出每年總共花多少？'));
      await tester.tap(find.text('怎麼算出每年總共花多少？'));
      await tester.pump();
      expect(tester.widget<TextField>(field).controller?.text, '怎麼算出每年總共花多少？');
      expect(tester.takeException(), isNull);
    },
  );

  for (final size in const [Size(375, 812), Size(320, 640), Size(1280, 900)]) {
    for (final scale in const [1.0, 2.0]) {
      for (final themeMode in const [ThemeMode.light, ThemeMode.dark]) {
        testWidgets(
          'learning layout has no overflow and start button is hitTestable '
          '(${size.width.toInt()}x${size.height.toInt()}, ${scale}x, ${themeMode.name})',
          (tester) async {
            final semantics = tester.ensureSemantics();
            try {
              final controller = await createController();
              controller.setThemeMode(themeMode);
              tester.view.physicalSize = size;
              tester.view.devicePixelRatio = 1;
              tester.platformDispatcher.textScaleFactorTestValue = scale;
              addTearDown(tester.view.resetPhysicalSize);
              addTearDown(tester.view.resetDevicePixelRatio);
              addTearDown(
                tester.platformDispatcher.clearTextScaleFactorTestValue,
              );

              await tester.pumpWidget(
                ChangeNotifierProvider.value(
                  value: controller,
                  child: MaterialApp(
                    theme: FutureMintTheme.light(),
                    darkTheme: FutureMintTheme.dark(),
                    themeMode: themeMode,
                    home: size.width < FutureMintTokens.railBreakpoint
                        ? const Scaffold(
                            body: LearningScreen(),
                            bottomNavigationBar: SizedBox(
                              height: FutureMintTokens.navigationHeight,
                            ),
                          )
                        : const Scaffold(
                            body: Row(
                              children: [
                                SizedBox(width: 264),
                                Expanded(child: LearningScreen()),
                              ],
                            ),
                          ),
                  ),
                ),
              );
              await tester.pumpAndSettle();

              expect(tester.takeException(), isNull);
              final startButton = find.byKey(
                const Key('learning-start-button'),
              );
              expect(startButton.hitTestable(), findsOneWidget);
              expect(
                tester.getSize(startButton).height,
                greaterThanOrEqualTo(48),
              );
              await expectLater(
                tester,
                meetsGuideline(labeledTapTargetGuideline),
              );
              if (scale == 1.0) {
                await expectLater(
                  tester,
                  meetsGuideline(textContrastGuideline),
                );
              }

              // Keyboard focus traversal works without error.
              await tester.sendKeyEvent(LogicalKeyboardKey.tab);
              await tester.pump();
              expect(tester.takeException(), isNull);
            } finally {
              semantics.dispose();
            }
          },
        );
      }
    }
  }

  testWidgets('a failed question comes back and never keeps an old answer', (
    tester,
  ) async {
    final guest = await createController();
    final repository = FlakyCoachRepository(guest.profile!);
    final controller = AppController(
      repository: repository,
      mode: AppMode.guest,
    );
    await controller.initialize();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: controller,
        child: const MaterialApp(home: LearningScreen()),
      ),
    );
    await tester.pumpAndSettle();
    final field = find.byKey(const Key('learning-coach-question'));
    Future<void> ask(String question) async {
      await tester.ensureVisible(field);
      await tester.pumpAndSettle();
      await tester.enterText(field, question);
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
    }

    await ask('第一個問題');
    expect(find.byKey(const Key('learning-coach-reply')), findsOneWidget);
    repository.fail = true;
    await ask('第二個問題');
    expect(find.byKey(const Key('learning-coach-reply')), findsNothing);
    expect(tester.widget<TextField>(field).controller!.text, '第二個問題');
    repository.fail = false;
    await ask('第二個問題');
    expect(find.byKey(const Key('learning-coach-reply')), findsOneWidget);
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
  });
}
