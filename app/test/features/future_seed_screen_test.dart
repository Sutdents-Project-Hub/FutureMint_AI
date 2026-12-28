import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremint_app/app/future_mint_app.dart';
import 'package:futuremint_app/core/models.dart';
import 'package:futuremint_app/design/soft_components.dart';
import 'package:futuremint_app/design/theme.dart';
import 'package:futuremint_app/design/tokens.dart';
import 'package:futuremint_app/features/future_seed/future_seed_screen.dart';
import 'package:futuremint_app/features/future_seed/investment_chart.dart';
import 'package:provider/provider.dart';

import '../widget_test.dart';

void main() {
  testWidgets(
    'FutureSeed aligns sliders to content edges, supports direct input, runs simulation, switches scenarios, inspects years, and chats with coach',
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

      // Empty state guides directly to running the simulation.
      expect(find.byKey(const Key('future-seed-empty-state')), findsOneWidget);
      expect(find.text('每月存 NT\$ 500，5 年後'), findsOneWidget);
      expect(
        find.byKey(const Key('future-seed-run-button')).hitTestable(),
        findsOneWidget,
      );

      // Sliders align flush with the card's left and right inner boundaries.
      final controlsCard = find.byKey(const Key('future-seed-controls'));
      final cardRect = tester.getRect(controlsCard);
      final padding = FutureMintTokens.cardPadding(
        tester.element(controlsCard),
      );
      final sliders = find.byType(Slider);
      expect(sliders, findsNWidgets(3));
      for (var i = 0; i < 3; i++) {
        final sliderRect = tester.getRect(sliders.at(i));
        expect(sliderRect.left, closeTo(cardRect.left + padding.left, 0.1));
        expect(sliderRect.right, closeTo(cardRect.right - padding.right, 0.1));
        expect(sliderRect.height, greaterThanOrEqualTo(48));
      }

      // Tapping slider value opens direct numeric input dialog.
      final monthlyValue = find.byKey(const Key('future-seed-value-monthly'));
      await tester.ensureVisible(monthlyValue);
      await tester.tap(monthlyValue);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('future-seed-direct-input')),
        '1200',
      );
      await tester.tap(find.text('套用'));
      await tester.pumpAndSettle();
      expect(find.text('每月存 NT\$ 1,200，5 年後'), findsOneWidget);

      // Quick preset chip resets to Long-Term Goal (0, 1000, 10).
      await tester.ensureVisible(find.text('長期目標'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('長期目標'));
      await tester.pumpAndSettle();
      expect(find.text('每月存 NT\$ 1,000，10 年後'), findsOneWidget);

      // Primary bottomAction button triggers backend/demo simulation.
      await tester.tap(find.byKey(const Key('future-seed-run-button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('future-seed-main-card')), findsOneWidget);
      expect(find.text('投入本金'), findsOneWidget);
      expect(find.text('假設成長'), findsOneWidget);
      expect(find.text('最大回落'), findsOneWidget);
      expect(find.text('穩穩存'), findsWidgets);
      expect(find.text('慢慢長'), findsWidgets);
      expect(find.text('高風險資產'), findsWidgets);

      final balancedHero = tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(const Key('future-seed-hero-amount')),
              matching: find.byType(Text),
            ),
          )
          .data;

      // Switch scenario and verify hero result updates.
      await tester.ensureVisible(find.text('高風險資產').last);
      await tester.tap(find.text('高風險資產').last);
      await tester.pumpAndSettle();
      final highRiskHero = tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(const Key('future-seed-hero-amount')),
              matching: find.byType(Text),
            ),
          )
          .data;
      expect(highRiskHero, isNot(equals(balancedHero)));

      // Inspecting an earlier year updates year readout (principal & growth).
      await tester.ensureVisible(
        find.byKey(const Key('future-seed-year-detail')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('第 10 年'), findsOneWidget);
      final chartRect = tester.getRect(find.byType(InvestmentScenarioChart));
      await tester.tapAt(
        Offset(chartRect.left + chartRect.width * 0.35, chartRect.center.dy),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('上一年'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('future-seed-year-detail')), findsOneWidget);
      expect(find.textContaining('本金 NT\$'), findsOneWidget);

      // Coach conversation works identically to Learning page.
      final coachField = find.byKey(const Key('future-seed-coach-question'));
      await tester.ensureVisible(coachField);
      await tester.enterText(coachField, '什麼是分散風險？');
      await tester.pump();
      await tester.tap(find.byKey(const Key('ask-future-seed-coach')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('future-seed-coach-reply')), findsOneWidget);
      expect(find.textContaining('分散是把風險放在不同地方'), findsOneWidget);

      expect(
        find.descendant(
          of: find.byType(SoftCard),
          matching: find.byType(SoftCard),
        ),
        findsNothing,
      );
      expect(find.textContaining('不是報酬預測'), findsOneWidget);
      expect(find.textContaining('不構成投資建議'), findsOneWidget);
      expect(controller.futureSeedPreview, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  for (final size in const [Size(375, 812), Size(320, 640), Size(1280, 900)]) {
    for (final scale in const [1.0, 2.0]) {
      for (final themeMode in const [ThemeMode.light, ThemeMode.dark]) {
        testWidgets(
          'FutureSeed layout stays clean and run button is hitTestable '
          '(${size.width.toInt()}x${size.height.toInt()}, ${scale}x, ${themeMode.name})',
          (tester) async {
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

            final semantics = tester.ensureSemantics();
            try {
              await tester.pumpWidget(
                ChangeNotifierProvider.value(
                  value: controller,
                  child: MaterialApp(
                    theme: FutureMintTheme.light(),
                    darkTheme: FutureMintTheme.dark(),
                    themeMode: themeMode,
                    home: size.width < FutureMintTokens.railBreakpoint
                        ? const Scaffold(
                            body: FutureSeedScreen(),
                            bottomNavigationBar: SizedBox(
                              height: FutureMintTokens.navigationHeight,
                            ),
                          )
                        : const Scaffold(
                            body: Row(
                              children: [
                                SizedBox(width: 264),
                                Expanded(child: FutureSeedScreen()),
                              ],
                            ),
                          ),
                  ),
                ),
              );
              await tester.pumpAndSettle();

              expect(tester.takeException(), isNull);
              final runButton = find.byKey(const Key('future-seed-run-button'));
              expect(runButton.hitTestable(), findsOneWidget);
              expect(
                tester.getSize(runButton).height,
                greaterThanOrEqualTo(48),
              );
              await expectLater(
                tester,
                meetsGuideline(labeledTapTargetGuideline),
              );

              await tester.tap(runButton);
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
              expect(runButton.hitTestable(), findsOneWidget);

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

  testWidgets('tapping near a line end selects that scenario', (tester) async {
    final simulation = await (await createController()).repository
        .simulateInvestments(
          initialAmountMinor: 0,
          monthlyContributionMinor: 1000,
          years: 10,
        );
    final selected = <InvestmentScenarioId>[];
    final years = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 340,
            height: 260,
            child: InvestmentScenarioChart(
              scenarios: simulation.scenarios,
              selectedId: InvestmentScenarioId.balanced,
              onSelected: selected.add,
              onYearInspected: years.add,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final plot = tester.getRect(find.byType(LineChart));
    // Final year, near the top (highest path) and then near the bottom.
    await tester.tapAt(Offset(plot.right - 4, plot.top + 6));
    await tester.pumpAndSettle();
    await tester.tapAt(Offset(plot.right - 4, plot.bottom - 40));
    await tester.pumpAndSettle();
    final ranked = [...simulation.scenarios]
      ..sort((a, b) => a.endingBalanceMinor.compareTo(b.endingBalanceMinor));
    expect(selected, [ranked.last.id, ranked.first.id]);
    expect(years, isNotEmpty);
    expect(years.toSet(), {10});
  });

  testWidgets('sliders announce the value they move to', (tester) async {
    final controller = await createController();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: controller,
        child: const MaterialApp(home: FutureSeedScreen()),
      ),
    );
    await tester.pumpAndSettle();
    final years = tester.widgetList<Slider>(find.byType(Slider)).last;
    expect(years.semanticFormatterCallback!(7), '持續年數，7 年');
    expect(years.semanticFormatterCallback!(8), '持續年數，8 年');
  });
}
