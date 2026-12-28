import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:futuremint_app/app/future_mint_app.dart';
import 'package:futuremint_app/auth/auth_models.dart';
import 'package:futuremint_app/auth/service_policy.dart';
import 'package:futuremint_app/core/ai_settings.dart';
import 'package:futuremint_app/core/launch_models.dart';
import 'package:futuremint_app/core/models.dart';
import 'package:futuremint_app/data/api_repository.dart';
import 'package:futuremint_app/data/guest_repository.dart';
import 'package:futuremint_app/features/subscriptions/subscription_coach.dart';
import 'package:futuremint_app/reminders/subscription_reminders.dart';
import 'package:futuremint_app/state/app_controller.dart';
import 'package:futuremint_app/state/session_controller.dart';
import 'package:http/http.dart' as http;

import '../data/ai_settings_test.dart' show api, settings;
import '../launch_client_test.dart'
    show Auth, MemoryIntents, Repo, controller, draft;

/// What the app does when an answer is late, missing or unreadable.
const timeout = ApiException(
  code: 'request_timeout',
  message: '合成測試：沒有收到回覆',
  retryable: true,
);
const adult = EligibilityStatus(
  status: 'eligible',
  canWrite: true,
  ageBand: '18-plus',
);
const granted = AiConsentStatus(granted: true, policyVersion: 'current-v2');

class AiRepo extends Repo implements AiSettingsRepository {
  @override
  Future<AiSettings> getAiSettings() async => AiSettings.fromJson(settings());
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
  Future<AiChatGptAuthorization> authorizeChatGpt() async =>
      AiChatGptAuthorization.fromJson({
        'authorizationUrl': 'https://auth.openai.com/oauth/authorize',
        'returnUrl': 'https://example.com/app/chatgpt',
        'expiresAt': '2026-12-28T12:00:00Z',
      });
  @override
  Future<AiSettings> completeChatGpt(String code) => getAiSettings();
  @override
  Future<AiSettings> disconnectChatGpt() => getAiSettings();
}

/// Saves the draft, then can lose the answer.
class LosingRepo extends Repo {
  bool loseDraft = false;
  Completer<void>? draftGate;
  Completer<void>? coachGate;
  ApiException? coachError;
  final draftKeys = <String>[];

  @override
  Future<MoneyEvent> saveDraft(
    CaptureDraft draft, {
    required String idempotencyKey,
  }) async {
    draftKeys.add(idempotencyKey);
    await draftGate?.future;
    final saved = await super.saveDraft(draft, idempotencyKey: idempotencyKey);
    if (loseDraft) {
      loseDraft = false;
      throw timeout;
    }
    return saved;
  }

  @override
  Future<CoachReply> askCoach({
    required String topic,
    required String question,
    String style = 'example',
    InvestmentScenarioId? scenarioId,
    int? selectedYear,
  }) async {
    await coachGate?.future;
    if (coachError case final error?) throw error;
    return super.askCoach(topic: topic, question: question, style: style);
  }
}

class GatedAuth extends Auth {
  Completer<AiConsentStatus>? consentGate;
  final eligibilityGates = <String, Completer<EligibilityStatus>>{};

  @override
  Future<AiConsentStatus> getAiConsent(String token) =>
      consentGate?.future ?? super.getAiConsent(token);

  @override
  Future<EligibilityStatus?> getEligibility(String token) =>
      eligibilityGates[token]?.future ?? super.getEligibility(token);
}

/// Loses the answers to consent changes while [offline]. The consent stays on
/// the server until a withdrawal gets through.
class _OfflineConsentAuth extends GatedAuth {
  bool offline = false;
  final sent = <bool>[];
  @override
  Future<AiConsentStatus> updateVersionedAiConsent({
    required String token,
    required bool granted,
    String? policyVersion,
  }) async {
    sent.add(granted);
    if (offline) throw timeout;
    return consent = await super.updateVersionedAiConsent(
      token: token,
      granted: granted,
      policyVersion: policyVersion,
    );
  }
}

class _SlowConsentAuth extends GatedAuth {
  Completer<void>? updateGate;
  @override
  Future<AiConsentStatus> updateVersionedAiConsent({
    required String token,
    required bool granted,
    String? policyVersion,
  }) async {
    await updateGate?.future;
    return super.updateVersionedAiConsent(
      token: token,
      granted: granted,
      policyVersion: policyVersion,
    );
  }
}

