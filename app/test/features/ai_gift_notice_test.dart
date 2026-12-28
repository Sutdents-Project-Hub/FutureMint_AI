import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremint_app/app/future_mint_app.dart';
import 'package:futuremint_app/auth/auth_models.dart';
import 'package:futuremint_app/auth/service_policy.dart';
import 'package:futuremint_app/core/ai_notice_prefs.dart';
import 'package:futuremint_app/core/ai_settings.dart';
import 'package:futuremint_app/core/models.dart';
import 'package:futuremint_app/design/theme.dart';
import 'package:futuremint_app/features/dashboard/dashboard_screen.dart';
import 'package:futuremint_app/features/settings/settings_sheet.dart';
import 'package:futuremint_app/reminders/subscription_reminders.dart';
import 'package:futuremint_app/state/app_controller.dart';
import 'package:futuremint_app/state/session_controller.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/ai_settings_test.dart' show settings;
import '../launch_client_test.dart' show Auth, Repo;
import '../state/session_controller_test.dart' show FakeStore;

class _GiftRepo extends Repo implements AiSettingsRepository {
  _GiftRepo({this.giftJson});

  JsonMap? giftJson;

  @override
  Future<AiSettings> getAiSettings() async =>
      AiSettings.fromJson({...settings(), 'gift': giftJson});

  @override
  Future<AiSettings> selectAiSource(String? provider) => getAiSettings();

  @override
  Future<AiSettings> saveCredential(
    String provider,
    String model, {
    String? apiKey,
  }) => getAiSettings();

  @override
  Future<AiSettings> removeCredential(String provider) => getAiSettings();

  @override
  Future<AiSettings> testCredential(String provider) => getAiSettings();

  @override
  Future<AiChatGptAuthorization> authorizeChatGpt() =>
      throw UnimplementedError();

  @override
  Future<AiSettings> completeChatGpt(String code) => getAiSettings();

  @override
  Future<AiSettings> disconnectChatGpt() => getAiSettings();
}

JsonMap _activeGift({
  bool active = true,
  // 2027-01-26T20:00:00Z == 2027-01-27 04:00 in Taipei (UTC+8).
  String endsAt = '2027-01-26T20:00:00Z',
  int days = 30,
  int dailyLimit = 30,
}) => {
  'active': active,
  'endsAt': endsAt,
  'days': days,
  'dailyLimit': dailyLimit,
};

Future<AppController> _giftController({
  String owner = 'account-1',
  AppMode mode = AppMode.authenticated,
  bool canWrite = true,
  bool aiFailed = false,
  AiSettings? customSettings,
  JsonMap? gift,
  AiConsentStatus consent = const AiConsentStatus.notGranted(),
  Future<void> Function(String password)? onDeleteAccount,
}) async {
  final repo = _GiftRepo(giftJson: gift);
  final c = AppController(
    repository: repo,
    mode: mode,
    canWrite: canWrite,
    intentOwner: owner,
    accountEmail: '$owner@example.com',
    aiConsent: consent,
    onAiConsentChanged: (granted) async =>
        AiConsentStatus(granted: granted, policyVersion: 'system-small'),
    onDeleteAccount: onDeleteAccount,
    servicePolicy: const ServicePolicy(
      aiPolicyVersion: 'system-small',
      aiDisplayName: 'OpenAI',
      aiProvider: 'openai',
      model: 'small',
      dataRecipients: ['OpenAI'],
      dataTerms: '合成政策說明',
    ),
  );
  await c.initialize();
  if (customSettings != null) {
    c.aiSettings = customSettings;
  } else if (gift != null) {
    await c.loadAiSettings();
  }
  if (consent.granted) {
    c.applyAiConsent(consent);
  }
  c.aiSettingsFailed = aiFailed;
  return c;
}

