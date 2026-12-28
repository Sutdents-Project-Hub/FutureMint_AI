import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremint_app/app/future_mint_app.dart';
import 'package:futuremint_app/core/launch_models.dart';
import 'package:futuremint_app/core/models.dart';
import 'package:futuremint_app/data/guest_repository.dart';
import 'package:futuremint_app/design/theme.dart';
import 'package:futuremint_app/features/subscriptions/subscription_coach.dart';
import 'package:futuremint_app/reminders/subscription_reminders.dart';
import 'package:futuremint_app/shared/date_text.dart' show daysUntil;
import 'package:futuremint_app/state/app_controller.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widget_test.dart';

Future<void> addSubscription(
  AppController controller, {
  String name = '音樂 QA',
  int amount = 120,
  BillingCycle cycle = BillingCycle.monthly,
}) async {
  final saved = await controller.saveSubscription(
    SubscriptionInput(
      name: name,
      amountMinor: amount,
      billingCycle: cycle,
      anchorDate: DateTime.now(),
    ),
    idempotencyKey: 'key-$name',
  );
  expect(saved, isTrue);
}

Future<GoRouter> openSubscriptions(
  WidgetTester tester,
  AppController controller, {
  Size size = const Size(375, 812),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(FutureMintApp(controller: controller));
  await tester.pumpAndSettle();
  final router = GoRouter.of(tester.element(find.byType(NavigationBar)));
  router.push('/subscriptions');
  await tester.pumpAndSettle();
  return router;
}

Future<void> enterPrice(WidgetTester tester, String value) async {
  await tester.ensureVisible(find.byKey(const Key('plan-price')));
  await tester.enterText(find.byKey(const Key('plan-price')), value);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('empty page explains itself and offers to add', (tester) async {
    final controller = await createController();
    controller.subscriptions = const SubscriptionCollection(
      items: [],
      legacyCandidates: [],
    );
    await openSubscriptions(tester, controller);

    expect(find.text('訂閱'), findsWidgets);
    expect(find.text('每月固定支出'), findsOneWidget);
    expect(find.text('NT\$ 0'), findsWidgets);
    expect(find.text('還沒有追蹤中的訂閱'), findsOneWidget);
    expect(find.byKey(const Key('add-subscription')).hitTestable(), findsOne);
    await tester.ensureVisible(find.text('換方案試算'));
    expect(find.textContaining('先新增一項訂閱'), findsOneWidget);
    expect(find.byKey(const Key('plan-price')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('add, edit and stop tracking a subscription', (tester) async {
    final controller = await createController();
    controller.subscriptions = const SubscriptionCollection(
      items: [],
      legacyCandidates: [],
    );
    await openSubscriptions(tester, controller);

    // Add.
    await tester.tap(find.byKey(const Key('add-subscription')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), '影音 QA');
    await tester.enterText(find.byType(TextFormField).at(1), '120');
    await tester.tap(find.byKey(const Key('subscription-save')));
    await tester.pumpAndSettle();
    expect(find.byType(TextFormField), findsNothing);
    final item = controller.subscriptions.items.singleWhere(
      (s) => s.name == '影音 QA',
    );
    expect(item.amountMinor, 120);
    expect(find.text('影音 QA'), findsWidgets);
    final next = item.nextBillingDate;
    expect(find.text('每月 · ${next.month}/${next.day} 續訂'), findsOneWidget);
    final days = daysUntil(next, DateTime.now());
    expect(find.text(days == 0 ? '今天' : '還有 $days 天'), findsOneWidget);
    expect(find.text('1 項'), findsOneWidget);
    expect(find.text('NT\$ 1,440'), findsOneWidget); // 120 * 12

    // Edit by tapping the row.
    await tester.tap(find.text('影音 QA').first);
    await tester.pumpAndSettle();
    expect(find.text('編輯訂閱'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(1), '150');
    await tester.tap(find.byKey(const Key('subscription-save')));
    await tester.pumpAndSettle();
    expect(controller.subscriptions.items.single.amountMinor, 150);
    expect(controller.subscriptions.items.single.id, item.id);

    // Stop tracking, first declining then confirming.
    await tester.tap(find.byTooltip('訂閱操作：影音 QA'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('停止追蹤'));
    await tester.pumpAndSettle();
    expect(find.text('停止追蹤「影音 QA」？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(controller.subscriptions.items.single.active, isTrue);

    await tester.tap(find.byTooltip('訂閱操作：影音 QA'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('停止追蹤'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '停止追蹤'));
    await tester.pumpAndSettle();
    expect(controller.subscriptions.items.where((s) => s.active), isEmpty);
    expect(find.text('還沒有追蹤中的訂閱'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the list is ordered by the next renewal date', (tester) async {
    final controller = await createController();
    await addSubscription(controller, name: '甲', amount: 100);
    await addSubscription(controller, name: '乙', amount: 200);
    final soonest = [...controller.subscriptions.items]
      ..sort((a, b) => a.nextBillingDate.compareTo(b.nextBillingDate));
    await openSubscriptions(tester, controller);

    final first = tester.getTopLeft(find.text(soonest.first.name).first).dy;
    final second = tester.getTopLeft(find.text(soonest.last.name).first).dy;
    expect(first, lessThanOrEqualTo(second));
    expect(find.text('2 項'), findsOneWidget);
  });

  testWidgets('old subscription payments can be added to tracking', (
    tester,
  ) async {
    final controller = await createController();
    expect(controller.subscriptions.legacyCandidates, isNotEmpty);
    final payment = controller.subscriptions.legacyCandidates.first;
    final name = payment.merchant!;
    await openSubscriptions(tester, controller);

    await tester.ensureVisible(find.text('從紀錄發現'));
    expect(find.text(name), findsOneWidget);
    await tester.tap(find.text('加入追蹤').first);
    await tester.pumpAndSettle();
    expect(find.text('這筆舊付款會保留。請確認方案與下次續訂日，不會再記一次付款。'), findsOne);
    expect(
      tester
          .widget<TextFormField>(find.byType(TextFormField).first)
          .controller!
          .text,
      name,
    );
    await tester.tap(find.byKey(const Key('subscription-save')));
    await tester.pumpAndSettle();
    expect(controller.subscriptions.items.any((s) => s.name == name), isTrue);
    expect(controller.subscriptions.legacyCandidates, isEmpty);
    expect(find.text('從紀錄發現'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  group('plan trial', () {
    testWidgets('shows no real plans and calls no one', (tester) async {
      final controller = await createController();
      await addSubscription(controller);
      await openSubscriptions(tester, controller);

      await tester.ensureVisible(find.text('換方案試算'));
      expect(find.text('合成方案'), findsNothing);
      expect(find.textContaining('並非即時市場資訊'), findsNothing);
      expect(find.textContaining('不是真實方案'), findsOneWidget);
      expect(find.textContaining('輸入新方案的價格'), findsOneWidget);
      expect(find.byKey(const Key('plan-trial-result')), findsNothing);
    });

    testWidgets('a pricier monthly plan', (tester) async {
      final controller = await createController();
      await addSubscription(controller, amount: 120);
      await openSubscriptions(tester, controller);

      await enterPrice(tester, '300');
      expect(find.text('每月多 NT\$ 180'), findsOneWidget);
      expect(find.textContaining('一年多 NT\$ 2,160'), findsOneWidget);
      expect(find.textContaining('目前每月約 NT\$ 120'), findsOneWidget);
    });

    testWidgets('a yearly plan split between people', (tester) async {
      final controller = await createController();
      await addSubscription(controller, amount: 120);
      await openSubscriptions(tester, controller);

      await enterPrice(tester, '1200');
      await tester.tap(find.text('年繳').last);
      await tester.pumpAndSettle();
      // 1200 a year alone is 100 a month: NT$ 20 less than today.
      expect(find.text('每月少 NT\$ 20'), findsOneWidget);
      expect(find.textContaining('一年少 NT\$ 240'), findsOneWidget);

      await tester.tap(find.byKey(const Key('plan-people')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('4 人').last);
      await tester.pumpAndSettle();
      // 1200 / 4 = 300 a year = 25 a month.
      expect(find.text('每月少 NT\$ 95'), findsOneWidget);
      expect(find.textContaining('新方案每月約 NT\$ 25'), findsOneWidget);
    });

    testWidgets('free and equal prices are handled', (tester) async {
      final controller = await createController();
      await addSubscription(controller, amount: 120);
      await openSubscriptions(tester, controller);

      await enterPrice(tester, '0');
      expect(find.text('每月少 NT\$ 120'), findsOneWidget);
      await enterPrice(tester, '120');
      expect(find.text('費用差不多'), findsOneWidget);
      expect(find.textContaining('一年一樣'), findsOneWidget);
    });

    testWidgets('oversized or invalid prices show an error, not a result', (
      tester,
    ) async {
      final controller = await createController();
      await addSubscription(controller);
      await openSubscriptions(tester, controller);

      await enterPrice(tester, '99999999999999999999');
      expect(find.textContaining('請輸入 0 到'), findsOneWidget);
      expect(find.byKey(const Key('plan-trial-result')), findsNothing);
      await enterPrice(tester, '12.5');
      expect(find.textContaining('請輸入 0 到'), findsOneWidget);
      await enterPrice(tester, '');
      expect(find.textContaining('請輸入 0 到'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('renewal reminders', () {
    const channel = MethodChannel('test-coach-reminders');
    var permission = 'notDetermined';
    var openedSettings = false;

    setUp(() {
      permission = 'notDetermined';
      openedSettings = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            switch (call.method) {
              case 'setEnabled':
                final wanted = (call.arguments as Map)['enabled'] == true;
                return {
                  'enabled': wanted && permission != 'denied',
                  'permission': permission,
                };
              case 'openSettings':
                openedSettings = true;
                return true;
              default:
                return {'enabled': false, 'permission': permission};
            }
          });
    });
    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    Future<AppController> withReminders() async {
      SharedPreferences.setMockInitialValues({});
      final reminders = SubscriptionReminders(
        channel: channel,
        supported: true,
      );
      await reminders.bind('owner-1');
      final controller = AppController(
        repository: await GuestRepository.create(),
        mode: AppMode.guest,
        reminders: reminders,
      );
      await controller.initialize();
      return controller;
    }

    testWidgets('only asks for permission after the user turns it on', (
      tester,
    ) async {
      final controller = await withReminders();
      await openSubscriptions(tester, controller);
      await tester.ensureVisible(
        find.byKey(const Key('subscription-reminder-toggle')),
      );
      expect(controller.reminders!.enabled, isFalse);
      expect(
        find.byKey(const Key('subscription-reminder-permission')),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('subscription-reminder-toggle')));
      await tester.pumpAndSettle();
      expect(controller.reminders!.enabled, isTrue);
      expect(
        tester
            .widget<SwitchListTile>(
              find.byKey(const Key('subscription-reminder-toggle')),
            )
            .value,
        isTrue,
      );
    });

    testWidgets('a denied permission points to system settings', (
      tester,
    ) async {
      permission = 'denied';
      final controller = await withReminders();
      await openSubscriptions(tester, controller);
      await tester.ensureVisible(
        find.byKey(const Key('subscription-reminder-toggle')),
      );
      await tester.tap(find.byKey(const Key('subscription-reminder-toggle')));
      await tester.pumpAndSettle();

      expect(controller.reminders!.enabled, isFalse);
      expect(
        find.byKey(const Key('subscription-reminder-permission')),
        findsOneWidget,
      );
      await tester.ensureVisible(
        find.byKey(const Key('subscription-reminder-settings')),
      );
      await tester.tap(find.byKey(const Key('subscription-reminder-settings')));
      await tester.pumpAndSettle();
      expect(openedSettings, isTrue);
    });

    testWidgets('platforms without local notifications hide the card', (
      tester,
    ) async {
      final controller = await createController();
      await openSubscriptions(tester, controller);
      expect(find.text('續訂提醒'), findsNothing);
    });
  });

  testWidgets('read-only mode allows stopping but not adding', (tester) async {
    final controller = await createController();
    await addSubscription(controller);
    final readOnly = AppController(
      repository: controller.repository,
      mode: AppMode.guest,
      canWrite: false,
    );
    await readOnly.initialize();
    await openSubscriptions(tester, readOnly);

    expect(find.text('目前是唯讀模式'), findsOneWidget);
    expect(find.byKey(const Key('add-subscription')), findsNothing);
    await tester.tap(find.text('音樂 QA').first);
    await tester.pumpAndSettle();
    expect(find.byType(TextFormField), findsNothing);
    await tester.tap(find.byTooltip('訂閱操作：音樂 QA'));
    await tester.pumpAndSettle();
    expect(find.text('編輯'), findsNothing);
    expect(find.text('停止追蹤'), findsOneWidget);
  });

  for (final size in const [Size(375, 812), Size(320, 640)]) {
    for (final scale in const [1.0, 2.0]) {
      for (final theme in [ThemeMode.light, ThemeMode.dark]) {
        testWidgets('layout ${size.width.toInt()}x${size.height.toInt()} '
            '${scale}x text ${theme.name}: page and editor stay usable', (
          tester,
        ) async {
          final controller = await createController();
          await addSubscription(controller);
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetViewInsets);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await tester.pumpWidget(
            ChangeNotifierProvider.value(
              value: controller,
              child: MaterialApp(
                theme: theme == ThemeMode.light
                    ? FutureMintTheme.light()
                    : FutureMintTheme.dark(),
                home: const SubscriptionCoachScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(const Key('add-subscription')).hitTestable(),
            findsOne,
          );
          expect(tester.takeException(), isNull);

          // The trial card lays out too.
          await tester.ensureVisible(find.byKey(const Key('plan-price')));
          await tester.enterText(find.byKey(const Key('plan-price')), '300');
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          // The editor keeps its fields and button clear of the keyboard.
          await tester.ensureVisible(find.byKey(const Key('add-subscription')));
          await tester.tap(find.byKey(const Key('add-subscription')));
          await tester.pumpAndSettle();
          tester.view.viewInsets = FakeViewPadding(bottom: size.height * .4);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.ensureVisible(find.byType(TextFormField).at(1));
          await tester.pumpAndSettle();
          await tester.tap(find.byType(TextFormField).at(1));
          await tester.pumpAndSettle();
          final keyboardTop = size.height - size.height * .4;
          final save = tester.getRect(
            find.byKey(const Key('subscription-save')),
          );
          expect(save.bottom, lessThanOrEqualTo(keyboardTop));
          expect(
            find.byKey(const Key('subscription-save')).hitTestable(),
            findsOne,
          );
          expect(
            tester.getRect(find.byType(TextFormField).at(1)).bottom,
            lessThanOrEqualTo(save.top),
          );
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
