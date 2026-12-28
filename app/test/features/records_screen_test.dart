import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremint_app/app/future_mint_app.dart';
import 'package:futuremint_app/core/launch_models.dart';
import 'package:futuremint_app/core/models.dart';
import 'package:futuremint_app/data/demo_repository.dart';
import 'package:futuremint_app/design/theme.dart';
import 'package:futuremint_app/features/records/analysis_widgets.dart';
import 'package:futuremint_app/features/records/records_screen.dart';
import 'package:futuremint_app/state/app_controller.dart';
import 'package:provider/provider.dart';

import '../widget_test.dart';

Future<void> openRecords(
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
  await tester.tap(
    size.width >= 720
        ? find.text('紀錄').last
        : find.byType(NavigationDestination).at(1),
  );
  await tester.pumpAndSettle();
}

MoneyEvent eventAt(String id, MoneyEventType type, DateTime at, String name) =>
    MoneyEvent(
      id: id,
      userId: 'u',
      type: type,
      amountMinor: 100,
      currency: 'TWD',
      category: type == MoneyEventType.income
          ? MoneyCategory.income
          : MoneyCategory.food,
      merchant: name,
      occurredAt: at,
      createdAt: at,
      updatedAt: at,
    );

/// 50 newer expenses in front of 5 older incomes.
class LongHistoryRepository extends GuestRepository {
  LongHistoryRepository(this.profile) : super.transient();
  final UserProfile profile;
  bool failTyped = false;
  final requested = <MoneyEventType?>[];

  @override
  Future<UserProfile> getProfile() async => profile;

  @override
  Future<List<MoneyEvent>> listMoneyEvents() async => [
    for (var i = 0; i < 55; i++)
      eventAt(
        'e${i.toString().padLeft(2, '0')}',
        i < 50 ? MoneyEventType.expense : MoneyEventType.income,
        DateTime.parse(
          '2026-12-28T10:00:00+08:00',
        ).subtract(Duration(hours: i)),
        i < 50 ? '支出$i' : '收入$i',
      ),
  ];

  @override
  Future<MoneyEventPage> listMoneyEventPage({
    String? cursor,
    MoneyEventType? type,
  }) {
    requested.add(type);
    if (failTyped && type != null) {
      throw const FormatException('合成測試：離線');
    }
    return super.listMoneyEventPage(cursor: cursor, type: type);
  }
}

/// Holds the delete until the test lets it finish.
class SlowDeleteRepository extends GuestRepository {
  SlowDeleteRepository(this.profile, this.records) : super.transient();
  final UserProfile profile;
  List<MoneyEvent> records;
  final gate = Completer<void>();

  @override
  Future<UserProfile> getProfile() async => profile;

  @override
  Future<List<MoneyEvent>> listMoneyEvents() async => records;

  @override
  Future<void> deleteMoneyEvent(String eventId) async {
    await gate.future;
    records = [
      for (final event in records)
        if (event.id != eventId) event,
    ];
  }
}