void main() {
  testWidgets(
    'shows gift notice once with Taipei date, opens disclosure without overlap, and never repeats on refresh, tab switch, or reopen',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = await _giftController(gift: _activeGift());
      await tester.pumpWidget(FutureMintApp(controller: controller));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('ai-gift-bottom-sheet')), findsOneWidget);
      expect(find.text('慶祝 FutureMint AI 上架'), findsOneWidget);
      expect(find.text('送你 1 個月 AI 免費使用'), findsOneWidget);
      expect(
        find.text('即日起到 1 月 27 日，記帳整理、學習建議和問答都能直接用，不用設定金鑰。'),
        findsOneWidget,
      );
      expect(find.text('啟用前會先說明資料用途，由你決定。到期後，手動記帳和教材照常使用。'), findsOneWidget);
      expect(find.byKey(const Key('ai-consent-disclosure')), findsNothing);

      // Tapping Enable AI closes the gift sheet first, then opens disclosure.
      await tester.tap(find.byKey(const Key('ai-gift-enable')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ai-gift-notice')), findsNothing);
      expect(find.byKey(const Key('ai-consent-disclosure')), findsOneWidget);
      await tester.tap(find.text('暫不啟用'));
      await tester.pumpAndSettle();

      // Pull-to-refresh and switching tabs must not show it again.
      await controller.reload();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ai-gift-notice')), findsNothing);

      await tester.tap(find.text('紀錄').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('首頁').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ai-gift-notice')), findsNothing);

      // Reopening the app with a fresh controller keeps the persisted seen state.
      final reopened = await _giftController(gift: _activeGift());
      await tester.pumpWidget(FutureMintApp(controller: reopened));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ai-gift-notice')), findsNothing);
    },
  );

  testWidgets(
    'uses N-day title when days != 30, single Start button when consented, and centered dialog on wide screens',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = await _giftController(
        gift: _activeGift(days: 14),
        consent: const AiConsentStatus(
          granted: true,
          policyVersion: 'system-small',
        ),
      );
      await tester.pumpWidget(FutureMintApp(controller: controller));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('ai-gift-dialog')), findsOneWidget);
      expect(find.text('送你 14 天 AI 免費使用'), findsOneWidget);
      expect(find.byKey(const Key('ai-gift-start')), findsOneWidget);
      expect(find.byKey(const Key('ai-gift-enable')), findsNothing);
      expect(find.byKey(const Key('ai-gift-later')), findsNothing);

      await tester.tap(find.byKey(const Key('ai-gift-start')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ai-gift-notice')), findsNothing);
      expect(await AiNoticePrefs.hasSeenGiftNotice('account-1'), isTrue);
    },
  );

  testWidgets('dismissing via barrier tap or back counts as seen', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final first = await _giftController(
      owner: 'barrier-user',
      gift: _activeGift(),
    );
    await tester.pumpWidget(FutureMintApp(controller: first));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ai-gift-notice')), findsOneWidget);

    // Tap background barrier near top of screen.
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ai-gift-notice')), findsNothing);
    expect(await AiNoticePrefs.hasSeenGiftNotice('barrier-user'), isTrue);

    // Second user dismisses with system back / pop.
    final second = await _giftController(
      owner: 'back-user',
      gift: _activeGift(),
    );
    await tester.pumpWidget(FutureMintApp(controller: second));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ai-gift-notice')), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ai-gift-notice')), findsNothing);
    expect(await AiNoticePrefs.hasSeenGiftNotice('back-user'), isTrue);
  });

  testWidgets(
    'never displays for guest, read-only, onboarding, failed settings, null/inactive gift, or covered route',
    (tester) async {
      SharedPreferences.setMockInitialValues({});

      for (final controller in [
        await _giftController(mode: AppMode.guest, gift: _activeGift()),
        await _giftController(canWrite: false, gift: _activeGift()),
        await _giftController(aiFailed: true, gift: _activeGift()),
        await _giftController(gift: null),
        await _giftController(gift: _activeGift(active: false)),
        // Already on an own key from another device, or no system AI at all.
        await _giftController(
          customSettings: AiSettings.fromJson({
            ...settings(own: true),
            'gift': _activeGift(),
          }),
        ),
        await _giftController(
          customSettings: AiSettings.fromJson({
            ...settings(),
            'active': {
              ...(settings()['active'] as JsonMap),
              'available': false,
              'unavailableReason': 'not-configured',
            },
            'gift': _activeGift(),
          }),
        ),
      ]) {
        await tester.pumpWidget(FutureMintApp(controller: controller));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('ai-gift-notice')), findsNothing);
      }

      // Onboarding (profile incomplete) must not show gift notice.
      final auth = Auth(complete: false)
        ..eligibility = const EligibilityStatus(
          status: 'eligible',
          canWrite: true,
          ageBand: '18-plus',
        );
      final session = SessionController(
        auth: auth,
        store: FakeStore()..token = 'a' * 43,
        authenticatedRepository: (_) => _GiftRepo(giftJson: _activeGift()),
        guestRepository: () async => Repo(),
        reminders: SubscriptionReminders(supported: false),
      );
      addTearDown(session.dispose);
      await session.start();
      expect(session.status, SessionStatus.onboarding);
      await tester.pumpWidget(FutureMintApp(session: session));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ai-gift-notice')), findsNothing);

      // Covered route / open dialog must not be overlapped by gift notice.
      final delayed = await _giftController(owner: 'covered-user', gift: null);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: delayed,
          child: MaterialApp(
            home: Builder(
              builder: (context) => Stack(
                children: [
                  const DashboardScreen(),
                  ElevatedButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => const AlertDialog(title: Text('既有對話框')),
                    ),
                    child: const Text('開對話框'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('開對話框'));
      await tester.pumpAndSettle();
      expect(find.text('既有對話框'), findsOneWidget);

      // Settings with active gift finish loading while the other dialog is open.
      delayed.aiSettings = AiSettings.fromJson({
        ...settings(),
        'gift': _activeGift(),
      });
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      delayed.notifyListeners();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ai-gift-notice')), findsNothing);
    },
  );

  testWidgets(
    'waits behind a dialog on the root navigator and appears on return to Home',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = await _giftController(owner: 'late-user');
      await tester.pumpWidget(FutureMintApp(controller: controller));
      await tester.pumpAndSettle();
      unawaited(
        showAiConsentDisclosure(tester.element(find.byType(DashboardScreen))),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ai-consent-disclosure')), findsOneWidget);

      void finishLoading() {
        controller.aiSettings = AiSettings.fromJson({
          ...settings(),
          'gift': _activeGift(),
        });
        // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
        controller.notifyListeners();
      }

      finishLoading();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ai-gift-notice')), findsNothing);
      expect(await AiNoticePrefs.hasSeenGiftNotice('late-user'), isFalse);

      await tester.tap(find.text('暫不啟用'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('紀錄').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ai-gift-notice')), findsNothing);
      await tester.tap(find.text('首頁').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ai-gift-notice')), findsOneWidget);
    },
  );

  testWidgets('does not open the disclosure if the gift ends meanwhile', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final controller = await _giftController(gift: _activeGift());
    await tester.pumpWidget(FutureMintApp(controller: controller));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ai-gift-enable')), findsOneWidget);
    controller.aiSettings = controller.aiSettings!.refused('ai_gift_ended');
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    controller.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ai-gift-enable')), findsNothing);
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ai-gift-notice')), findsNothing);
    expect(find.byKey(const Key('ai-consent-disclosure')), findsNothing);
  });

  testWidgets(
    'tracks seen state per account and clears only the deleted account on deletion',
    (tester) async {
      SharedPreferences.setMockInitialValues({});

      final userA = await _giftController(
        owner: 'user-a',
        gift: _activeGift(),
        onDeleteAccount: (_) async {},
      );
      await tester.pumpWidget(FutureMintApp(controller: userA));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ai-gift-notice')), findsOneWidget);
      await tester.tap(find.byKey(const Key('ai-gift-later')));
      await tester.pumpAndSettle();
      expect(await AiNoticePrefs.hasSeenGiftNotice('user-a'), isTrue);
      expect(await AiNoticePrefs.hasSeenGiftNotice('user-b'), isFalse);

      // User B signs in on the same device and still receives the gift notice.
      final userB = await _giftController(
        owner: 'user-b',
        gift: _activeGift(),
        onDeleteAccount: (_) async {},
      );
      await tester.pumpWidget(FutureMintApp(controller: userB));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ai-gift-notice')), findsOneWidget);
      await tester.tap(find.byKey(const Key('ai-gift-later')));
      await tester.pumpAndSettle();
      expect(await AiNoticePrefs.hasSeenGiftNotice('user-b'), isTrue);

      // Deleting User A clears User A's preference while keeping User B's.
      expect(await userA.deleteAccount('synthetic-password'), isTrue);
      expect(await AiNoticePrefs.hasSeenGiftNotice('user-a'), isFalse);
      expect(await AiNoticePrefs.hasSeenGiftNotice('user-b'), isTrue);
    },
  );

  for (final size in const [Size(320, 640), Size(1024, 768)]) {
    for (final scale in const [1.0, 2.0]) {
      for (final themeMode in const [ThemeMode.light, ThemeMode.dark]) {
        testWidgets(
          'gift notice fits without overflow, keeps buttons visible, and respects reduced motion & semantics '
          '(${size.width.toInt()}x${size.height.toInt()}, ${scale}x, ${themeMode.name})',
          (tester) async {
            SharedPreferences.setMockInitialValues({});
            final semantics = tester.ensureSemantics();
            try {
              tester.view.physicalSize = size;
              tester.view.devicePixelRatio = 1;
              tester.platformDispatcher.textScaleFactorTestValue = scale;
              addTearDown(tester.view.resetPhysicalSize);
              addTearDown(tester.view.resetDevicePixelRatio);
              addTearDown(
                tester.platformDispatcher.clearTextScaleFactorTestValue,
              );

              final controller = await _giftController(
                owner: 'layout-${size.width}-$scale-${themeMode.name}',
                gift: _activeGift(),
              );
              controller.setThemeMode(themeMode);

              await tester.pumpWidget(
                MediaQuery(
                  data: MediaQueryData(
                    size: size,
                    textScaler: TextScaler.linear(scale),
                    disableAnimations: true,
                  ),
                  child: ChangeNotifierProvider.value(
                    value: controller,
                    child: MaterialApp(
                      theme: FutureMintTheme.light(),
                      darkTheme: FutureMintTheme.dark(),
                      themeMode: themeMode,
                      home: const DashboardScreen(),
                    ),
                  ),
                ),
              );
              await tester.pumpAndSettle();

              expect(tester.takeException(), isNull);
              expect(find.byKey(const Key('ai-gift-notice')), findsOneWidget);
              final enable = find.byKey(const Key('ai-gift-enable'));
              final later = find.byKey(const Key('ai-gift-later'));
              expect(enable.hitTestable(), findsOneWidget);
              expect(later.hitTestable(), findsOneWidget);
              expect(tester.getSize(enable).height, greaterThanOrEqualTo(48));
              expect(tester.getSize(later).height, greaterThanOrEqualTo(48));
              final modalRect = tester.getRect(
                find.byKey(const Key('ai-gift-notice')),
              );
              expect(modalRect.left, greaterThanOrEqualTo(0));
              expect(modalRect.right, lessThanOrEqualTo(size.width));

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
}