Future<SessionController> signedIn(GatedAuth auth, Repo repo) async {
  auth
    ..eligibility = adult
    ..consent = granted;
  final session = controller(auth, repo);
  addTearDown(session.dispose);
  await session.start();
  expect(session.app!.isAiEnabled, isTrue);
  return session;
}

void main() {
  group('AI consent', () {
    Future<AppController> withConsent(
      Future<AiConsentStatus> Function(bool) update, {
      required AiConsentStatus server,
      required List<String> reads,
    }) async {
      final app = AppController(
        repository: AiRepo(),
        mode: AppMode.authenticated,
        onAiConsentChanged: update,
        onReadAiConsent: () async {
          reads.add('read');
          return server;
        },
      );
      addTearDown(app.dispose);
      await app.loadAiSettings();
      app.applyServerConsent(
        const AiConsentStatus(granted: true, policyVersion: 'system-small'),
      );
      expect(app.isAiEnabled, isTrue);
      return app;
    }

    test('a withdrawal without an answer is sent again', () async {
      final sent = <bool>[], reads = <String>[];
      final app = await withConsent(
        (granted) async {
          sent.add(granted);
          if (sent.length == 1) throw timeout;
          return const AiConsentStatus.notGranted();
        },
        server: const AiConsentStatus.notGranted(),
        reads: reads,
      );
      expect(await app.revokeAiConsent(), isTrue);
      expect(sent, [false, false]);
      expect(app.isAiEnabled, isFalse);
      expect(app.aiSettingsFailed, isFalse);
      expect(app.errorMessage, isNull);
    });

    test('AI stays off here until the server confirms a withdrawal', () async {
      const still = AiConsentStatus(
        granted: true,
        policyVersion: 'system-small',
      );
      var offline = true, server = still;
      final sent = <bool>[];
      final app = AppController(
        repository: AiRepo(),
        mode: AppMode.authenticated,
        onAiConsentChanged: (granted) async {
          sent.add(granted);
          if (offline) throw timeout;
          return server = const AiConsentStatus.notGranted();
        },
        onReadAiConsent: () async => server,
      );
      addTearDown(app.dispose);
      await app.loadAiSettings();
      app.applyServerConsent(still);

      expect(await app.revokeAiConsent(), isFalse);
      expect(app.isAiEnabled, isFalse);
      expect(app.aiSettingsFailed, isTrue);
      expect(app.errorMessage, contains('還沒確認撤回是否完成'));

      // Coming back to the app still finds the old consent on the server.
      await app.loadAiSettings(keepOnFailure: true);
      app.applyServerConsent(still);
      expect(app.isAiEnabled, isFalse);
      expect(app.aiSettingsFailed, isTrue);

      offline = false;
      expect(await app.retryAiSettings(), isTrue);
      expect(sent, everyElement(isFalse));
      expect(server.granted, isFalse);
      expect(app.isAiEnabled, isFalse);
      expect(app.aiSettingsFailed, isFalse);
    });

    test('an unclear answer does not count as a withdrawal', () async {
      const still = AiConsentStatus(
        granted: true,
        policyVersion: 'system-small',
      );
      var answer = still;
      final app = await withConsent(
        (_) async => answer,
        server: const AiConsentStatus.notGranted(),
        reads: [],
      );
      expect(await app.revokeAiConsent(), isFalse);
      expect(app.isAiEnabled, isFalse);
      // Not even a status read that says "no" settles it.
      app.applyServerConsent(const AiConsentStatus.notGranted());
      await app.loadAiSettings();
      app.applyServerConsent(still);
      expect(app.isAiEnabled, isFalse);
      expect(app.aiSettingsFailed, isTrue);

      answer = const AiConsentStatus.notGranted();
      expect(await app.retryAiSettings(), isTrue);
      expect(app.aiSettingsFailed, isFalse);
    });

    test('an unconfirmed withdrawal survives closing the app', () async {
      final auth = _OfflineConsentAuth(), store = MemoryIntents();
      auth
        ..eligibility = adult
        ..consent = granted;
      SessionController open() {
        final session = SessionController(
          auth: auth,
          store: store..token = 'a' * 43,
          authenticatedRepository: (_) => Repo(),
          guestRepository: GuestRepository.create,
          reminders: SubscriptionReminders(supported: false),
        );
        addTearDown(session.dispose);
        return session;
      }

      final first = open();
      await first.start();
      expect(first.app!.isAiEnabled, isTrue);
      auth.offline = true;
      expect(await first.app!.revokeAiConsent(), isFalse);
      expect(store.values['account-1'], contains('"withdrawal":true'));

      // The server still has the old consent and still cannot be reached.
      final second = open();
      await second.start();
      expect(second.status, SessionStatus.authenticated);
      expect(second.app!.isAiEnabled, isFalse);
      expect(second.app!.aiSettingsFailed, isTrue);
      expect(second.app!.errorMessage, isNull);
      expect(store.values, isNotEmpty);

      auth.offline = false;
      await second.resume();
      await pumpEventQueue();
      expect(auth.sent, everyElement(isFalse));
      expect(auth.consent.granted, isFalse);
      expect(second.app!.isAiEnabled, isFalse);
      expect(second.app!.aiSettingsFailed, isFalse);
      expect(store.values, isEmpty);
    });

    test('a withdrawal refused by an expired login is sent later', () async {
      const expired = ApiException(
        code: 'unauthorized',
        message: '合成測試：登入過期',
        retryable: false,
      );
      Object? failure = expired;
      final sent = <bool>[], store = MemoryIntents();
      AppController open() {
        final app = AppController(
          repository: Repo(),
          mode: AppMode.authenticated,
          intentStore: store,
          intentOwner: 'account-1',
          onAiConsentChanged: (granted) async {
            sent.add(granted);
            if (failure case final error?) throw error;
            return const AiConsentStatus.notGranted();
          },
          onReadAiConsent: () async => const AiConsentStatus.notGranted(),
        );
        addTearDown(app.dispose);
        return app;
      }

      expect(await open().revokeAiConsent(), isFalse);
      expect(sent, [false]);
      expect(store.values, isNotEmpty);

      failure = null;
      final again = open();
      await again.restorePendingIntents();
      expect(again.isAiEnabled, isFalse);
      await again.initialize();
      await pumpEventQueue();
      expect(sent, [false, false]);
      expect(again.aiSettingsFailed, isFalse);
      expect(store.values, isEmpty);
    });

    test('a withdrawal beats a status read that started during it', () async {
      final auth = _SlowConsentAuth(), repo = Repo();
      final session = await signedIn(auth, repo);
      auth.eligibilityGates['a' * 43] = Completer();
      final resuming = session.resume();
      await pumpEventQueue();
      auth.updateGate = Completer();
      final withdrawing = session.app!.revokeAiConsent();
      await pumpEventQueue();
      auth.consentGate = Completer();
      auth.eligibilityGates['a' * 43]!.complete(adult);
      await pumpEventQueue();
      auth.updateGate!.complete();
      expect(await withdrawing, isTrue);
      // This answer was read before the withdrawal was stored.
      auth.consentGate!.complete(granted);
      await resuming;
      expect(session.app!.isAiEnabled, isFalse);
    });

    test('a refused consent asks nothing; a refused withdrawal still keeps AI '
        'off', () async {
      final reads = <String>[];
      final app = await withConsent(
        (_) => throw const ApiException(
          code: 'validation_error',
          message: '合成測試：拒絕',
          retryable: false,
        ),
        server: const AiConsentStatus(
          granted: true,
          policyVersion: 'system-small',
        ),
        reads: reads,
      );
      expect(await app.updateAiConsent(true), isFalse);
      expect(reads, isEmpty);
      expect(app.isAiEnabled, isTrue);

      expect(await app.revokeAiConsent(), isFalse);
      expect(app.isAiEnabled, isFalse);
      expect(app.errorMessage, contains('還沒確認撤回是否完成'));
    });

    test('a withdrawal without an answer never holds up the records', () async {
      final store = MemoryIntents()
        ..values['account-1'] = '{"owner":"account-1","withdrawal":true}';
      final answer = Completer<AiConsentStatus>();
      final app = AppController(
        repository: Repo(),
        mode: AppMode.authenticated,
        intentStore: store,
        intentOwner: 'account-1',
        onAiConsentChanged: (_) => answer.future,
        onReadAiConsent: () async => const AiConsentStatus.notGranted(),
      );
      addTearDown(app.dispose);
      await app.restorePendingIntents();
      await app.initialize();
      expect(app.initialized, isTrue);
      expect(app.busy, isFalse);
      expect(app.isAiEnabled, isFalse);
      app.startManualCapture();
      final entry = app.captureResult!.drafts.single.copyWith(amountMinor: 75);
      expect(await app.saveDraft(entry), isTrue);
      expect(store.values['account-1'], contains('withdrawal'));

      answer.complete(const AiConsentStatus.notGranted());
      await pumpEventQueue();
      expect(app.aiSettingsFailed, isFalse);
      expect(store.values, isEmpty);
    });

    test(
      'nothing sent while the page reloads for a new policy is lost',
      () async {
        final auth = _OfflineConsentAuth(), store = MemoryIntents();
        auth
          ..eligibility = adult
          ..consent = granted;
        final before = LosingRepo(), after = _GatedProfile();
        var opened = 0;
        final session = SessionController(
          auth: auth,
          store: store..token = 'a' * 43,
          authenticatedRepository: (_) => opened++ == 0 ? before : after,
          guestRepository: GuestRepository.create,
          reminders: SubscriptionReminders(supported: false),
        );
        addTearDown(session.dispose);
        await session.start();
        final old = session.app!;
        expect(old.isAiEnabled, isTrue);

        // Only something unrelated to the AI consent has changed.
        auth.metadata = const ServicePolicy(
          aiPolicyVersion: 'current-v2',
          aiDisplayName: '測試供應商',
          aiProvider: 'test',
          dataRecipients: ['test'],
          dataTerms: '合成條款',
          guardianConsentMethod: 'in-app',
          mailEnabled: true,
          emailVerificationRequired: false,
        );
        final resuming = session.resume();
        await pumpEventQueue();
        expect(opened, 2);

        // The old page still works: a withdrawal without an answer, then a
        // record whose answer is still on its way.
        auth.offline = true;
        expect(await old.revokeAiConsent(), isFalse);
        old.startManualCapture();
        before.draftGate = Completer();
        final sent = old.captureResult!.drafts.single.copyWith(amountMinor: 75);
        final saving = old.saveDraft(sent);
        await pumpEventQueue();
        after.gate.complete();
        await resuming;
        await pumpEventQueue();

        final next = session.app!;
        expect(next, isNot(same(old)));
        expect(next.isAiEnabled, isFalse);
        expect(next.hasUnconfirmedDraft, isTrue);
        expect(next.captureResult!.drafts.single.draftId, sent.draftId);
        expect(next.captureResult!.drafts.single.amountMinor, 75);

        // The late answer reaches the closed page and must not clear anything.
        before.draftGate!.complete();
        await saving;
        expect(store.values['account-1'], contains('"withdrawal":true'));
        expect(store.values['account-1'], contains(sent.draftId));
      },
    );

    test('unreadable answers become an unknown outcome', () async {
      final matcher = throwsA(
        isA<ApiException>()
            .having((e) => e.code, 'code', 'invalid_response')
            .having((e) => e.retryable, 'retryable', isTrue),
      );
      for (final body in ['{"data":{"unexpected":true}}', '{"data":[]}', '{']) {
        final r = api((_) async => http.Response(body, 200));
        await expectLater(r.getAiSettings(), matcher, reason: body);
        await expectLater(
          r.saveDraft(draft('d', 10), idempotencyKey: 'k'),
          matcher,
          reason: body,
        );
        await expectLater(
          r.createSubscription(_subscription, idempotencyKey: 'k'),
          matcher,
          reason: body,
        );
      }
    });

    test('a late refusal beats a status read that started before', () async {
      final auth = GatedAuth(), repo = LosingRepo();
      final session = await signedIn(auth, repo);
      auth.consentGate = Completer();
      final resuming = session.resume();
      await pumpEventQueue();
      repo.coachError = const ApiException(
        code: 'ai_consent_required',
        message: '合成測試：需要同意',
        retryable: false,
      );
      expect(
        await session.app!.askCoach(topic: 'general', question: '如何記帳？'),
        isFalse,
      );
      auth.consentGate!.complete(granted);
      await resuming;
      expect(session.app!.isAiEnabled, isFalse);
    });

    test('a withdrawal elsewhere applies while the app is busy', () async {
      final auth = GatedAuth(), repo = LosingRepo();
      final session = await signedIn(auth, repo);
      auth.consentGate = Completer();
      final resuming = session.resume();
      await pumpEventQueue();
      repo.coachGate = Completer();
      final asking = session.app!.askCoach(topic: 'general', question: '合成？');
      auth.consentGate!.complete(const AiConsentStatus.notGranted());
      await resuming;
      expect(session.app!.busy, isTrue);
      expect(session.app!.isAiEnabled, isFalse);
      repo.coachGate!.complete();
      await asking;
      expect(session.app!.isAiEnabled, isFalse);
    });

    test('a passing outage on resume keeps the consent and drafts', () async {
      const limited = ApiException(
        code: 'rate_limited',
        message: '合成測試：太頻繁',
        retryable: true,
      );
      final auth = GatedAuth(), repo = LosingRepo();
      final session = await signedIn(auth, repo);
      expect(await session.app!.parseCapture('今天買珍奶 75'), isTrue);
      auth.consentError = limited;
      await session.resume();
      expect(session.app!.isAiEnabled, isTrue);
      expect(session.app!.captureResult!.drafts, hasLength(1));

      // At sign-in nothing is confirmed yet, so the same failure keeps AI off.
      final fresh = controller(auth, LosingRepo());
      addTearDown(fresh.dispose);
      await fresh.start();
      expect(fresh.status, SessionStatus.authenticated);
      expect(fresh.app!.isAiEnabled, isFalse);
    });
  });

  group('switching accounts', () {
    test('a slow answer for the previous account changes nothing', () async {
      final auth = GatedAuth()..eligibility = adult;
      final session = controller(auth, Repo());
      addTearDown(session.dispose);
      final slow = auth.eligibilityGates['a' * 43] = Completer();
      final first = session.start();
      await pumpEventQueue();
      auth.result = AuthSession(
        token: 'b' * 43,
        account: auth.result.account.copyWith(profileComplete: true),
      );
      await session.login(email: 'other@example.com', password: 'synthetic');
      expect(session.status, SessionStatus.authenticated);
      slow.complete(
        const EligibilityStatus(status: 'guardian-required', canWrite: false),
      );
      await first;
      expect(session.status, SessionStatus.authenticated);
      expect(session.eligibility!.canWrite, isTrue);
      expect(session.app!.canWrite, isTrue);
    });

    testWidgets('a reminder opens only for the account it belongs to', (
      tester,
    ) async {
      final auth = GatedAuth()..eligibility = adult;
      final session = controller(auth, Repo());
      addTearDown(session.dispose);
      await session.start();
      await tester.pumpWidget(FutureMintApp(session: session));
      await tester.pumpAndSettle();

      session.reminders.onOpen!('account-1');
      await tester.pumpAndSettle();
      expect(find.byType(SubscriptionCoachScreen), findsOneWidget);
      await session.logout();
      await tester.pumpAndSettle();
      await session.login(email: 'a@example.com', password: 'synthetic');
      await tester.pumpAndSettle();
      expect(find.byType(SubscriptionCoachScreen), findsNothing);

      // The other account signs in before the reminder page is drawn.
      session.reminders.onOpen!('account-1');
      await tester.idle();
      auth.result = AuthSession(
        token: 'b' * 43,
        account: PublicAccount(
          id: 'account-2',
          email: 'other@example.com',
          profileComplete: true,
          createdAt: DateTime.utc(2026),
        ),
      );
      await session.login(email: 'other@example.com', password: 'synthetic');
      await tester.pumpAndSettle();
      expect(session.account!.id, 'account-2');
      expect(find.byType(SubscriptionCoachScreen), findsNothing);
      expect(tester.takeException(), isNull);
    });

    test('a closed account no longer touches shared state', () async {
      var changes = 0;
      final repo = LosingRepo()
        ..coachGate = Completer()
        ..coachError = const ApiException(
          code: 'guardian_consent_required',
          message: '合成測試',
          retryable: false,
        );
      final app = AppController(
        repository: repo,
        mode: AppMode.guest,
        onEligibilityChanged: () async => changes++,
      );
      final asking = app.askCoach(topic: 'general', question: '合成？');
      app.dispose();
      repo.coachGate!.complete();
      expect(await asking, isFalse);
      expect(changes, 0);
    });
  });

  test('a draft without an answer is locked until it is confirmed', () async {
    final repo = LosingRepo()..loseDraft = true;
    final app = AppController(repository: repo, mode: AppMode.guest);
    addTearDown(app.dispose);
    await app.initialize();
    app.startManualCapture();
    final sent = app.captureResult!.drafts.single.copyWith(amountMinor: 75);
    expect(await app.saveDraft(sent), isFalse);
    expect(app.hasUnconfirmedDraft, isTrue);

    // Nothing may replace or drop it: its key is the only way to find out.
    app.discardDraft(sent.draftId);
    app.startManualCapture();
    expect(await app.parseCapture('晚餐 90'), isFalse);
    expect(app.errorMessage, contains('請先確認上一筆'));
    app.applyAiConsent(const AiConsentStatus.notGranted());
    expect(app.captureResult!.drafts.single.amountMinor, 75);

    expect(await app.saveDraft(app.captureResult!.drafts.single), isTrue);
    expect(repo.draftKeys.toSet(), hasLength(1));
    expect(app.events.where((e) => e.amountMinor == 75), hasLength(1));
    expect(app.hasUnconfirmedDraft, isFalse);
    expect(app.captureResult, isNull);
  });

  test('turning AI off while a draft is sent does not lose it', () async {
    final repo = LosingRepo()
      ..loseDraft = true
      ..draftGate = Completer();
    final app = AppController(repository: repo, mode: AppMode.guest);
    addTearDown(app.dispose);
    await app.initialize();
    expect(await app.parseCapture('今天買珍奶 75'), isTrue);
    final sent = app.captureResult!.drafts.single;
    expect(sent.source, isNot(CaptureSource.manual));
    final saving = app.saveDraft(sent);
    await pumpEventQueue();
    app.applyAiConsent(const AiConsentStatus.notGranted());
    repo.draftGate!.complete();
    expect(await saving, isFalse);
    expect(app.hasUnconfirmedDraft, isTrue);
    expect(await app.saveDraft(app.captureResult!.drafts.single), isTrue);
    expect(repo.draftKeys.toSet(), hasLength(1));
    expect(app.events.where((e) => e.amountMinor == 75), hasLength(1));
  });

  group('after closing the app or signing in again', () {
    const expired = ApiException(
      code: 'unauthorized',
      message: '合成測試：登入過期',
      retryable: false,
    );
    AppController open(Repo repo, MemoryIntents store) {
      final app = AppController(
        repository: repo,
        mode: AppMode.authenticated,
        intentStore: store,
        intentOwner: 'account-1',
      );
      addTearDown(app.dispose);
      return app;
    }

    test('a record that may be stored comes back with its key', () async {
      final repo = LosingRepo()..loseDraft = true, store = MemoryIntents();
      final first = open(repo, store);
      await first.initialize();
      first.startManualCapture();
      final sent = first.captureResult!.drafts.single.copyWith(amountMinor: 75);
      expect(await first.saveDraft(sent), isFalse);
      expect(store.values['account-1'], contains(sent.draftId));

      // Signing in again finds the same record, still locked.
      final second = open(repo, store);
      await second.restorePendingIntents();
      await second.initialize();
      expect(second.hasUnconfirmedDraft, isTrue);
      expect(second.noticeMessage, contains('再次確認'));
      expect(second.captureResult!.drafts.single.amountMinor, 75);
      expect(
        await second.saveDraft(second.captureResult!.drafts.single),
        isTrue,
      );
      expect(repo.draftKeys.toSet(), hasLength(1));
      expect(second.events.where((e) => e.amountMinor == 75), hasLength(1));
      expect(store.values, isEmpty);
    });

    test('a kept record names the same moment in any time zone', () async {
      final repo = LosingRepo()..loseDraft = true, store = MemoryIntents();
      final app = open(repo, store);
      await app.initialize();
      final at = DateTime(2026, 10, 1, 9, 30), next = DateTime(2026, 11, 1, 9);
      final sent = draft('zone', 120).copyWith(
        type: MoneyEventType.subscription,
        occurredAt: at,
        recurrence: RecurrenceDetails(
          billingCycle: BillingCycle.monthly,
          nextBillingAt: next,
        ),
      );
      expect(await app.saveDraft(sent), isFalse);
      final kept =
          ((jsonDecode(store.values['account-1']!) as Map)['drafts'] as List)
                  .single
              as Map;
      // Without the zone, another time zone would read another moment.
      expect(kept['occurredAt'], at.toUtc().toIso8601String());
      expect(
        (kept['recurrence'] as Map)['nextBillingAt'],
        next.toUtc().toIso8601String(),
      );
    });

    test('a refused record leaves nothing behind', () async {
      final store = MemoryIntents();
      final app = open(_RefusingRepo(), store);
      await app.initialize();
      app.startManualCapture();
      final sent = app.captureResult!.drafts.single.copyWith(amountMinor: 75);
      expect(await app.saveDraft(sent), isFalse);
      expect(app.hasUnconfirmedDraft, isFalse);
      expect(store.values, isEmpty);
      app.discardDraft(sent.draftId);
      expect(app.captureResult, isNull);
    });

    test('a device that cannot store it still saves the record', () async {
      final app = open(Repo(), MemoryIntents()..failWrite = true);
      await app.initialize();
      app.startManualCapture();
      final sent = app.captureResult!.drafts.single.copyWith(amountMinor: 75);
      expect(await app.saveDraft(sent), isTrue);
      expect(app.events.where((e) => e.amountMinor == 75), hasLength(1));
    });

    test(
      'an expired login keeps what an earlier try may have stored',
      () async {
        final repo = Repo(), store = MemoryIntents();
        final app = open(repo, store);
        await app.initialize();
        Future<void> buy() => app.placeInvestmentOrder(
          symbol: '2330',
          side: InvestmentOrderSide.buy,
          quantity: 1,
        );

        // Refused on the first try: nothing was stored, so nothing is pending.
        repo.beforeRequest = () => throw expired;
        await buy();
        await app.saveSubscription(_subscription);
        expect(app.hasPendingOrder, isFalse);
        expect(app.hasPendingSubscription, isFalse);
        expect(store.values, isEmpty);

        repo
          ..beforeRequest = null
          ..lose = true
          ..loseSubscription = true;
        await buy();
        await app.saveSubscription(_subscription);
        expect(app.hasPendingOrder, isTrue);
        expect(app.hasPendingSubscription, isTrue);
        final keys = [repo.keys.last, repo.subscriptionKeys.last];

        repo.beforeRequest = () => throw expired;
        await app.retryPendingOrder();
        await app.retryPendingSubscription();
        expect(app.hasPendingOrder, isTrue);
        expect(app.hasPendingSubscription, isTrue);

        // The same account signs in again and settles both with the same keys.
        repo.beforeRequest = null;
        final again = open(repo, store);
        await again.restorePendingIntents();
        await again.initialize();
        await again.retryPendingOrder();
        expect(await again.retryPendingSubscription(), isTrue);
        expect([repo.keys.last, repo.subscriptionKeys.last], keys);
        expect(again.investmentLab!.orders, hasLength(1));
        expect(again.subscriptions.items, hasLength(1));
        expect(store.values, isEmpty);
      },
    );
  });

  test('a failed reading keeps the drafts already on screen', () async {
    final app = AppController(repository: _ParseOnce(), mode: AppMode.guest);
    addTearDown(app.dispose);
    await app.initialize();
    expect(await app.parseCapture('今天買珍奶 75'), isTrue);
    expect(await app.parseCapture('晚餐 90'), isFalse);
    expect(app.captureResult!.drafts.single.amountMinor, 75);
  });

  test('an order answer without the order keeps it pending', () async {
    final repo = _OtherOrderRepo();
    final app = AppController(repository: repo, mode: AppMode.guest);
    addTearDown(app.dispose);
    await app.initialize();
    Future<void> buy() => app.placeInvestmentOrder(
      symbol: '2330',
      side: InvestmentOrderSide.buy,
      quantity: 1,
    );
    await buy();
    expect(app.hasPendingOrder, isFalse);
    final before = app.lastOrderKey;

    repo.stale = true;
    await buy();
    expect(app.hasPendingOrder, isTrue);
    expect(app.lastOrderKey, before);
    expect(app.errorMessage, contains('回覆中沒有這筆訂單'));

    repo.stale = false;
    await app.retryPendingOrder();
    expect(app.hasPendingOrder, isFalse);
    expect(repo.keys, hasLength(3));
    expect(repo.keys[2], repo.keys[1]);
    expect(app.investmentLab!.orders, hasLength(2));
  });

  group('record filter', () {
    test('a change shows even when the refresh after it fails', () async {
      final repo = Repo();
      for (var i = 0; i < 55; i++) {
        await repo.saveDraft(draft('$i', i + 1), idempotencyKey: 'k$i');
      }
      await repo.saveDraft(
        draft('income', 900).copyWith(
          type: MoneyEventType.income,
          category: MoneyCategory.income,
          occurredAt: DateTime.utc(2026, 9, 1),
        ),
        idempotencyKey: 'income',
      );
      final app = AppController(repository: repo, mode: AppMode.guest);
      addTearDown(app.dispose);
      await app.initialize();
      await app.setEventFilter(MoneyEventType.income);
      final income = app.visibleEvents.single;
      expect(app.events.any((e) => e.id == income.id), isFalse);

      repo.fail = true;
      expect(
        await app.updateMoneyEvent(
          income.id,
          draft('income', 950).copyWith(
            type: MoneyEventType.income,
            category: MoneyCategory.income,
          ),
        ),
        isTrue,
      );
      expect(app.visibleEvents.single.amountMinor, 950);
      expect(await app.deleteMoneyEvent(income.id), isTrue);
      expect(app.visibleEvents, isEmpty);
      expect(app.noticeMessage, contains('紀錄已刪除'));
    });

    test('a page asked for earlier cannot bring back a deleted one', () async {
      final repo = _DeletedPages();
      final app = AppController(repository: repo, mode: AppMode.guest);
      addTearDown(app.dispose);
      await app.initialize();
      final filtering = app.setEventFilter(MoneyEventType.income);
      expect(app.visibleEvents.map((e) => e.id), ['shown']);
      repo.fail = true;
      expect(await app.deleteMoneyEvent('shown'), isTrue);
      expect(app.filterBusy, isFalse);
      repo.gate.complete(_page('shown'));
      await filtering;
      expect(app.visibleEvents, isEmpty);
      expect(app.hasMoreEvents, isTrue);
    });

    test('only the latest request may answer after A, B, A', () async {
      final repo = _GatedPages();
      final app = AppController(repository: repo, mode: AppMode.guest);
      addTearDown(app.dispose);
      await app.initialize();
      final income = app.setEventFilter(MoneyEventType.income);
      final expense = app.setEventFilter(MoneyEventType.expense);
      final again = app.setEventFilter(MoneyEventType.income);
      expect(repo.gates, hasLength(3));
      repo.gates[0].complete(_page('old'));
      repo.gates[1].completeError(timeout);
      await Future.wait([income, expense]);
      expect(app.visibleEvents, isEmpty);
      expect(app.filterBusy, isTrue);
      expect(app.noticeMessage, isNull);
      repo.gates[2].complete(_page('new'));
      await again;
      expect(app.visibleEvents.map((e) => e.id), ['new']);
      expect(app.filterBusy, isFalse);
    });
  });
}

