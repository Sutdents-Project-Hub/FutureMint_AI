import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremint_app/app/future_mint_app.dart';
import 'package:futuremint_app/design/soft_components.dart';
import 'package:futuremint_app/design/tokens.dart';
import 'package:go_router/go_router.dart';

import '../widget_test.dart';

void main() {
  testWidgets('anchors the learning-plan mascot to the card top edge', (
    tester,
  ) async {
    final controller = await createController();
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(FutureMintApp(controller: controller));
    await tester.pumpAndSettle();
    await tester.tap(find.text('學習').last);
    await tester.pumpAndSettle();

    final cardRect = tester.getRect(
      find.byKey(const Key('learning-plan-card')),
    );
    final mascotRect = tester.getRect(
      find.byKey(const Key('learning-plan-mascot')),
    );
    expect(
      mascotRect.top + mascotRect.height * (642 / 744),
      closeTo(cardRect.top, .1),
    );
    expect(mascotRect.top, lessThan(cardRect.top));
    expect(mascotRect.right, lessThanOrEqualTo(cardRect.right));
    expect(mascotRect.bottom, lessThanOrEqualTo(cardRect.bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('lesson records one realistic next action', (tester) async {
    final controller = await createController();
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(FutureMintApp(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.text('學習').last);
    await tester.pumpAndSettle();
    final currentModule = tester.widget<CircleAvatar>(
      find.byKey(const Key('learning-plan-module-0')),
    );
    expect(currentModule.backgroundColor, FutureMintTokens.mint);
    expect(currentModule.foregroundColor, FutureMintTokens.paper);
    await tester.ensureVisible(find.byKey(const Key('learning-start-button')));
    await tester.tap(find.byKey(const Key('learning-start-button')));
    await tester.pumpAndSettle();
    for (var step = 0; step < 2; step++) {
      await tester.tap(find.byKey(const Key('learning-next-button')));
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(find.text('先檢查一項固定訂閱'));
    await tester.tap(find.text('先檢查一項固定訂閱'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('learning-color-block')), findsOneWidget);
    expect(find.text('4 / 4 · 回饋'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(SoftCard),
        matching: find.byType(SoftCard),
      ),
      findsNothing,
    );
    expect(find.textContaining('你的下一步'), findsOneWidget);
    expect(controller.lesson?.selectedOption, '先檢查一項固定訂閱');
    expect(tester.takeException(), isNull);
  });

  testWidgets('subscription page shows only plans the user entered', (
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

    GoRouter.of(
      tester.element(find.byType(Scaffold).last),
    ).push('/subscriptions');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('subscription-summary')), findsOneWidget);
    expect(find.textContaining('合成方案'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
