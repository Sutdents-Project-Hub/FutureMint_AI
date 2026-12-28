import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremint_app/app/future_mint_app.dart';
import 'package:futuremint_app/core/launch_models.dart';
import 'package:futuremint_app/core/models.dart';
import 'package:futuremint_app/design/soft_components.dart';
import 'package:go_router/go_router.dart';

import '../widget_test.dart';
import 'notification_center_test.dart'
    show attention, insightsWith, openNotifications;
import 'records_screen_test.dart' show eventAt, openRecords;

void main() {
  testWidgets('same-day records share one card with the date above it', (
    tester,
  ) async {
    final controller = await createController();
    final day = DateTime.parse('2026-12-28T10:00:00+08:00');
    controller.events = [
      eventAt('a', MoneyEventType.expense, day, '早餐'),
      eventAt(
        'b',
        MoneyEventType.expense,
        day.subtract(const Duration(hours: 1)),
        '捷運',
      ),
      eventAt(
        'c',
        MoneyEventType.expense,
        day.subtract(const Duration(hours: 2)),
        '飲料',
      ),
      eventAt(
        'd',
        MoneyEventType.expense,
        day.subtract(const Duration(days: 1)),
        '昨天',
      ),
    ];
    await openRecords(tester, controller);

    final groups = find.byType(GroupedList);
    expect(groups, findsNWidgets(2));
    final first = groups.first;
    for (final name in ['早餐', '捷運', '飲料']) {
      expect(
        find.descendant(of: first, matching: find.text(name)),
        findsOneWidget,
      );
    }
    expect(find.descendant(of: first, matching: find.text('昨天')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty subscriptions show one empty state and no zero totals', (
    tester,
  ) async {
    final controller = await createController();
    controller.subscriptions = const SubscriptionCollection(
      items: [],
      legacyCandidates: [],
    );
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(FutureMintApp(controller: controller));
    await tester.pumpAndSettle();
    GoRouter.of(
      tester.element(find.byType(Scaffold).last),
    ).push('/subscriptions');
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('subscription-empty')), findsOneWidget);
    expect(find.byKey(const Key('subscription-summary')), findsNothing);
    expect(find.textContaining('NT\$ 0'), findsNothing);
    expect(find.text('換方案試算'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a notification title keeps to two lines at 320 wide', (
    tester,
  ) async {
    final controller = await createController();
    controller.insights = insightsWith(const [attention]);
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(FutureMintApp(controller: controller));
    await tester.pumpAndSettle();
    GoRouter.of(
      tester.element(find.byType(NavigationBar)),
    ).push('/notifications');
    await tester.pumpAndSettle();

    final title = find.textContaining('續訂前先問一次');
    expect(title, findsOneWidget);
    final style =
        tester.widget<Text>(title).style ??
        DefaultTextStyle.of(tester.element(title)).style;
    final height = tester.getSize(title).height;
    expect(
      height,
      lessThanOrEqualTo((style.fontSize ?? 16) * (style.height ?? 1.5) * 2 + 1),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('notification rows still open at 320 wide', (tester) async {
    final controller = await createController();
    controller.insights = insightsWith(const [attention]);
    final router = await openNotifications(
      tester,
      controller,
      size: const Size(320, 568),
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('續訂前先問一次'));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, attention.actionPath);
    expect(tester.takeException(), isNull);
  });

  test('logged-in feature pages only use the crew illustration set', () {
    final allowed = RegExp(
      r'assets/images/(mascot_yellow|mascot_orange|crew_[a-z_]+)\.',
    );
    final any = RegExp(r'assets/images/[A-Za-z0-9_]+\.[a-z]+');
    final offenders = <String>[];
    for (final file
        in Directory('lib/features')
            .listSync(recursive: true)
            .whereType<File>()
            .where(
              (f) => f.path.endsWith('.dart') && !f.path.contains('/auth/'),
            )) {
      for (final m in any.allMatches(file.readAsStringSync())) {
        if (!allowed.hasMatch(m.group(0)!)) {
          offenders.add('${file.path}: ${m.group(0)}');
        }
      }
    }
    expect(offenders, isEmpty);
  });
}
