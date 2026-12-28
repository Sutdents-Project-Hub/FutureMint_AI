import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremint_app/app/app_shell.dart';
import 'package:futuremint_app/app/future_mint_app.dart';
import 'package:futuremint_app/auth/auth_models.dart';
import 'package:futuremint_app/auth/service_policy.dart';
import 'package:futuremint_app/core/models.dart';
import 'package:futuremint_app/data/guest_repository.dart';
import 'package:futuremint_app/state/app_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppController> createController({
  AppMode mode = AppMode.guest,
  bool canWrite = true,
  String? accountEmail,
  AiConsentStatus aiConsent = const AiConsentStatus.notGranted(),
  Future<AiConsentStatus> Function(bool granted)? onAiConsentChanged,
  Future<void> Function(String password)? onDeleteAccount,
}) async {
  SharedPreferences.setMockInitialValues({});
  final controller = AppController(
    repository: await GuestRepository.create(),
    mode: mode,
    canWrite: canWrite,
    accountEmail: accountEmail,
    aiConsent: aiConsent,
    onAiConsentChanged: onAiConsentChanged,
    onDeleteAccount: onDeleteAccount,
    servicePolicy: const ServicePolicy(
      aiPolicyVersion: 'test-ai-policy-v1',
      aiDisplayName: 'OpenAI',
      aiProvider: 'openai',
      model: 'synthetic-requested-model',
      dataRecipients: ['test recipient'],
      dataTerms: '合成政策測試資料',
    ),
  );
  await controller.initialize();
  return controller;
}

