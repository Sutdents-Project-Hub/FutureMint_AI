import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremint_app/app/future_mint_app.dart';
import 'package:futuremint_app/core/models.dart';
import 'package:futuremint_app/design/theme.dart';
import 'package:futuremint_app/features/capture/capture_screen.dart';
import 'package:provider/provider.dart';
import 'package:futuremint_app/features/capture/draft_editor.dart';
import 'package:futuremint_app/state/app_controller.dart';

import '../state/uncertain_results_test.dart' show LosingRepo;
import '../widget_test.dart';

Future<void> openCapture(
  WidgetTester tester,
  AppController controller, {
  Size size = const Size(375, 812),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(FutureMintApp(controller: controller));
  await tester.pumpAndSettle();
  await tester.tap(find.byType(NavigationDestination).at(2));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('empty state shows one mascot and collapses once typing starts', (
    tester,
  ) async {
    final controller = await createController();
    await openCapture(tester, controller);

    expect(find.text('一句話就能記一筆'), findsOneWidget);
    expect(find.text('不要輸入姓名、帳號或卡號'), findsOneWidget);
    expect(find.text('0/500'), findsOneWidget);
    expect(find.text('例如：今天買珍奶 75'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('capture-input')), '買早餐 60');
    await tester.pumpAndSettle();
    expect(find.text('一句話就能記一筆'), findsNothing);
    expect(find.text('6/500'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('example chips fill the input and scroll sideways', (
    tester,
  ) async {
    final controller = await createController();
    await openCapture(tester, controller);

    final chip = find.widgetWithText(ActionChip, '今天買珍奶 75');
    expect(chip, findsOneWidget);
    // The first chip starts on the page gutter.
    expect(tester.getTopLeft(chip).dx, greaterThanOrEqualTo(20));
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('capture-input')))
          .controller
          ?.text,
      '今天買珍奶 75',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('manual draft appears in view with the save button pinned', (
    tester,
  ) async {
    final controller = await createController();
    await openCapture(tester, controller);
    await tester.tap(find.byKey(const Key('manual-capture')));
    await tester.pumpAndSettle();

    final heading = tester.getRect(find.text('確認草稿'));
    expect(heading.top, greaterThanOrEqualTo(56));
    expect(heading.bottom, lessThan(700));
    expect(find.byKey(const Key('capture-draft-focus')), findsOneWidget);
    expect(find.bySemanticsLabel('手動草稿，尚未保存'), findsOneWidget);
    expect(find.text('需要／想要分類'), findsOneWidget);
    expect(find.textContaining('解析信心'), findsNothing);
    expect(find.byKey(const Key('capture-confirm')).hitTestable(), findsOne);
    // The in-card button is replaced by the pinned one.
    expect(find.byKey(const Key('draft-submit')), findsNothing);
    expect(controller.lastSavedEvent, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('capture stays a draft until the user confirms it', (
    tester,
  ) async {
    final controller = await createController();
    final initialCount = controller.events.length;
    await openCapture(tester, controller);
    expect(find.byKey(const Key('capture-hero')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('capture-input')), '今天買珍奶 75');
    await tester.tap(find.byKey(const Key('ai-capture')));
    await tester.pumpAndSettle();

    expect(find.text('確認草稿'), findsOneWidget);
    expect(find.byKey(const Key('capture-draft-focus')), findsOneWidget);
    expect(find.text('離線整理'), findsOneWidget);
    // The guest parser is rule-based, so nothing here may claim to be AI.
    expect(find.text('需要／想要分類'), findsOneWidget);
    expect(find.text('需要'), findsOneWidget);
    expect(find.text('想要'), findsOneWidget);
    expect(find.text('按下確認儲存後才會保存。'), findsOneWidget);
    expect(find.bySemanticsLabel('已整理草稿，尚未保存'), findsOneWidget);
    expect(controller.events.length, initialCount);

    await tester.tap(find.byKey(const Key('capture-confirm')));
    await tester.pumpAndSettle();
    expect(controller.events.length, initialCount + 1);
    expect(controller.lastSavedEvent?.spendingIntent, SpendingIntent.want);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('capture-input')))
          .controller
          ?.text,
      isEmpty,
    );
    // Success is announced with the two next steps.
    expect(find.byKey(const Key('capture-saved')), findsOneWidget);
    expect(find.text('已記下'), findsOneWidget);
    expect(find.text('再記一筆'), findsOneWidget);
    expect(find.text('查看紀錄'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('after saving the user can record another or open records', (
    tester,
  ) async {
    final controller = await createController();
    await openCapture(tester, controller);
    await tester.enterText(find.byKey(const Key('capture-input')), '買車票 30');
    await tester.tap(find.byKey(const Key('ai-capture')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('capture-confirm')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('capture-another')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('capture-saved')), findsNothing);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('capture-input')))
          .focusNode
          ?.hasFocus,
      isTrue,
    );

    await tester.enterText(find.byKey(const Key('capture-input')), '買飲料 50');
    await tester.tap(find.byKey(const Key('ai-capture')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('capture-confirm')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('capture-view-records')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('records-tabs')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('manual draft saves the typed amount, type and category', (
    tester,
  ) async {
    final controller = await createController();
    final initialCount = controller.events.length;
    await openCapture(tester, controller);
    await tester.tap(find.byKey(const Key('manual-capture')));
    await tester.pumpAndSettle();

    // Saving without an amount is refused.
    await tester.tap(find.byKey(const Key('capture-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('請輸入 1 到 1 億之間的整數金額。'), findsOneWidget);
    expect(controller.events.length, initialCount);

    await tester.enterText(find.byKey(const Key('draft-amount')), '120');
    await tester.tap(find.byKey(const ValueKey('draft-category-transport')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('capture-confirm')));
    await tester.pumpAndSettle();

    expect(controller.events.length, initialCount + 1);
    final saved = controller.lastSavedEvent!;
    expect(saved.amountMinor, 120);
    expect(saved.category, MoneyCategory.transport);
    expect(saved.type, MoneyEventType.expense);
    expect(saved.source, CaptureSource.manual);
  });

  testWidgets('subscription draft exposes date, cycle, and split arithmetic', (
    tester,
  ) async {
    final controller = await createController();
    await openCapture(tester, controller);
    await tester.enterText(
      find.byKey(const Key('capture-input')),
      'Netflix 390 四個人分',
    );
    await tester.tap(find.byKey(const Key('ai-capture')));
    await tester.pumpAndSettle();

    expect(find.text('交易類型'), findsOneWidget);
    expect(find.text('發生日期'), findsOneWidget);
    expect(find.text('計費週期'), findsOneWidget);
    expect(find.text('分帳人數'), findsOneWidget);
    expect(find.textContaining('NT\$ 98'), findsOneWidget);
  });

  testWidgets('without AI consent the primary action is manual entry', (
    tester,
  ) async {
    final controller = await createController(mode: AppMode.authenticated);
    await openCapture(tester, controller);

    expect(find.byKey(const Key('ai-consent-notice')), findsOneWidget);
    expect(find.byKey(const Key('capture-input')), findsNothing);
    expect(find.byKey(const Key('ai-capture')), findsNothing);
    final manual = find.byKey(const Key('manual-capture'));
    expect(manual.hitTestable(), findsOne);
    expect(
      tester.widget(manual),
      isA<FilledButton>(),
      reason: 'manual entry becomes the primary button',
    );
    await tester.tap(manual);
    await tester.pumpAndSettle();
    expect(find.text('確認草稿'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('read-only mode explains itself and offers no input', (
    tester,
  ) async {
    final controller = await createController(canWrite: false);
    await openCapture(tester, controller);

    expect(find.text('目前是唯讀模式'), findsOneWidget);
    expect(find.byKey(const Key('capture-input')), findsNothing);
    expect(find.byKey(const Key('manual-capture')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('defensively normalizes a contradictory AI draft', (
    tester,
  ) async {
    final draft = CaptureDraft(
      draftId: 'contradictory-ai',
      type: MoneyEventType.expense,
      amountMinor: 1500,
      currency: 'TWD',
      category: MoneyCategory.income,
      occurredAt: DateTime.parse('2026-07-13T12:00:00+08:00'),
      confidence: 0.8,
      missingFields: const [],
      needsConfirmation: true,
      source: CaptureSource.liangjieAi,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DraftEditor(draft: draft, busy: false, onConfirm: (_) {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('其他'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final size in const [Size(375, 812), Size(320, 640)]) {
    for (final scale in const [1.0, 2.0]) {
      for (final theme in [ThemeMode.light, ThemeMode.dark]) {
        testWidgets('layout ${size.width.toInt()}x${size.height.toInt()} '
            '${scale}x text ${theme.name}: actions stay reachable', (
          tester,
        ) async {
          final controller = await createController();
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await tester.pumpWidget(
            ChangeNotifierProvider.value(
              value: controller,
              child: MaterialApp(
                theme: theme == ThemeMode.light
                    ? FutureMintTheme.light()
                    : FutureMintTheme.dark(),
                home: const CaptureScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('ai-capture')).hitTestable(), findsOne);
          expect(
            find.byKey(const Key('manual-capture')).hitTestable(),
            findsOne,
          );
          // Both bottom buttons share one height.
          expect(
            tester.getSize(find.byKey(const Key('ai-capture'))).height,
            tester.getSize(find.byKey(const Key('manual-capture'))).height,
          );
          expect(tester.takeException(), isNull);

          await tester.enterText(
            find.byKey(const Key('capture-input')),
            'Netflix 390 四個人分',
          );
          await tester.tap(find.byKey(const Key('ai-capture')));
          await tester.pumpAndSettle();
          expect(
            find.byKey(const Key('capture-confirm')).hitTestable(),
            findsOne,
          );
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  String inputText(WidgetTester tester) => tester
      .widget<TextField>(find.byKey(const Key('capture-input')))
      .controller!
      .text;

  Future<void> parse(WidgetTester tester, String text) async {
    await tester.enterText(find.byKey(const Key('capture-input')), text);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ai-capture')));
    await tester.pumpAndSettle();
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('a partly saved batch keeps edits and cannot be read twice', (
    tester,
  ) async {
    final controller = await createController();
    final before = controller.events.length;
    await openCapture(tester, controller);
    await parse(tester, '早餐 50，午餐 80');
    expect(find.byType(DraftEditor), findsNWidgets(2));
    expect(find.byKey(const Key('capture-reparse')), findsOneWidget);

    final lunch = find.byKey(const Key('draft-amount')).at(1);
    await tester.ensureVisible(lunch);
    await tester.enterText(lunch, '123');
    await tapVisible(tester, find.byKey(const Key('draft-submit')).first);

    expect(controller.events.length, before + 1);
    expect(find.byKey(const Key('capture-batch-notice')), findsOneWidget);
    expect(find.textContaining('還有 1 筆待確認'), findsOneWidget);
    expect(inputText(tester), isEmpty);
    expect(find.byKey(const Key('capture-reparse')), findsNothing);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('draft-amount')))
          .controller!
          .text,
      '123',
    );

    // New text cannot replace the unsaved lunch either.
    await tester.enterText(find.byKey(const Key('capture-input')), '晚餐 90');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byType(DraftEditor), findsOneWidget);

    await tester.tap(find.byKey(const Key('capture-confirm')));
    await tester.pumpAndSettle();
    expect(controller.events.length, before + 2);
    expect(controller.lastSavedEvent?.amountMinor, 123);
    expect(inputText(tester), '晚餐 90');
    expect(tester.takeException(), isNull);
  });

  testWidgets('text typed after the draft survives saving that draft', (
    tester,
  ) async {
    final controller = await createController();
    await openCapture(tester, controller);
    await parse(tester, '今天買珍奶 75');
    await tester.enterText(find.byKey(const Key('capture-input')), '早餐 50');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('capture-confirm')));
    await tester.pumpAndSettle();
    expect(controller.lastSavedEvent?.amountMinor, 75);
    expect(inputText(tester), '早餐 50');
  });

  testWidgets('an unwanted draft can be dropped without saving', (
    tester,
  ) async {
    final controller = await createController();
    final before = controller.events.length;
    await openCapture(tester, controller);
    await parse(tester, '今天買珍奶 75');
    await tapVisible(tester, find.byKey(const Key('draft-discard')));
    expect(find.byType(DraftEditor), findsNothing);
    expect(controller.events.length, before);
  });

  testWidgets('a head count out of range asks for a correction', (
    tester,
  ) async {
    final controller = await createController();
    final before = controller.events.length;
    await openCapture(tester, controller);
    await parse(tester, '晚餐 500 元 21人分');
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('capture-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('請選擇 2 到 20 人。'), findsOneWidget);
    expect(controller.events.length, before);
  });

  testWidgets('a split below one dollar each asks for a correction', (
    tester,
  ) async {
    final controller = await createController();
    final before = controller.events.length;
    await openCapture(tester, controller);
    await parse(tester, '晚餐 30 元 3人分');
    await tester.enterText(find.byKey(const Key('draft-amount')), '1');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('capture-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('每人分不到 1 元，請調整金額或人數。'), findsOneWidget);
    // Caught in the form, before anything was sent.
    expect(controller.errorMessage, isNull);
    expect(controller.events.length, before);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a save without an answer locks the draft until confirmed', (
    tester,
  ) async {
    final base = await createController();
    final repository = LosingRepo()..loseDraft = true;
    final controller = AppController(
      repository: repository,
      mode: base.mode,
      servicePolicy: base.servicePolicy,
    );
    await controller.initialize();
    await openCapture(tester, controller);
    await parse(tester, '今天買珍奶 75');
    await tester.enterText(find.byKey(const Key('draft-amount')), '80');
    await tester.tap(find.byKey(const Key('capture-confirm')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('draft-unconfirmed')), findsOneWidget);
    expect(find.text('再次確認'), findsOneWidget);
    expect(find.byKey(const Key('draft-discard')), findsNothing);
    expect(find.byKey(const Key('capture-reparse')), findsNothing);
    final amount = tester.widget<TextField>(
      find.byKey(const Key('draft-amount')),
    );
    expect(amount.enabled, isFalse);
    expect(amount.controller!.text, '80');

    await tester.tap(find.byKey(const Key('capture-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('draft-unconfirmed')), findsNothing);
    expect(repository.draftKeys, hasLength(2));
    expect(repository.draftKeys.toSet(), hasLength(1));
    expect(controller.lastSavedEvent?.amountMinor, 80);
    expect(controller.events, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  test('the saved card follows later edits and deletion', () async {
    final controller = await createController();
    controller.startManualCapture();
    await controller.saveDraft(
      controller.captureResult!.drafts.single.copyWith(amountMinor: 90),
    );
    final saved = controller.lastSavedEvent!;
    await controller.deleteMoneyEvent(saved.id);
    expect(controller.lastSavedEvent, isNull);
  });

  testWidgets('very large amounts fit on a small screen with large text', (
    tester,
  ) async {
    final controller = await createController();
    await openCapture(
      tester,
      controller,
      size: const Size(320, 640),
      textScale: 2,
    );
    await tester.tap(find.byKey(const Key('manual-capture')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('draft-amount')), '100000000');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('capture-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('capture-saved')), findsOneWidget);
    final amount = tester.getRect(find.text('-NT\$ 100,000,000'));
    expect(amount.right, lessThanOrEqualTo(320));
    expect(tester.takeException(), isNull);
  });

  testWidgets('large text stacks the paired buttons and keeps the bell clear', (
    tester,
  ) async {
    final manual = find.byKey(const Key('manual-capture'));
    final ai = find.byKey(const Key('ai-capture'));
    final controller = await createController();
    await openCapture(tester, controller);
    expect(tester.getTopLeft(manual).dy, tester.getTopLeft(ai).dy);
    expect(tester.getSize(manual).width, tester.getSize(ai).width);
    final badge = tester.getSize(find.byType(Badge).hitTestable().first);

    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(ai).dy,
      greaterThan(tester.getBottomLeft(manual).dy),
    );
    expect(tester.getSize(manual).width, tester.getSize(ai).width);
    expect(tester.getSize(find.byType(Badge).hitTestable().first), badge);
    final count = tester.widget<Text>(
      find.descendant(
        of: find.byType(Badge).hitTestable().first,
        matching: find.byType(Text),
      ),
    );
    expect(count.textScaler, TextScaler.noScaling);
    expect(tester.takeException(), isNull);
  });
}
