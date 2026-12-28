import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremint_app/app/future_mint_app.dart';
import 'package:futuremint_app/core/models.dart';
import 'package:futuremint_app/design/theme.dart';
import 'package:futuremint_app/features/notifications/notification_center_screen.dart';
import 'package:futuremint_app/state/app_controller.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../widget_test.dart';

FinancialInsights insightsWith(List<InsightNotice> notices) =>
    FinancialInsights(
      generatedAt: DateTime(2026, 12, 28),
      monthlyCashflow: const [],
      needMinor: 0,
      wantMinor: 0,
      uncertainMinor: 0,
      subscriptionMinor: 0,
      summary: '',
      notices: notices,
    );

const attention = InsightNotice(
  id: 'a',
  kind: InsightKind.subscription,
  level: InsightLevel.attention,
  title: '續訂前先問一次',
  message: '影音即將續訂。',
  actionPath: '/subscriptions',
  amountMinor: 390,
);
const info = InsightNotice(
  id: 'b',
  kind: InsightKind.spending,
  level: InsightLevel.info,
  title: '想要支出比較高',
  message: '挑一筆延後看看。',
  actionPath: '/records',
  amountMinor: 1200,
);
const positive = InsightNotice(
  id: 'c',
  kind: InsightKind.saving,
  level: InsightLevel.positive,
  title: '存下來的錢',
  message: '放進時間模擬。',
  actionPath: '/future-seed',
);

Future<GoRouter> openNotifications(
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
  router.push('/notifications');
  await tester.pumpAndSettle();
  return router;
}

void main() {
  testWidgets('each notice is one row with title, line, amount and severity', (
    tester,
  ) async {
    final controller = await createController();
    controller.insights = insightsWith(const [attention, info, positive]);
    await openNotifications(tester, controller);

    expect(find.text('提醒'), findsWidgets);
    expect(find.text('續訂前先問一次'), findsOneWidget);
    expect(find.text('影音即將續訂。'), findsOneWidget);
    expect(find.text('NT\$ 390'), findsOneWidget);
    expect(find.text('NT\$ 1,200'), findsOneWidget);
    // Severity is written out and has its own icon, not just a colour.
    expect(find.text('需要留意'), findsOneWidget);
    expect(find.text('小提醒'), findsOneWidget);
    expect(find.text('做得好'), findsOneWidget);
    expect(find.byIcon(Icons.priority_high_rounded), findsOneWidget);
    expect(find.byIcon(Icons.info_outline_rounded), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_outline_rounded), findsOneWidget);
    expect(find.byKey(const Key('notifications-empty')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping a row opens its destination', (tester) async {
    final controller = await createController();
    controller.insights = insightsWith(const [attention, info]);
    final router = await openNotifications(tester, controller);

    // A tab destination switches tabs.
    await tester.tap(find.text('想要支出比較高'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('records-tabs')), findsOneWidget);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/records');

    // A detail destination stacks on top.
    router.push('/notifications');
    await tester.pumpAndSettle();
    await tester.tap(find.text('續訂前先問一次'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('subscription-empty')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the back button returns from the list', (tester) async {
    final controller = await createController();
    controller.insights = insightsWith(const [info]);
    await openNotifications(tester, controller);
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('返回'), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('no notices shows a calm empty state', (tester) async {
    final controller = await createController();
    controller.insights = insightsWith(const []);
    await openNotifications(tester, controller);

    expect(find.byKey(const Key('notifications-empty')), findsOneWidget);
    expect(find.text('目前沒有提醒'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final size in const [Size(375, 812), Size(320, 640)]) {
    for (final scale in const [1.0, 2.0]) {
      for (final theme in [ThemeMode.light, ThemeMode.dark]) {
        testWidgets('layout ${size.width.toInt()}x${size.height.toInt()} '
            '${scale}x text ${theme.name}: rows lay out and are tappable', (
          tester,
        ) async {
          final controller = await createController();
          controller.insights = insightsWith(const [attention, info, positive]);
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
                home: const NotificationCenterScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('續訂前先問一次').hitTestable(), findsOne);
          for (final row in tester.widgetList<InkWell>(find.byType(InkWell))) {
            expect(row.onTap, isNotNull);
          }
          for (final rect in [
            for (final element in find.byType(InkWell).evaluate())
              tester.getRect(find.byWidget(element.widget)),
          ]) {
            expect(rect.height, greaterThanOrEqualTo(48));
          }
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
