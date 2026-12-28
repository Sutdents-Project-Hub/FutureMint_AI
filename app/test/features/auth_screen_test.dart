import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremint_app/app/future_mint_app.dart';
import 'package:futuremint_app/auth/auth_api.dart';
import 'package:futuremint_app/auth/auth_models.dart';
import 'package:futuremint_app/auth/session_store.dart';
import 'package:futuremint_app/data/guest_repository.dart';
import 'package:futuremint_app/features/auth/account_safety_actions.dart';
import 'package:futuremint_app/design/soft_components.dart';
import 'package:futuremint_app/state/session_controller.dart';
import 'package:futuremint_app/reminders/subscription_reminders.dart';

class _Store implements SessionPersistence {
  @override
  Future<void> clearToken() async {}

  @override
  Future<String?> readToken() async => null;

  @override
  Future<void> writeToken(String token) async {}
}

class _Auth extends AuthGateway {
  @override
  Future<AuthSession> login({
    required String email,
    required String password,
  }) => throw UnimplementedError();

  @override
  Future<PublicAccount> me(String token) => throw UnimplementedError();

  @override
  Future<void> logout(String token) async {}

  @override
  Future<void> deleteAccount({
    required String token,
    required String password,
  }) => throw UnimplementedError();

  @override
  Future<AiConsentStatus> getAiConsent(String token) async =>
      const AiConsentStatus.notGranted();

  @override
  Future<AiConsentStatus> updateAiConsent({
    required String token,
    required bool granted,
  }) async => AiConsentStatus(granted: granted, policyVersion: 'test');

  @override
  Future<AuthSession> register({
    required String email,
    required String password,
  }) => throw UnimplementedError();
}

SessionController _session() => SessionController(
  auth: _Auth(),
  store: _Store(),
  authenticatedRepository: (_) => throw UnimplementedError(),
  guestRepository: GuestRepository.create,
  reminders: SubscriptionReminders(supported: false),
);

void main() {
  testWidgets('account deletion requires password and explicit confirmation', (
    tester,
  ) async {
    final session = _session()..status = SessionStatus.verificationRequired;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showSessionDeleteAccount(context, session),
              child: const Text('刪除這個帳號'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('刪除這個帳號'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    bool ready() =>
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '永久刪除帳號'))
            .onPressed !=
        null;
    expect(ready(), isFalse);
    await tester.enterText(fields.last, '刪除帳號');
    await tester.pump();
    expect(ready(), isFalse);
    await tester.enterText(fields.first, 'SyntheticPass1');
    await tester.pump();
    expect(ready(), isTrue);
    await tester.enterText(fields.last, '刪除');
    await tester.pump();
    expect(ready(), isFalse);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets(
    'login hides welcome art with keyboard and preserves field focus',
    (tester) async {
      final session = _session();
      await session.start();
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(FutureMintApp(session: session));
      await tester.pumpAndSettle();
      final artwork = find.byKey(const Key('peeking-art'));
      expect(tester.widget<Image>(artwork).excludeFromSemantics, isTrue);
      expect(tester.widget<BrandIcon>(find.byType(BrandIcon)).size, 36);
      await tester.enterText(
        find.byType(TextFormField).first,
        'test@example.invalid',
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 320);
      await tester.pumpAndSettle();
      expect(artwork, findsNothing);
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).first)
            .focusNode
            .hasFocus,
        isTrue,
      );
      expect(find.text('test@example.invalid'), findsOneWidget);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(artwork, findsOneWidget);
    },
  );

  for (final status in [
    SessionStatus.restorationFailed,
    SessionStatus.verificationRequired,
    SessionStatus.eligibilityRequired,
    SessionStatus.onboarding,
  ]) {
    testWidgets('$status keeps support, logout and deletion reachable', (
      tester,
    ) async {
      final session = _session()..status = status;
      await tester.pumpWidget(FutureMintApp(session: session));
      await tester.pumpAndSettle();
      expect(find.byType(GroupedList), findsNWidgets(2));
      for (final label in ['隱私權政策', '聯絡支援', '使用說明與協助', '登出', '刪除這個帳號']) {
        final tile = find.widgetWithText(ListTile, label);
        await tester.ensureVisible(tile);
        await tester.pumpAndSettle();
        expect(tester.getSize(tile).height, greaterThanOrEqualTo(48));
        expect(tester.getRect(tile).bottom, lessThanOrEqualTo(600));
      }
    });
  }

  testWidgets('offers clear sign-in and temporary guest access', (
    tester,
  ) async {
    final session = _session();
    await session.start();

    await tester.pumpWidget(FutureMintApp(session: session));
    await tester.pumpAndSettle();

    expect(find.text('登入'), findsNWidgets(2));
    expect(find.text('建立帳號'), findsOneWidget);
    expect(find.text('先以訪客試用'), findsOneWidget);
    expect(
      tester.getRect(find.text('先以訪客試用')).bottom,
      lessThanOrEqualTo(tester.view.physicalSize.height),
    );

    await tester.tap(find.text('先以訪客試用'));
    await tester.pumpAndSettle();

    expect(find.text('訪客資料不會儲存'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps desktop artwork close to the sign-in form', (
    tester,
  ) async {
    final session = _session();
    await session.start();
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(FutureMintApp(session: session));
    await tester.pumpAndSettle();

    final artwork = tester.getRect(find.byKey(const Key('peeking-art')));
    final card = tester.getRect(
      find.descendant(
        of: find.byType(PeekingArt),
        matching: find.byType(SoftCard),
      ),
    );

    // The bodies end on the card's border and the hands reach over it.
    expect(artwork.top + artwork.height * 356 / 385 - card.top, closeTo(1, .1));
    expect(artwork.bottom, greaterThan(card.top + 6));
    expect(artwork.center.dx, closeTo(card.center.dx, .5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the footer scrolls clear of the home indicator', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(bottom: 34);
    addTearDown(tester.view.reset);
    final session = _session();
    await session.start();
    await tester.pumpWidget(FutureMintApp(session: session));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -600),
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('聯絡支援')).bottom, lessThanOrEqualTo(534));
  });
}
