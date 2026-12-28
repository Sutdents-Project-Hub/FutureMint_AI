import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremint_app/app/future_mint_app.dart';
import 'package:futuremint_app/core/models.dart';
import 'package:futuremint_app/data/api_repository.dart';
import 'package:futuremint_app/data/demo_repository.dart';
import 'package:futuremint_app/design/soft_components.dart';
import 'package:futuremint_app/design/theme.dart';
import 'package:futuremint_app/features/future_seed/investment_lab_screen.dart';
import 'package:futuremint_app/state/app_controller.dart';
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import '../widget_test.dart';

class SlowLabRepository extends GuestRepository {
  SlowLabRepository(this.profile) : super.transient();
  final UserProfile profile;

  @override
  Future<UserProfile> getProfile() async => profile;

  @override
  Future<InvestmentLab> getInvestmentLab() async {
    await Future<void>.delayed(const Duration(milliseconds: 700));
    return super.getInvestmentLab();
  }
}

class ChangingQuoteRepository extends GuestRepository {
  ChangingQuoteRepository(this.profile) : super.transient();
  final UserProfile profile;

  @override
  Future<UserProfile> getProfile() async => profile;
  bool fail = false;
  VirtualInvestmentOrder? saved;

  @override
  Future<InvestmentLab> getInvestmentLab() async {
    final base = await super.getInvestmentLab();
    final current = saved;
    final quotes = base.market.quotes
        .map(
          (quote) => MarketQuote.fromJson({
            ...quote.toJson(),
            'price': quote.symbol == '0050'
                ? (current == null ? 104.4 : 112.9)
                : quote.price,
            'asOf': current == null ? '2026-07-14' : '2026-10-01',
            'source': current == null ? 'educational-snapshot' : 'twse-openapi',
          }),
        )
        .toList();
    return InvestmentLab(
      startingCashMinor: base.startingCashMinor,
      cashMinor: base.cashMinor,
      marketValueMinor: base.marketValueMinor,
      totalAssetMinor: base.totalAssetMinor,
      gainLossMinor: base.gainLossMinor,
      returnPercent: base.returnPercent,
      diversificationScore: base.diversificationScore,
      learningSummary: base.learningSummary,
      holdings: base.holdings,
      orders: current == null ? [] : [current],
      market: MarketSnapshot(
        quotes: quotes,
        fetchedAt: base.market.fetchedAt,
        source: quotes.first.source,
        sourceLabel: 'Synthetic market',
        sourceUrl: base.market.sourceUrl,
        isFallback: current == null,
        disclaimer: base.market.disclaimer,
      ),
      disclaimer: base.disclaimer,
    );
  }

  @override
  Future<InvestmentLab> placeInvestmentOrder({
    required String symbol,
    required InvestmentOrderSide side,
    required int quantity,
    required String idempotencyKey,
  }) async {
    if (fail) throw const FormatException('合成測試：訂單未保存。');
    saved ??= VirtualInvestmentOrder(
      id: 'server-order-1',
      symbol: symbol,
      name: 'Synthetic ETF',
      side: side,
      quantity: quantity,
      unitPrice: 112.9,
      totalMinor: (112.9 * quantity).round(),
      quoteAsOf: DateTime(2026, 10, 1),
      quoteSource: MarketQuoteSource.twseOpenapi,
      idempotencyKey: idempotencyKey,
      createdAt: DateTime(2026, 10, 2),
    );
    return getInvestmentLab();
  }
}

class PendingAndOfflineRepository extends GuestRepository {
  PendingAndOfflineRepository(this.profile) : super.transient();
  final UserProfile profile;
  bool offlineLoad = false;
  bool timeoutNextOrder = false;
  Completer<void>? orderGate;
  final List<String> orderKeys = [];

  @override
  Future<UserProfile> getProfile() async => profile;

