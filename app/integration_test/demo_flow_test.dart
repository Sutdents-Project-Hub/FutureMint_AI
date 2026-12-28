import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremint_app/app/future_mint_app.dart';
import 'package:futuremint_app/core/models.dart';
import 'package:futuremint_app/data/guest_repository.dart';
import 'package:futuremint_app/state/app_controller.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('guest story runs offline from capture to virtual order', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final controller = AppController(
      repository: await GuestRepository.create(),
      mode: AppMode.guest,
    );
    await controller.initialize();
    await tester.pumpWidget(FutureMintApp(controller: controller));
    await tester.pumpAndSettle();

    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> openTab(String label) => tap(find.text(label).last);

    expect(find.text('訪客資料不會儲存'), findsOneWidget);
    final eventsBefore = controller.events.length;

    await openTab('記一筆');
    await tester.enterText(find.byKey(const Key('capture-input')), '今天買珍奶 75');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tap(find.text('幫我整理'));
    await tap(find.byKey(const Key('capture-confirm')));
    expect(controller.lastSavedEvent?.amountMinor, 75);
    expect(controller.events, hasLength(eventsBefore + 1));

    await openTab('紀錄');
    expect(find.textContaining('75'), findsWidgets);

    await openTab('學習');
    await tap(find.byKey(const Key('learning-start-button')));

    await openTab('未來');
    await tap(find.byKey(const Key('future-seed-run-button')));
    expect(find.byKey(const Key('future-seed-main-card')), findsOneWidget);

    await tap(find.byKey(const Key('investment-lab-entry')));
    expect(find.byKey(const Key('market-quote-0050')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