void main() {
  testWidgets('a filter finds records that are not loaded yet', (tester) async {
    final base = await createController();
    final repository = LongHistoryRepository(base.profile!);
    final controller = AppController(
      repository: repository,
      mode: AppMode.guest,
    );
    await controller.initialize();
    expect(controller.events, hasLength(50));
    expect(controller.nextEventsCursor, isNotNull);
    await openRecords(tester, controller);

    await tester.tap(find.widgetWithText(ChoiceChip, '收入'));
    await tester.pumpAndSettle();
    expect(find.text('這個分類還沒有紀錄'), findsNothing);
    expect(find.text('收入50'), findsOneWidget);
    expect(controller.visibleEvents, hasLength(5));
    expect(controller.hasMoreEvents, isFalse);

    // Offline: say the search is unfinished and offer a retry, not "none".
    await tester.tap(find.widgetWithText(ChoiceChip, '全部'));
    await tester.pumpAndSettle();
    repository.failTyped = true;
    await tester.tap(find.widgetWithText(ChoiceChip, '收入'));
    await tester.pumpAndSettle();
    expect(find.text('還沒找完這個分類'), findsOneWidget);
    repository.failTyped = false;
    final retry = find.byKey(const Key('load-more-records'));
    await tester.ensureVisible(retry);
    await tester.pumpAndSettle();
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(find.text('收入50'), findsOneWidget);

    // A refresh keeps the filter and asks for the type again.
    repository.requested.clear();
    await controller.reload();
    await tester.pumpAndSettle();
    expect(repository.requested, [null, MoneyEventType.income]);
    expect(controller.visibleEvents, hasLength(5));
    expect(tester.takeException(), isNull);
  });

  group('recordDayLabel', () {
    // 2026-12-28 is a Monday in Taipei.
    final now = DateTime.parse('2026-12-28T10:00:00+08:00');

    test('names today and yesterday', () {
      expect(
        recordDayLabel(DateTime.parse('2026-12-28T00:30:00+08:00'), now),
        '今天',
      );
      expect(
        recordDayLabel(DateTime.parse('2026-12-27T23:59:00+08:00'), now),
        '昨天',
      );
    });

    test('older days show date and weekday', () {
      expect(
        recordDayLabel(DateTime.parse('2026-12-24T20:00:00+08:00'), now),
        '12/24 週四',
      );
    });

    test('uses the Taipei day, not the UTC day', () {
      // 16:30 UTC on the 27th is already 00:30 on the 28th in Taipei.
      expect(recordDayLabel(DateTime.utc(2026, 12, 27, 16, 30), now), '今天');
    });

    test('other years include the year', () {
      expect(
        recordDayLabel(DateTime.parse('2025-12-24T20:00:00+08:00'), now),
        '2025/12/24 週三',
      );
    });
  });

  test('monthLabel turns a month key into a short label', () {
    expect(monthLabel('2026-12'), '12月');
    expect(monthLabel('2026-03'), '3月');
    expect(monthLabel('weird'), 'weird');
  });

  testWidgets('shows summary, filters and day groups; list is the default', (
    tester,
  ) async {
    final controller = await createController();
    final now = DateTime.now();
    controller.events = [
      eventAt('a', MoneyEventType.expense, now, '今天的飲料'),
      eventAt(
        'b',
        MoneyEventType.income,
        now.subtract(const Duration(days: 1)),
        '昨天的零用錢',
      ),
      eventAt(
        'c',
        MoneyEventType.expense,
        now.subtract(const Duration(days: 9)),
        '很久以前',
      ),
    ];
    await openRecords(tester, controller);

    expect(find.byKey(const Key('records-tabs')), findsOneWidget);
    expect(find.byKey(const Key('records-month-summary')), findsOneWidget);
    expect(find.text('本月支出'), findsOneWidget);
    expect(find.text('收入'), findsWidgets);
    expect(find.text('結餘'), findsOneWidget);
    expect(find.text('今天'), findsOneWidget);
    expect(find.text('昨天'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNWidgets(4));
    expect(find.byKey(const Key('cashflow-analysis-chart')), findsNothing);

    await tester.tap(find.widgetWithText(ChoiceChip, '收入'));
    await tester.pumpAndSettle();
    expect(find.text('昨天的零用錢'), findsOneWidget);
    expect(find.text('今天的飲料'), findsNothing);
    expect(find.text('+NT\$ 100'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, '訂閱'));
    await tester.pumpAndSettle();
    expect(find.text('這個分類還沒有紀錄'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('analysis tab shows the chart, selected month and intents', (
    tester,
  ) async {
    final controller = await createController();
    await openRecords(tester, controller);

    await tester.tap(find.text('分析'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cashflow-analysis-chart')), findsOneWidget);
    expect(find.text('近六個月收支'), findsOneWidget);
    expect(find.text('支出＋訂閱'), findsWidgets);
    expect(find.byKey(const Key('intent-analysis-card')), findsOneWidget);
    expect(find.text('想要'), findsOneWidget);
    expect(find.byKey(const Key('records-list-surface')), findsNothing);
    expect(find.text(controller.insights!.summary), findsOneWidget);
    // The latest month is selected and its values are written out.
    final latest = controller.insights!.monthlyCashflow.last;
    expect(find.text(monthLabel(latest.month)), findsWidgets);

    await tester.tap(find.text('明細'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('records-list-surface')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping a record edits it and saves the new amount', (
    tester,
  ) async {
    final controller = await createController();
    await openRecords(tester, controller);

    await tester.tap(find.text('珍奶'));
    await tester.pumpAndSettle();
    expect(find.text('編輯交易'), findsOneWidget);
    expect(find.text('儲存變更'), findsOneWidget);
    expect(find.byKey(const Key('draft-submit')), findsNothing);

    await tester.enterText(find.byKey(const Key('draft-amount')), '88');
    await tester.tap(find.byKey(const Key('record-save')));
    await tester.pumpAndSettle();

    expect(find.text('編輯交易'), findsNothing);
    final saved = controller.events.firstWhere((e) => e.merchant == '珍奶');
    expect(saved.amountMinor, 88);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the editor is only as tall as its content', (tester) async {
    final controller = await createController();
    await openRecords(tester, controller, size: const Size(375, 2000));
    await tester.tap(find.text('珍奶'));
    await tester.pumpAndSettle();
    final sheet = tester.getRect(find.byType(BottomSheet));
    expect(tester.getTopLeft(find.text('編輯交易')).dy - sheet.top, lessThan(80));
    expect(sheet.top, greaterThan(400));
  });

  testWidgets('a row has no menu; the editor deletes after confirmation', (
    tester,
  ) async {
    final controller = await createController();
    await openRecords(tester, controller);

    expect(find.byTooltip('交易操作：遊戲點數'), findsNothing);
    expect(find.byWidgetPredicate((w) => w is PopupMenuButton), findsNothing);

    await tester.tap(find.text('遊戲點數'));
    await tester.pumpAndSettle();
    expect(find.text('編輯交易'), findsOneWidget);
    final del = find.byKey(const Key('record-delete'));
    await tester.ensureVisible(del);
    expect(find.text('刪除這筆紀錄'), findsOneWidget);

    final before = controller.events.length;
    await tester.tap(del);
    await tester.pumpAndSettle();
    expect(find.text('刪除這筆紀錄？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(controller.events.length, before);
    expect(find.text('編輯交易'), findsOneWidget);

    await tester.ensureVisible(del);
    await tester.tap(del);
    await tester.pumpAndSettle();
    await tester.tap(find.text('確認刪除'));
    await tester.pumpAndSettle();
    expect(controller.events.length, before - 1);
    expect(find.text('編輯交易'), findsNothing);
    expect(find.text('遊戲點數'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('read-only mode cannot edit but still offers delete', (
    tester,
  ) async {
    final controller = await createController(canWrite: false);
    await openRecords(tester, controller);

    expect(find.text('目前是唯讀模式'), findsOneWidget);
    await tester.tap(find.text('珍奶'));
    await tester.pumpAndSettle();
    expect(find.text('編輯交易'), findsNothing);
    expect(find.byKey(const Key('record-save')), findsNothing);
    expect(find.byKey(const Key('record-delete')), findsOneWidget);

    final before = controller.events.length;
    await tester.tap(find.byKey(const Key('record-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('確認刪除'));
    await tester.pumpAndSettle();
    expect(controller.events.length, before - 1);
    expect(tester.takeException(), isNull);
  });

  for (final canWrite in [true, false]) {
    testWidgets(
      'tapping outside mid-delete leaves no sheet for a deleted record '
      '(canWrite: $canWrite)',
      (tester) async {
        final base = await createController();
        final repository = SlowDeleteRepository(base.profile!, base.events);
        final controller = AppController(
          repository: repository,
          mode: AppMode.guest,
          canWrite: canWrite,
        );
        await controller.initialize();
        await openRecords(tester, controller);
        final before = controller.events.length;

        await tester.tap(find.text('珍奶'));
        await tester.pumpAndSettle();
        final del = find.byKey(const Key('record-delete'));
        await tester.ensureVisible(del);
        await tester.tap(del);
        await tester.pumpAndSettle();
        await tester.tap(find.text('確認刪除'));
        await tester.pump();
        await tester.tapAt(const Offset(4, 4));
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('正在刪除…'), findsOneWidget);

        repository.gate.complete();
        await tester.pumpAndSettle();
        expect(controller.events, hasLength(before - 1));
        expect(find.text('刪除這筆紀錄？'), findsNothing);
        expect(del, findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('delete waits while something else is being saved', (
    tester,
  ) async {
    final controller = await createController();
    await openRecords(tester, controller);
    await tester.tap(find.text('珍奶'));
    await tester.pumpAndSettle();
    final del = find.byKey(const Key('record-delete'));
    await tester.ensureVisible(del);
    await tester.tap(del);
    await tester.pumpAndSettle();
    final confirm = find.ancestor(
      of: find.text('確認刪除'),
      matching: find.byWidgetPredicate((w) => w is FilledButton),
    );
    expect(tester.widget<FilledButton>(confirm).onPressed, isNotNull);

    controller.busy = true;
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    controller.notifyListeners();
    await tester.pump();
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
  });

  testWidgets('the read-only sheet fits 320 wide at 200% text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final controller = await createController(canWrite: false);
    controller.events = [
      MoneyEvent(
        id: 'big',
        userId: 'u',
        type: MoneyEventType.expense,
        amountMinor: 100000000,
        currency: 'TWD',
        category: MoneyCategory.food,
        merchant: '名字很長很長的合成測試店家',
        occurredAt: DateTime.now(),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ),
    ];
    await openRecords(tester, controller, size: const Size(320, 568));
    final row = find.text('名字很長很長的合成測試店家');
    await tester.scrollUntilVisible(
      row,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final del = find.byKey(const Key('record-delete'));
    await tester.ensureVisible(del);
    await tester.pumpAndSettle();
    await tester.tap(del);
    await tester.pumpAndSettle();
    expect(find.text('刪除這筆紀錄？'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty state invites the first record', (tester) async {
    final controller = await createController();
    controller.events = const [];
    await openRecords(tester, controller);

    expect(find.text('還沒有紀錄'), findsOneWidget);
    await tester.tap(find.text('記一筆').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('capture-input')), findsOneWidget);
  });

  testWidgets('a next page shows the load-more button', (tester) async {
    final controller = await createController();
    controller.nextEventsCursor = 'cursor';
    await openRecords(tester, controller);

    await tester.scrollUntilVisible(
      find.byKey(const Key('load-more-records')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('載入更多紀錄'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide screens cap the list at a readable width', (tester) async {
    final controller = await createController();
    await openRecords(tester, controller, size: const Size(1920, 1080));
    final width = tester
        .getSize(find.byKey(const Key('records-list-surface')))
        .width;
    expect(width, lessThanOrEqualTo(840));
    expect(tester.takeException(), isNull);
  });

  for (final size in const [Size(375, 812), Size(320, 640)]) {
    for (final scale in const [1.0, 2.0]) {
      for (final theme in [ThemeMode.light, ThemeMode.dark]) {
        testWidgets('layout ${size.width.toInt()}x${size.height.toInt()} '
            '${scale}x text ${theme.name}: both tabs lay out', (tester) async {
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
                home: const RecordsScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('records-tabs')).hitTestable(), findsOne);
          expect(find.widgetWithText(ChoiceChip, '全部').hitTestable(), findsOne);
          expect(tester.takeException(), isNull);

          await tester.tap(find.text('分析'));
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('cashflow-analysis-chart')), findsOne);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