void main() {
  testWidgets(
    'appearance settings change the rendered theme and localize controls',
    (tester) async {
      final controller = await createController();
      controller.setThemeMode(ThemeMode.light);
      await tester.pumpWidget(FutureMintApp(controller: controller));
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(Scaffold).first);
      expect(Theme.of(context).brightness, Brightness.light);
      expect(Localizations.localeOf(context), const Locale('zh', 'TW'));
      controller.setThemeMode(ThemeMode.dark);
      await tester.pumpAndSettle();
      expect(Theme.of(context).brightness, Brightness.dark);
      controller.setThemeMode(ThemeMode.light);
      await tester.pumpAndSettle();
      expect(Theme.of(context).brightness, Brightness.light);
    },
  );

  testWidgets('shows the home dashboard and guest disclosure', (tester) async {
    final controller = await createController();
    await tester.pumpWidget(FutureMintApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('FutureMint AI'), findsOneWidget);
    expect(find.text('訪客資料不會儲存'), findsOneWidget);
    expect(find.text('本月安心可用'), findsOneWidget);
    expect(find.text('記一筆'), findsWidgets);
    expect(find.byKey(const Key('dashboard-mascot')), findsOneWidget);
    expect(find.text('教練提醒'), findsOneWidget);
    expect(find.text('成長目標'), findsOneWidget);
    expect(find.text('近期紀錄'), findsOneWidget);
    expect(find.text('固定訂閱'), findsOneWidget);
  });

  testWidgets('uses bottom navigation on phone and rail on desktop', (
    tester,
  ) async {
    final controller = await createController();
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(FutureMintApp(controller: controller));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byKey(const Key('mobile-navigation-shell')), findsOneWidget);
    // Anchored bar: full width, flush with the bottom edge, equal item widths.
    final bar = tester.getRect(
      find.byKey(const Key('mobile-navigation-shell')),
    );
    expect(bar.left, 0);
    expect(bar.right, 375);
    expect(bar.bottom, 812);
    final items = find.byType(NavigationDestination);
    expect(items, findsNWidgets(5));
    for (var index = 0; index < 5; index++) {
      expect(
        tester.getCenter(items.at(index)).dx,
        moreOrLessEquals(375 / 10 * (index * 2 + 1), epsilon: .5),
      );
    }
    expect(find.text('訪客資料不會儲存'), findsOneWidget);

    tester.view.physicalSize = const Size(1200, 900);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('header, cards and icon glyphs share the page gutter', (
    tester,
  ) async {
    final controller = await createController();
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(FutureMintApp(controller: controller));
    await tester.pumpAndSettle();

    const gutter = 20.0;
    final hero = tester.getRect(find.byKey(const Key('dashboard-budget-hero')));
    final settings = tester.getRect(find.byIcon(Icons.settings_outlined));
    expect(hero.left, gutter);
    expect(hero.right, 393 - gutter);
    expect(settings.right, 393 - gutter);
    expect(tester.getRect(find.byType(BrandMark)).left, gutter);

    await tester.tap(find.byTooltip('設定'));
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.text('設定')).dx, moreOrLessEquals(393 / 2));
    expect(tester.getRect(find.byIcon(Icons.arrow_back_rounded)).left, gutter);
  });

  testWidgets('tabs keep their state and details return to where they opened', (
    tester,
  ) async {
    final controller = await createController();
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(FutureMintApp(controller: controller));
    await tester.pumpAndSettle();

    final scrollable = find.byType(Scrollable).first;
    await tester.drag(scrollable, const Offset(0, -320));
    await tester.pumpAndSettle();
    final offset = tester.state<ScrollableState>(scrollable).position.pixels;
    expect(offset, greaterThan(0));

    await tester.tap(find.byTooltip('設定'));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsNothing);
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);

    await tester.tap(find.byType(NavigationDestination).at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(NavigationDestination).at(0));
    await tester.pumpAndSettle();
    expect(
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .pixels,
      offset,
    );
  });

  testWidgets('keeps an AI consent notice visible for signed-in users', (
    tester,
  ) async {
    final controller = await createController(
      mode: AppMode.authenticated,
      accountEmail: 'student@example.com',
    );

    await tester.pumpWidget(FutureMintApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('ai-consent-notice')), findsOneWidget);
    expect(find.text('查看資料用途'), findsOneWidget);
  });

  testWidgets('keeps the budget hero, mascot and progress aligned', (
    tester,
  ) async {
    final controller = await createController();
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(FutureMintApp(controller: controller));
    await tester.pumpAndSettle();

    final progress = tester.widget<SizedBox>(
      find.byKey(const Key('dashboard-budget-progress')),
    );
    expect(progress.height, 10);
    expect(
      find.descendant(
        of: find.byKey(const Key('dashboard-budget-progress')),
        matching: find.byType(FractionallySizedBox),
      ),
      findsOneWidget,
    );
    final heroRect = tester.getRect(
      find.byKey(const Key('dashboard-budget-hero')),
    );
    final mascotRect = tester.getRect(
      find.byKey(const Key('dashboard-mascot')),
    );
    expect(mascotRect.left, greaterThanOrEqualTo(heroRect.left));
    expect(mascotRect.right, lessThanOrEqualTo(heroRect.right));
    expect(mascotRect.top, greaterThanOrEqualTo(heroRect.top));
    expect(mascotRect.bottom, lessThanOrEqualTo(heroRect.bottom));
  });

  testWidgets('keeps the phone dashboard usable at 200% text scale', (
    tester,
  ) async {
    final controller = await createController();
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(FutureMintApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('本月安心可用'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps every rail destination reachable in short landscape', (
    tester,
  ) async {
    final controller = await createController();
    tester.view.physicalSize = const Size(812, 375);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(FutureMintApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('short-rail-scroll')), findsOneWidget);
    await tester.ensureVisible(find.text('未來'));
    await tester.pumpAndSettle();
    expect(find.text('未來').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('uses compact dashboard when post-rail content is below 900', (
    tester,
  ) async {
    final controller = await createController();
    tester.view.physicalSize = const Size(1100, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(FutureMintApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('dashboard-compact-layout')), findsOneWidget);
    expect(find.byKey(const Key('dashboard-bento-layout')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('uses bento dashboard when content width reaches 900', (
    tester,
  ) async {
    final controller = await createController();
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(FutureMintApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('dashboard-bento-layout')), findsOneWidget);
    expect(find.byKey(const Key('dashboard-mascot')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('centers page content within a readable width on desktop', (
    tester,
  ) async {
    final controller = await createController();
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(FutureMintApp(controller: controller));
    await tester.pumpAndSettle();

    expect(
      tester.getSize(find.byKey(const Key('app-web-content-canvas'))).width,
      1920 - 264,
    );

    await tester.tap(find.text('紀錄').last);
    await tester.pumpAndSettle();

    final list = tester.getRect(find.byKey(const Key('records-list-surface')));
    expect(list.width, lessThanOrEqualTo(840));
    expect(list.center.dx, closeTo(264 + (1920 - 264) / 2, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps records in one bounded quiet list surface', (
    tester,
  ) async {
    final controller = await createController();
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(FutureMintApp(controller: controller));
    await tester.pumpAndSettle();
    await tester.tap(find.text('紀錄').last);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('records-list-surface')), findsOneWidget);
    expect(find.text('遊戲點數'), findsOneWidget);
    expect(find.text('珍奶'), findsOneWidget);
    expect(find.text('打工收入'), findsOneWidget);
    expect(find.text('影音訂閱'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opens the saved-event editor from a record action menu', (
    tester,
  ) async {
    final controller = await createController();
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(FutureMintApp(controller: controller));
    await tester.pumpAndSettle();
    await tester.tap(find.text('紀錄').last);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byTooltip('交易操作：遊戲點數'));
    await tester.tap(find.byTooltip('交易操作：遊戲點數'));
    await tester.pumpAndSettle();
    expect(find.text('編輯'), findsOneWidget);
    expect(find.text('刪除'), findsOneWidget);

    await tester.tap(find.text('編輯'));
    await tester.pumpAndSettle();
    expect(find.text('編輯交易'), findsOneWidget);
    expect(find.text('儲存變更'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps records usable on a phone at 200% text scale', (
    tester,
  ) async {
    final controller = await createController();
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(FutureMintApp(controller: controller));
    await tester.pumpAndSettle();
    await tester.tap(find.text('紀錄').last);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('records-list-surface')), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNWidgets(4));
    expect(tester.takeException(), isNull);
  });

  testWidgets('groups settings in one quiet surface', (tester) async {
    final controller = await createController();
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(FutureMintApp(controller: controller));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('設定'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('settings-grouped-surface')), findsOneWidget);
    expect(find.text('系統'), findsOneWidget);
    for (final (label, selected) in [
      ('系統', true),
      ('亮色', false),
      ('深色', false),
    ]) {
      final tile = tester.widget<ListTile>(
        find.ancestor(of: find.text(label), matching: find.byType(ListTile)),
      );
      expect(tile.selected, selected, reason: label);
    }
    expect(tester.takeException(), isNull);
  });
}
