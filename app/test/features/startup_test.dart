import 'dart:async';
import 'dart:io';
import 'package:futuremint_app/app/future_mint_app.dart';
import 'package:futuremint_app/data/guest_repository.dart';
import 'package:futuremint_app/design/soft_components.dart';
import 'package:futuremint_app/reminders/subscription_reminders.dart';
import '../state/session_controller_test.dart'
    show FakeAuthGateway, FakeStore, session;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremint_app/main.dart';
import 'package:futuremint_app/state/session_controller.dart';

class _SlowStore extends FakeStore {
  final read = Completer<String?>();
  @override
  Future<String?> readToken() => read.future;
}

void main() {
  testWidgets('reduced motion shows brand immediately on the dark canvas', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      FutureMintBootstrap(
        sessionFactory: () => Completer<SessionController>().future,
      ),
    );
    final brand = find.byType(StartupBrand);
    expect(
      Theme.of(tester.element(brand)).scaffoldBackgroundColor,
      const Color(0xff12111c),
    );
    for (final opacity in tester.widgetList<Opacity>(
      find.descendant(of: brand, matching: find.byType(Opacity)),
    )) {
      expect(opacity.opacity, 1);
    }
    await tester.pumpWidget(const SizedBox());
  });

  test('native launch screens contain only the adaptive background', () {
    final ios = File(
      'ios/Runner/Base.lproj/LaunchScreen.storyboard',
    ).readAsStringSync();
    expect(ios, contains('LaunchBackground'));
    expect(ios, isNot(contains('imageView')));
    expect(
      Directory('ios/Runner/Assets.xcassets/LaunchImage.imageset').existsSync(),
      isFalse,
    );
    const res = 'android/app/src/main/res';
    final android = File(
      '$res/drawable/launch_background.xml',
    ).readAsStringSync();
    expect(android, contains('@color/launch_background'));
    expect(android, isNot(contains('@drawable/')));
    expect(
      File('$res/values-v31/styles.xml').readAsStringSync(),
      contains(
        'android:windowSplashScreenAnimatedIcon">@android:color/transparent',
      ),
    );
  });

  testWidgets(
    'bootstrap keeps brand position and progress delay across session handoff',
    (tester) async {
      final factory = Completer<SessionController>();
      final store = _SlowStore();
      await tester.pumpWidget(
        FutureMintBootstrap(sessionFactory: () => factory.future),
      );
      await tester.pump(const Duration(milliseconds: 300));
      final brand = find.byType(BrandIcon);
      final bounds = tester.getRect(brand);
      final state = tester.state(find.byType(StartupBrand));
      expect(bounds.size, const Size.square(72));
      factory.complete(
        SessionController(
          auth: FakeAuthGateway(session()),
          store: store,
          authenticatedRepository: (_) => throw UnimplementedError(),
          guestRepository: GuestRepository.create,
          reminders: SubscriptionReminders(supported: false),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 399));
      expect(find.byType(FutureMintApp), findsOneWidget);
      expect(tester.state(find.byType(StartupBrand)), same(state));
      expect(tester.getRect(brand), bounds);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.pump(const Duration(milliseconds: 1));
      expect(
        tester
            .widget<CircularProgressIndicator>(
              find.byType(CircularProgressIndicator),
            )
            .semanticsLabel,
        '正在啟動',
      );
      expect(tester.getRect(brand), bounds);
      store.read.complete(null);
      await tester.pumpAndSettle();
      expect(find.text('建立帳號'), findsOneWidget);
    },
  );

  testWidgets(
    'startup failures render a retry action without exposing error details',
    (tester) async {
      var attempts = 0;
      Future<SessionController> failStartup() async {
        attempts++;
        throw StateError('private platform error detail');
      }

      await tester.pumpWidget(FutureMintBootstrap(sessionFactory: failStartup));
      await tester.pumpAndSettle();
      expect(find.textContaining('目前無法啟動 FutureMint'), findsOneWidget);
      expect(find.textContaining('private platform'), findsNothing);
      await tester.tap(find.widgetWithText(FilledButton, '重新嘗試'));
      await tester.pumpAndSettle();
      expect(attempts, 2);
      expect(tester.takeException(), isNull);
    },
  );
}