  @override
  Future<InvestmentLab> getInvestmentLab() async {
    if (offlineLoad) {
      throw const ApiException(
        code: 'network_error',
        message: '目前無法連上行情服務，請檢查網路後再試。',
        retryable: true,
      );
    }
    return super.getInvestmentLab();
  }

  @override
  Future<InvestmentLab> placeInvestmentOrder({
    required String symbol,
    required InvestmentOrderSide side,
    required int quantity,
    required String idempotencyKey,
  }) async {
    orderKeys.add(idempotencyKey);
    if (orderGate != null) {
      await orderGate!.future;
    }
    final result = await super.placeInvestmentOrder(
      symbol: symbol,
      side: side,
      quantity: quantity,
      idempotencyKey: idempotencyKey,
    );
    if (timeoutNextOrder) {
      timeoutNextOrder = false;
      throw const ApiException(
        code: 'request_timeout',
        message: '連線逾時，請重試原訂單。',
        retryable: true,
      );
    }
    return result;
  }
}

void main() {
  testWidgets(
    'shows server execution when the displayed quote changes and does not misreport failures',
    (tester) async {
      final controller = await createController();
      final repository = ChangingQuoteRepository(controller.profile!);
      controller.repository = repository;
      await controller.loadInvestmentLab();
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: controller,
          child: const MaterialApp(home: InvestmentLabScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(controller.investmentLab!.market.quotes.first.price, 104.4);
      await tester.tap(find.byKey(const Key('market-quote-0050')));
      await tester.pumpAndSettle();
      expect(find.textContaining('畫面金額為預估；送出時以伺服器'), findsOneWidget);

      await tester.tap(find.byKey(const Key('investment-confirm-order')));
      await tester.pumpAndSettle();

      final result = find.byKey(const Key('investment-lab-order-result'));
      expect(result, findsOneWidget);
      expect(
        find.descendant(of: result, matching: find.textContaining('行情已更新')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: result,
          matching: find.textContaining('單價 NT\$112.90'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: result,
          matching: find.textContaining('資料日 2026-10-01'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      // A response containing only a known order must not announce a second
      // execution: the order stays open for a retry.
      await tester.tap(find.byKey(const Key('market-quote-0050')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('investment-confirm-order')));
      await tester.pumpAndSettle();
      expect(result, findsNothing);
      expect(controller.hasPendingOrder, isTrue);
      expect(
        find.descendant(
          of: find.byKey(const Key('investment-lab-order-panel')),
          matching: find.textContaining('回覆中沒有這筆訂單'),
        ),
        findsOneWidget,
      );

      repository.fail = true;
      await tester.tap(find.byKey(const Key('investment-confirm-order')));
      await tester.pumpAndSettle();
      expect(controller.errorMessage, '合成測試：訂單未保存。');
      expect(
        find.descendant(
          of: find.byKey(const Key('investment-lab-order-panel')),
          matching: find.text('合成測試：訂單未保存。'),
        ),
        findsOneWidget,
      );
      expect(result, findsNothing);
      expect(controller.investmentLab!.orders, hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'executes buy and sell via bottom sheet, preserves TWSE attribution, and rolls scenario dice',
    (tester) async {
      final controller = await createController();
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(FutureMintApp(controller: controller));
      await tester.pumpAndSettle();
      await tester.tap(find.text('未來').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('investment-lab-entry')));
      await tester.tap(find.byKey(const Key('investment-lab-entry')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('investment-lab-portfolio-hero')),
        findsOneWidget,
      );
      expect(find.textContaining('非即時'), findsWidgets);

      // Verify full TWSE open-data attribution dialog text.
      await tester.tap(find.byKey(const Key('market-license-button')));
      await tester.pumpAndSettle();
      expect(find.text('行情資料授權'), findsOneWidget);
      expect(find.textContaining('金融監督管理委員會證券期貨局／臺灣證券交易所'), findsOneWidget);
      expect(find.textContaining('資料集 11549'), findsOneWidget);
      expect(
        find.textContaining('此開放資料依政府資料開放授權條款第 1 版進行公眾釋出'),
        findsOneWidget,
      );
      expect(
        find.textContaining('https://data.gov.tw/license'),
        findsOneWidget,
      );
      await tester.tap(find.text('關閉'));
      await tester.pumpAndSettle();

      // Open order bottom sheet for 1301 (NT$ 63.60), step quantity to 2, and buy.
      await tester.tap(find.byKey(const Key('market-quote-1301')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('investment-lab-order-panel')),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('增加一股'));
      await tester.pumpAndSettle();
      expect(find.text('NT\$ 127'), findsOneWidget);
      await tester.tap(find.byKey(const Key('investment-confirm-order')));
      await tester.pumpAndSettle();

      expect(controller.investmentLab?.holdings.single.symbol, '1301');
      expect(controller.investmentLab?.holdings.single.quantity, 2);

      // Re-open 1301 bottom sheet, switch to Sell, sell 1 share.
      await tester.tap(find.byKey(const Key('market-quote-1301')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('賣出'));
      await tester.pumpAndSettle();
      expect(find.textContaining('目前持有 2 股'), findsOneWidget);
      await tester.tap(find.byKey(const Key('investment-confirm-order')));
      await tester.pumpAndSettle();

      expect(controller.investmentLab?.holdings.single.quantity, 1);
      expect(controller.investmentLab?.orders, hasLength(2));

      // Roll dice and ask coach.
      await tester.ensureVisible(find.text('擲骰子'));
      await tester.tap(find.text('擲骰子'));
      await tester.pumpAndSettle();
      expect(find.text('問教練怎麼看'), findsOneWidget);
      await tester.ensureVisible(find.text('問教練怎麼看'));
      await tester.tap(find.text('問教練怎麼看'));
      await tester.pumpAndSettle();
      expect(find.textContaining('重點：'), findsOneWidget);

      expect(
        find.descendant(
          of: find.byType(SoftCard),
          matching: find.byType(SoftCard),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'handles market offline error retry, offline fallback snapshot, double-tap prevention, and pending order retry',
    (tester) async {
      // 1. Offline remote market client falls back cleanly to non-realtime snapshot.
      final fallbackRepo = await GuestRepository.create(
        marketBaseUri: Uri.parse('https://offline.example.test/api/'),
        client: MockClient((_) async => throw Exception('offline')),
      );
      final fallbackLab = await fallbackRepo.getInvestmentLab();
      expect(fallbackLab.market.isFallback, isTrue);

      // 2. Full API offline state shows retryable panel, then recovers;
      //    in-flight order disables confirm button; timeout triggers pending order retry.
      final controller = await createController();
      final repo = PendingAndOfflineRepository(controller.profile!)
        ..offlineLoad = true;
      controller.repository = repo;
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: controller,
          child: const MaterialApp(home: InvestmentLabScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('暫時連不上服務'), findsOneWidget);
      expect(find.text('再試一次'), findsOneWidget);

      repo.offlineLoad = false;
      await tester.tap(find.text('再試一次'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('investment-lab-portfolio-hero')),
        findsOneWidget,
      );
      expect(find.textContaining('備援快照 · 非即時'), findsOneWidget);

      // Double-tap prevention while order is in-flight + pending order timeout.
      repo.orderGate = Completer<void>();
      repo.timeoutNextOrder = true;
      await tester.tap(find.byKey(const Key('market-quote-0050')));
      await tester.pumpAndSettle();

      final confirmFinder = find.byKey(const Key('investment-confirm-order'));
      await tester.tap(confirmFinder);
      await tester.pump();
      expect(find.text('送出中…'), findsOneWidget);
      expect(tester.widget<FilledButton>(confirmFinder).onPressed, isNull);

      repo.orderGate!.complete();
      repo.orderGate = null;
      await tester.pumpAndSettle();

      expect(controller.hasPendingOrder, isTrue);
      final sheet = find.byKey(const Key('investment-lab-order-panel'));
      expect(
        find.descendant(of: sheet, matching: find.text('上一筆虛擬訂單尚待確認')),
        findsOneWidget,
      );
      expect(repo.orderKeys, hasLength(1));

      await tester.tap(
        find.descendant(of: sheet, matching: find.text('重試原訂單')),
      );
      await tester.pumpAndSettle();

      expect(controller.hasPendingOrder, isFalse);
      expect(repo.orderKeys, hasLength(2));
      expect(repo.orderKeys.first, equals(repo.orderKeys.last));
      expect(controller.investmentLab?.orders, hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );

  for (final size in const [Size(375, 812), Size(320, 640), Size(1280, 900)]) {
    for (final scale in const [1.0, 2.0]) {
      for (final themeMode in const [ThemeMode.light, ThemeMode.dark]) {
        testWidgets(
          'investment lab and order sheet have no overflow and primary action is hitTestable '
          '(${size.width.toInt()}x${size.height.toInt()}, ${scale}x, ${themeMode.name})',
          (tester) async {
            final controller = await createController();
            controller.setThemeMode(themeMode);
            await controller.loadInvestmentLab();
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1;
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );

            final semantics = tester.ensureSemantics();
            try {
              await tester.pumpWidget(
                ChangeNotifierProvider.value(
                  value: controller,
                  child: MaterialApp(
                    theme: FutureMintTheme.light(),
                    darkTheme: FutureMintTheme.dark(),
                    themeMode: themeMode,
                    home: const InvestmentLabScreen(),
                  ),
                ),
              );
              await tester.pumpAndSettle();

              expect(tester.takeException(), isNull);
              final firstQuote = find.byKey(const Key('market-quote-0050'));
              // Enlarged text shows the date and status in full, so the first
              // row may need a scroll on the smallest screen.
              if (scale > 1) {
                await tester.ensureVisible(firstQuote);
                await tester.pumpAndSettle();
              }
              expect(firstQuote.hitTestable(), findsOneWidget);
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

              await tester.tap(firstQuote);
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);

              final confirm = find.byKey(const Key('investment-confirm-order'));
              await tester.ensureVisible(confirm);
              await tester.pumpAndSettle();
              expect(confirm.hitTestable(), findsOneWidget);
              expect(tester.getSize(confirm).height, greaterThanOrEqualTo(48));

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

  testWidgets('orders that cannot fill are explained before sending', (
    tester,
  ) async {
    final controller = await createController();
    await controller.loadInvestmentLab();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: controller,
        child: const MaterialApp(home: InvestmentLabScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('market-quote-0050')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('market-quote-0050')));
    await tester.pumpAndSettle();
    final confirm = find.byKey(const Key('investment-confirm-order'));

    await tester.enterText(
      find.byKey(const Key('investment-order-quantity')),
      '1000',
    );
    await tester.pumpAndSettle();
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(find.text('虛擬現金不足，請減少股數。'), findsOneWidget);

    await tester.tap(find.text('賣出'));
    await tester.pumpAndSettle();
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(find.text('還沒有持有這檔，不能賣出。'), findsOneWidget);
    expect(controller.hasPendingOrder, isFalse);
    expect(controller.investmentLab!.orders, isEmpty);
  });

  testWidgets('loading quotes leaves the page underneath alone', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final controller = AppController(
      repository: SlowLabRepository((await createController()).profile!),
      mode: AppMode.guest,
    );
    await controller.initialize();
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(FutureMintApp(controller: controller));
    await tester.pumpAndSettle();
    await tester.tap(find.text('未來').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('investment-lab-entry')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('investment-lab-entry')));
    // Disabling the covered sliders used to break the semantics tree here.
    for (var frame = 0; frame < 60; frame++) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull, reason: 'frame $frame');
    }
    expect(
      find.byKey(const Key('investment-lab-portfolio-hero')),
      findsOneWidget,
    );
    semantics.dispose();
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}