MoneyEventPage _page(String id) => MoneyEventPage([
  MoneyEvent(
    id: id,
    userId: 'account-1',
    type: MoneyEventType.income,
    amountMinor: 100,
    currency: 'TWD',
    category: MoneyCategory.income,
    occurredAt: DateTime.utc(2026, 9),
    createdAt: DateTime.utc(2026, 9),
    updatedAt: DateTime.utc(2026, 9),
  ),
], null);

class _GatedPages extends Repo {
  final gates = <Completer<MoneyEventPage>>[];
  @override
  Future<MoneyEventPage> listMoneyEventPage({
    String? cursor,
    MoneyEventType? type,
  }) async {
    if (type == null) return const MoneyEventPage([], 'older');
    gates.add(Completer());
    return gates.last.future;
  }
}

final _subscription = SubscriptionInput(
  name: '合成訂閱',
  amountMinor: 120,
  billingCycle: BillingCycle.monthly,
  anchorDate: DateTime(2026, 10),
);

/// Loads only once [gate] opens.
class _GatedProfile extends Repo {
  final gate = Completer<void>();
  @override
  Future<UserProfile> getProfile() async {
    await gate.future;
    return super.getProfile();
  }
}

class _RefusingRepo extends Repo {
  @override
  Future<MoneyEvent> saveDraft(
    CaptureDraft draft, {
    required String idempotencyKey,
  }) async => throw const ApiException(
    code: 'validation_error',
    message: '合成測試：拒絕',
    retryable: false,
  );
}

class _DeletedPages extends Repo {
  final gate = Completer<MoneyEventPage>();
  @override
  Future<MoneyEventPage> listMoneyEventPage({
    String? cursor,
    MoneyEventType? type,
  }) async => type == null
      ? MoneyEventPage(_page('shown').items, 'older')
      : await gate.future;
  @override
  Future<void> deleteMoneyEvent(String eventId) async {}
}

class _ParseOnce extends Repo {
  bool used = false;
  @override
  Future<CaptureResult> parseCapture(
    String text, {
    required DateTime referenceTime,
  }) async {
    if (used) throw timeout;
    used = true;
    return super.parseCapture(text, referenceTime: referenceTime);
  }
}

/// Can answer with the portfolio from before the order.
class _OtherOrderRepo extends Repo {
  bool stale = false;
  @override
  Future<InvestmentLab> placeInvestmentOrder({
    required String symbol,
    required InvestmentOrderSide side,
    required int quantity,
    required String idempotencyKey,
  }) async {
    if (!stale) {
      return super.placeInvestmentOrder(
        symbol: symbol,
        side: side,
        quantity: quantity,
        idempotencyKey: idempotencyKey,
      );
    }
    keys.add(idempotencyKey);
    return getInvestmentLab();
  }
}
