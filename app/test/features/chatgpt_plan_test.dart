import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremint_app/app/future_mint_app.dart';
import 'package:futuremint_app/auth/auth_models.dart';
import 'package:futuremint_app/auth/service_policy.dart';
import 'package:futuremint_app/core/ai_settings.dart';
import 'package:futuremint_app/core/chatgpt_oauth.dart';
import 'package:futuremint_app/core/models.dart';
import 'package:futuremint_app/data/api_repository.dart';
import 'package:futuremint_app/design/theme.dart';
import 'package:futuremint_app/features/capture/capture_screen.dart';
import 'package:futuremint_app/features/future_seed/future_seed_screen.dart';
import 'package:futuremint_app/features/future_seed/investment_lab_screen.dart';
import 'package:futuremint_app/features/learning/learning_screen.dart';
import 'package:futuremint_app/features/settings/ai_assistant_screen.dart';
import 'package:futuremint_app/reminders/subscription_reminders.dart';
import 'package:futuremint_app/state/app_controller.dart';
import 'package:futuremint_app/state/session_controller.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/ai_settings_test.dart' show settings;
import '../launch_client_test.dart' show Auth, Repo;
import '../state/session_controller_test.dart' show FakeStore;

const _testApiHost = 'api.synthetic-futuremint.app';
final _testApiUri = Uri.parse('https://$_testApiHost/api/');

/// Same shape as the API's one-time code: 43 base64url characters.
String _code(String name) => name.padRight(43, 'x');

class _FakeWebAuth implements ChatGptWebAuth {
  final calls = <(Uri, String, String)>[];
  Future<String> Function(Uri uri, String host, String path)? handler;

  @override
  Future<String> authenticate({
    required Uri authorizationUri,
    required String httpsHost,
    String httpsPath = chatGptReturnPath,
  }) {
    calls.add((authorizationUri, httpsHost, httpsPath));
    if (handler != null) {
      return handler!(authorizationUri, httpsHost, httpsPath);
    }
    return Future.value(
      'https://$_testApiHost/app/chatgpt?code=${_code('valid')}',
    );
  }
}

class _ChatGptRepo extends Repo implements AiSettingsRepository {
  String activeSource = 'system';
  String activeProvider = 'openai';
  String activeProviderName = 'OpenAI';
  String? activeModel = 'small';
  bool available = true;
  String? unavailableReason;
  String? ownReason;
  JsonMap? gift;
  bool chatgptEnabled = true;
  bool chatgptConnected = false;
  bool chatgptNeedsReconnect = false;
  String chatgptModel = 'gpt-5-mini';
  String chatgptModelName = 'GPT-5 mini';
  String authUrl = 'https://auth.openai.com/oauth/authorize?state=synthetic';
  String returnUrl = 'https://$_testApiHost/app/chatgpt';
  final completedCodes = <String>[];
  Object? settingsError, coachError;
  Completer<void>? refreshGate;

  @override
  Future<FinancialInsights> getInsights() async {
    await refreshGate?.future;
    return super.getInsights();
  }

  @override
  Future<CoachReply> askCoach({
    required String topic,
    required String question,
    String style = 'example',
    InvestmentScenarioId? scenarioId,
    int? selectedYear,
  }) async {
    if (coachError != null) throw coachError!;
    return super.askCoach(topic: topic, question: question, style: style);
  }

  int disconnects = 0;

  JsonMap _policy(String version, String terms) => {
    'dataRecipients': ['OpenAI'],
    'dataTerms': terms,
    'policyVersion': version,
    'reviewed': true,
  };

  @override
  Future<AiSettings> getAiSettings() async {
    if (settingsError != null) throw settingsError!;
    final base = settings(reason: ownReason);
    return AiSettings.fromJson({
      ...base,
      'source': activeSource,
      'gift': gift,
      'active': {
        'source': activeSource,
        'provider': activeProvider,
        'providerName': activeProviderName,
        'model': activeModel,
        'available': available,
        'unavailableReason': unavailableReason,
        'policy': _policy(
          '$activeSource-$activeProvider',
          '資料條款 $activeProvider',
        ),
      },
      'own': {
        ...(base['own'] as JsonMap),
        'chatgpt': {
          'enabled': chatgptEnabled,
          'connected': chatgptConnected,
          'needsReconnect': chatgptNeedsReconnect,
          'model': chatgptConnected ? chatgptModel : null,
          'modelName': chatgptConnected ? chatgptModelName : null,
          'connectedAt': chatgptConnected ? '2026-12-28T10:00:00Z' : null,
          'policy': _policy('own-chatgpt', '透過你的 ChatGPT 方案處理請求。'),
        },
      },
    });
  }

  @override
  Future<AiChatGptAuthorization> authorizeChatGpt() async =>
      AiChatGptAuthorization.fromJson({
        'authorizationUrl': authUrl,
        'returnUrl': returnUrl,
        'expiresAt': '2026-12-28T12:00:00Z',
      });

  @override
  Future<AiSettings> completeChatGpt(String code) async {
    completedCodes.add(code);
    chatgptConnected = true;
    chatgptNeedsReconnect = false;
    activeSource = 'own';
    activeProvider = 'chatgpt';
    activeProviderName = 'ChatGPT';
    activeModel = chatgptModel;
    available = true;
    unavailableReason = null;
    return getAiSettings();
  }

  @override
  Future<AiSettings> selectAiSource(String? provider) async {
    if (provider == null) {
      activeSource = 'system';
      activeProvider = 'openai';
      activeProviderName = 'OpenAI';
      activeModel = 'small';
    } else if (provider == 'chatgpt') {
      activeSource = 'own';
      activeProvider = 'chatgpt';
      activeProviderName = 'ChatGPT';
      activeModel = chatgptModel;
    } else {
      activeSource = 'own';
      activeProvider = provider;
      activeProviderName = provider;
      activeModel = 'small';
    }
    return getAiSettings();
  }

  @override
  Future<AiSettings> disconnectChatGpt() async {
    disconnects++;
    chatgptConnected = false;
    chatgptNeedsReconnect = false;
    if (activeSource == 'own' && activeProvider == 'chatgpt') {
      activeSource = 'system';
      activeProvider = 'openai';
      activeProviderName = 'OpenAI';
      activeModel = 'small';
    }
    return getAiSettings();
  }

  @override
  Future<AiSettings> saveCredential(
    String provider,
    String model, {
    String? apiKey,
  }) => getAiSettings();

  @override
  Future<AiSettings> removeCredential(String provider) => selectAiSource(null);

  @override
  Future<AiSettings> testCredential(String provider) => getAiSettings();
}

/// The settings shortcut only sits in the page header on phone widths.
void _usePhoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<(AppController, _ChatGptRepo, _FakeWebAuth)> _setup({
  String owner = 'adult-1',
  String? appLinkHost = _testApiHost,
  Uri? apiBaseUri,
  bool httpsCallbackSupported = true,
  void Function(_ChatGptRepo)? configure,
  AiConsentStatus consent = const AiConsentStatus.notGranted(),
  Future<void> Function()? onUnauthorized,
}) async {
  final repo = _ChatGptRepo();
  configure?.call(repo);
  final webAuth = _FakeWebAuth();
  final controller = AppController(
    repository: repo,
    mode: AppMode.authenticated,
    intentOwner: owner,
    accountEmail: '$owner@example.com',
    webAuth: webAuth,
    appLinkHost: appLinkHost,
    apiBaseUri: apiBaseUri ?? _testApiUri,
    httpsCallbackSupported: httpsCallbackSupported,
    onUnauthorized: onUnauthorized,
    onAiConsentChanged: (granted) async => AiConsentStatus(
      granted: granted,
      policyVersion: '${repo.activeSource}-${repo.activeProvider}',
    ),
  );
  await controller.initialize();
  await controller.loadAiSettings();
  if (consent.granted) controller.applyAiConsent(consent);
  return (controller, repo, webAuth);
}

void main() {
  test('iOS 17.4+ version parser accepts 17.4+ and rejects older versions', () {
    for (final v in [
      'Version 15.0 (Build 19A346)',
      'Version 16.7.2 (Build 20H115)',
      'Version 17.0 (Build 21A329)',
      'Version 17.3.1 (Build 21D61)',
      'invalid',
      '',
    ]) {
      expect(isSupportedIosVersion(v), isFalse, reason: v);
    }
    for (final v in [
      'Version 17.4 (Build 21E219)',
      'Version 17.4.1 (Build 21E236)',
      'Version 17.6 (Build 21G80)',
      'Version 18.2 (Build 22C152)',
      'iOS 26.0',
    ]) {
      expect(isSupportedIosVersion(v), isTrue, reason: v);
    }
  });

  testWidgets(
    'router sends /settings/ai/chatgpt to ChatGPT detail screen instead of :provider, and hides ChatGPT when APP_LINK_HOST is unset/mismatched, Web, or backend disabled',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      _usePhoneSize(tester);
      final (controller, repo, _) = await _setup(
        configure: (r) {
          r.gift = {
            'active': false,
            'endsAt': '2026-12-01T00:00:00Z',
            'days': 30,
            'dailyLimit': 30,
          };
        },
      );

      await tester.pumpWidget(FutureMintApp(controller: controller));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('設定'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('AI 助理'));
      await tester.pumpAndSettle();

      expect(find.text('ChatGPT 方案'), findsOneWidget);
      expect(find.text('用你的 ChatGPT 方案，不用 API 金鑰'), findsOneWidget);
      await tester.tap(find.text('ChatGPT 方案'));
      await tester.pumpAndSettle();

      expect(find.byType(AiChatGptScreen), findsOneWidget);
      expect(find.byType(AiProviderScreen), findsNothing);
      expect(find.text('使用 ChatGPT 繼續'), findsOneWidget);
      expect(find.textContaining('Go、Plus、Pro 與 Business'), findsOneWidget);
      expect(find.textContaining('加密保存登入憑證'), findsOneWidget);
      expect(find.textContaining('看不到你在 ChatGPT 的對話紀錄'), findsOneWidget);
      expect(find.textContaining('透過你的 ChatGPT 方案處理請求。'), findsOneWidget);

      // Missing APP_LINK_HOST or mismatched APP_LINK_HOST hides ChatGPT even when backend enabled.
      for (final (host, api) in [
        ('', _testApiUri),
        ('other.synthetic-futuremint.app', _testApiUri),
        (_testApiHost, Uri.parse('http://$_testApiHost/api/')),
      ]) {
        final (unlinked, _, _) = await _setup(
          appLinkHost: host,
          apiBaseUri: api,
        );
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: unlinked,
            child: const MaterialApp(home: AiAssistantScreen()),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('ChatGPT 方案'), findsNothing);
      }

      // Web hides the ChatGPT option.
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: controller,
          child: const MaterialApp(home: AiAssistantScreen(isWeb: true)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('ChatGPT 方案'), findsNothing);

      // Disabled chatgpt on backend hides the ChatGPT option on mobile too.
      repo.chatgptEnabled = false;
      await controller.loadAiSettings();
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: controller,
          child: const MaterialApp(home: AiAssistantScreen(isWeb: false)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('ChatGPT 方案'), findsNothing);
    },
  );

  testWidgets(
    'older iOS (< 17.4) shows 需要 iOS 17.4 以上 and disables connect button without crashing',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final (oldIos, _, webAuth) = await _setup(httpsCallbackSupported: false);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: oldIos,
          child: const MaterialApp(home: AiAssistantScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('需要 iOS 17.4 以上'), findsOneWidget);
      await tester.tap(find.text('ChatGPT 方案'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('chatgpt-ios-unsupported-notice')),
        findsOneWidget,
      );
      expect(find.text('需要 iOS 17.4 以上'), findsOneWidget);
      final continueBtn = tester.widget<FilledButton>(
        find.byKey(const Key('chatgpt-continue')),
      );
      expect(continueBtn.onPressed, isNull);
      expect(webAuth.calls, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'completes HTTPS ChatGPT OAuth, re-prompts consent, shows first-time notice once, switches sources, and disconnects with confirmation',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final (controller, repo, webAuth) = await _setup(
        consent: const AiConsentStatus(
          granted: true,
          policyVersion: 'system-openai',
        ),
      );

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: controller,
          child: const MaterialApp(home: AiAssistantScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('ChatGPT 方案'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('chatgpt-continue')));
      await tester.pumpAndSettle();

      expect(webAuth.calls, hasLength(1));
      expect(webAuth.calls.single.$1.host, 'auth.openai.com');
      expect(webAuth.calls.single.$2, _testApiHost);
      expect(webAuth.calls.single.$3, '/app/chatgpt');
      expect(repo.completedCodes, [_code('valid')]);

      // Source changed -> consent disclosure is shown and AI is off until consented.
      expect(find.byKey(const Key('ai-consent-disclosure')), findsOneWidget);
      expect(controller.isAiEnabled, isFalse);
      await tester.tap(find.byKey(const Key('enable-ai-consent')));
      await tester.pumpAndSettle();
      expect(controller.isAiEnabled, isTrue);

      // First-time notice appears once with usage management guidance.
      expect(
        find.byKey(const Key('chatgpt-first-connect-notice')),
        findsOneWidget,
      );
      expect(find.text('已使用你的 ChatGPT 方案'), findsOneWidget);
      expect(find.textContaining('ChatGPT 設定管理用量'), findsOneWidget);
      expect(find.text('重新連結'), findsOneWidget);
      expect(find.text('管理用量'), findsOneWidget);
      expect(find.text('中斷連結'), findsOneWidget);

      // Re-linking while already connected does not repeat the first-time notice.
      await tester.tap(find.byTooltip('關閉訊息'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('chatgpt-first-connect-notice')),
        findsNothing,
      );
      await tester.tap(find.text('重新連結'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('chatgpt-first-connect-notice')),
        findsNothing,
      );

      // Back on AI Assistant page: shows active ChatGPT plan, usage link, and model name.
      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      expect(find.text('使用 ChatGPT 方案'), findsOneWidget);
      expect(find.text('管理用量'), findsOneWidget);
      expect(find.text('已連結 · GPT-5 mini'), findsOneWidget);
      expect(
        tester
            .widget<ListTile>(find.widgetWithText(ListTile, '自己的 API 金鑰'))
            .selected,
        isFalse,
      );

      // Switch back to system AI, then re-open ChatGPT detail page to select '設為使用中'.
      await tester.tap(find.text('系統預設（推薦）'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('暫不啟用'));
      await tester.pumpAndSettle();
      expect(controller.aiSettings!.source, 'system');

      await tester.tap(find.text('ChatGPT 方案'));
      await tester.pumpAndSettle();
      expect(find.text('設為使用中'), findsOneWidget);
      await tester.tap(find.text('設為使用中'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('enable-ai-consent')));
      await tester.pumpAndSettle();
      expect(controller.aiSettings!.uses('chatgpt'), isTrue);

      // Disconnect asks for confirmation first.
      await tester.tap(find.text('中斷連結'));
      await tester.pumpAndSettle();
      expect(find.text('中斷 ChatGPT 連結？'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(repo.disconnects, 0);

      await tester.tap(find.text('中斷連結'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('確認中斷'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('暫不啟用'));
      await tester.pumpAndSettle();
      expect(repo.disconnects, 1);
      expect(controller.aiSettings!.source, 'system');
      expect(find.text('使用 ChatGPT 繼續'), findsOneWidget);
    },
  );

  testWidgets(
    'quietly handles user cancel and rejects bad auth URLs, bad returnUrl, and bad HTTPS callbacks without leaking URLs or codes',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final (controller, repo, webAuth) = await _setup();

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: controller,
          child: const MaterialApp(home: AiChatGptScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Native browser cancellation (PlatformException CANCELED) is silent.
      webAuth.handler = (_, _, _) async => throw PlatformException(
        code: 'CANCELED',
        message: 'User canceled login',
      );
      await tester.tap(find.byKey(const Key('chatgpt-continue')));
      await tester.pumpAndSettle();
      expect(controller.errorMessage, isNull);
      expect(repo.completedCodes, isEmpty);

      // 2. Callback query ?error=cancelled is also silent.
      webAuth.handler = (_, _, _) async =>
          'https://$_testApiHost/app/chatgpt?error=cancelled';
      await tester.tap(find.byKey(const Key('chatgpt-continue')));
      await tester.pumpAndSettle();
      expect(controller.errorMessage, isNull);
      expect(repo.completedCodes, isEmpty);

      // 3. Invalid authorization URLs and returnUrls are blocked before calling webAuth.
      final beforeCalls = webAuth.calls.length;
      for (final badAuth in [
        'http://auth.openai.com/oauth/authorize',
        'https://evil.example.com/oauth/authorize?secret=leak123',
        'https://auth.openai.com.evil.example.com/oauth/authorize',
        'https://user@auth.openai.com/oauth/authorize',
        'https://auth.openai.com:8443/oauth/authorize',
      ]) {
        repo.authUrl = badAuth;
        controller.clearMessages();
        await tester.tap(find.byKey(const Key('chatgpt-continue')));
        await tester.pumpAndSettle();
        expect(webAuth.calls.length, beforeCalls, reason: badAuth);
        expect(
          controller.errorMessage,
          aiErrorMessage('ai_chatgpt_connect_failed'),
        );
        expect(controller.errorMessage, isNot(contains('leak123')));
        expect(controller.errorMessage, isNot(contains('evil.example.com')));
      }
      repo.authUrl = 'https://auth.openai.com/oauth/authorize';

      for (final badReturn in [
        'http://$_testApiHost/app/chatgpt',
        'https://wrong.example.com/app/chatgpt',
        'https://$_testApiHost/api/app/chatgpt',
        'https://$_testApiHost/app/chatgpt/',
        'https://user@$_testApiHost/app/chatgpt',
        'https://$_testApiHost:8443/app/chatgpt',
        'https://$_testApiHost:443/app/chatgpt',
        'https://$_testApiHost/app/chatgpt?extra=1',
        'futuremint://oauth/chatgpt',
      ]) {
        repo.returnUrl = badReturn;
        controller.clearMessages();
        await tester.tap(find.byKey(const Key('chatgpt-continue')));
        await tester.pumpAndSettle();
        expect(webAuth.calls.length, beforeCalls, reason: badReturn);
        expect(
          controller.errorMessage,
          aiErrorMessage('ai_chatgpt_connect_failed'),
          reason: badReturn,
        );
      }
      repo.returnUrl = 'https://$_testApiHost/app/chatgpt';

      // 4. Invalid callback URLs (including custom schemes) and error callbacks are rejected before completeChatGpt.
      for (final (badCallback, expectedCode) in [
        (
          'futuremint://oauth/chatgpt?code=${_code('secret')}',
          'ai_chatgpt_connect_failed',
        ),
        (
          'http://$_testApiHost/app/chatgpt?code=${_code('secret')}',
          'ai_chatgpt_connect_failed',
        ),
        (
          'https://wrong.example.com/app/chatgpt?code=${_code('secret')}',
          'ai_chatgpt_connect_failed',
        ),
        (
          'https://$_testApiHost/wrong?code=${_code('secret')}',
          'ai_chatgpt_connect_failed',
        ),
        (
          'https://user@$_testApiHost/app/chatgpt?code=${_code('secret')}',
          'ai_chatgpt_connect_failed',
        ),
        (
          'https://$_testApiHost:8443/app/chatgpt?code=${_code('secret')}',
          'ai_chatgpt_connect_failed',
        ),
        ('https://$_testApiHost/app/chatgpt', 'ai_chatgpt_connect_failed'),
        (
          'https://$_testApiHost/app/chatgpt?code=short',
          'ai_chatgpt_connect_failed',
        ),
        (
          'https://$_testApiHost/app/chatgpt?code=bad%20space${'x' * 34}',
          'ai_chatgpt_connect_failed',
        ),
        (
          'https://$_testApiHost/app/chatgpt?code=${_code('valid')}#frag',
          'ai_chatgpt_connect_failed',
        ),
        (
          'https://$_testApiHost/app/chatgpt?code=${_code('valid')}&error=failed',
          'ai_chatgpt_connect_failed',
        ),
        (
          'https://$_testApiHost/app/chatgpt?error=failed',
          'ai_chatgpt_connect_failed',
        ),
        (
          'https://$_testApiHost/app/chatgpt?error=not_eligible',
          'ai_chatgpt_not_eligible',
        ),
      ]) {
        webAuth.handler = (_, _, _) async => badCallback;
        controller.clearMessages();
        await tester.tap(find.byKey(const Key('chatgpt-continue')));
        await tester.pumpAndSettle();
        expect(repo.completedCodes, isEmpty, reason: badCallback);
        expect(
          controller.errorMessage,
          aiErrorMessage(expectedCode),
          reason: badCallback,
        );
        expect(controller.errorMessage, isNot(contains(_code('secret'))));
      }
    },
  );

  testWidgets(
    'switching account, logging out, or closing page during browser wait never applies result to another account or closed screen',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      _usePhoneSize(tester);
      final repoA = _ChatGptRepo();
      final repoB = _ChatGptRepo();
      final webAuth = _FakeWebAuth();
      final browserGate = Completer<String>();
      webAuth.handler = (_, _, _) => browserGate.future;

      var activeRepo = repoA;
      final auth = Auth()
        ..eligibility = const EligibilityStatus(
          status: 'eligible',
          canWrite: true,
          ageBand: '18-plus',
        );
      final sessionController = SessionController(
        auth: auth,
        store: FakeStore()..token = 'a' * 43,
        authenticatedRepository: (_) => activeRepo,
        guestRepository: () async => Repo(),
        reminders: SubscriptionReminders(supported: false),
        webAuth: webAuth,
        appLinkHost: _testApiHost,
        apiBaseUri: _testApiUri,
        httpsCallbackSupported: true,
      );
      addTearDown(sessionController.dispose);
      await sessionController.start();

      await tester.pumpWidget(FutureMintApp(session: sessionController));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('設定'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('AI 助理'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ChatGPT 方案'));
      await tester.pumpAndSettle();

      // Start OAuth while signed in as account-1.
      await tester.tap(find.byKey(const Key('chatgpt-continue')));
      await tester.pump();
      expect(webAuth.calls, hasLength(1));

      // Log out and sign in as account-2 while the browser is still pending.
      await sessionController.logout();
      await tester.pumpAndSettle();
      activeRepo = repoB;
      auth.result = AuthSession(
        token: 'b' * 43,
        account: PublicAccount(
          id: 'account-2',
          email: 'second@example.com',
          profileComplete: true,
          createdAt: DateTime.utc(2026, 7, 14),
        ),
      );
      await sessionController.login(
        email: 'second@example.com',
        password: 'synthetic-password',
      );
      await tester.pumpAndSettle();

      // Browser finally returns for account-1's attempt.
      browserGate.complete(
        'https://$_testApiHost/app/chatgpt?code=${_code('account_1')}',
      );
      await tester.pumpAndSettle();

      expect(repoA.completedCodes, isEmpty);
      expect(repoB.completedCodes, isEmpty);
      expect(sessionController.app!.aiSettings!.uses('chatgpt'), isFalse);
      expect(tester.takeException(), isNull);

      // Leaving the page before browser finishes also cancels cleanly.
      final leaveGate = Completer<String>();
      webAuth.handler = (_, _, _) => leaveGate.future;
      await tester.tap(find.byTooltip('設定'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('AI 助理'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ChatGPT 方案'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('chatgpt-continue')));
      await tester.pump();
      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      leaveGate.complete(
        'https://$_testApiHost/app/chatgpt?code=${_code('left_page')}',
      );
      await tester.pumpAndSettle();

      expect(repoB.completedCodes, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  Future<(AppController, _ChatGptRepo, Completer<String>)> openAndConnect(
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    _usePhoneSize(tester);
    final (controller, repo, webAuth) = await _setup();
    final browser = Completer<String>();
    webAuth.handler = (_, _, _) => browser.future;
    await tester.pumpWidget(FutureMintApp(controller: controller));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('設定'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('AI 助理'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ChatGPT 方案'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chatgpt-continue')));
    await tester.pump();
    expect(webAuth.calls, hasLength(1));
    return (controller, repo, browser);
  }

  final callback = 'https://$_testApiHost/app/chatgpt?code=${_code('valid')}';

  testWidgets('ignores the browser result once the page starts closing', (
    tester,
  ) async {
    final (_, repo, browser) = await openAndConnect(tester);
    await tester.tap(find.byTooltip('返回'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 45));
    // Still animating out, so the page is mounted but no longer on top.
    expect(find.byType(AiChatGptScreen), findsOneWidget);
    browser.complete(callback);
    await tester.pumpAndSettle();
    expect(repo.completedCodes, isEmpty);
    expect(find.byKey(const Key('ai-consent-disclosure')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ignores the browser result while another page covers it', (
    tester,
  ) async {
    final (_, repo, browser) = await openAndConnect(tester);
    GoRouter.of(
      tester.element(find.byType(AiChatGptScreen)),
    ).push('/notifications');
    await tester.pumpAndSettle();
    browser.complete(callback);
    await tester.pumpAndSettle();
    expect(repo.completedCodes, isEmpty);
    expect(find.byKey(const Key('ai-consent-disclosure')), findsNothing);
  });

  testWidgets('waits for the refresh that starts on return from the browser', (
    tester,
  ) async {
    final (controller, repo, browser) = await openAndConnect(tester);
    repo.refreshGate = Completer<void>();
    unawaited(controller.refreshWithFeedback());
    await tester.pump();
    expect(controller.busy, isTrue);
    browser.complete(callback);
    await tester.pump(const Duration(milliseconds: 300));
    expect(repo.completedCodes, isEmpty);
    repo.refreshGate!.complete();
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(repo.completedCodes, [_code('valid')]);
    expect(find.byKey(const Key('ai-consent-disclosure')), findsOneWidget);
  });

  test(
    'stops offering a refused source even if settings cannot reload',
    () async {
      for (final (code, chatgpt) in [
        ('ai_gift_ended', false),
        ('ai_chatgpt_reconnect', true),
      ]) {
        for (final reload in ['network_error', 'unauthorized']) {
          var expired = 0;
          final (controller, repo, _) = await _setup(
            configure: (r) {
              r.gift = {
                'active': true,
                'endsAt': '2027-01-26T20:00:00Z',
                'days': 30,
                'dailyLimit': 30,
              };
              if (chatgpt) {
                r.activeSource = 'own';
                r.activeProvider = 'chatgpt';
                r.chatgptConnected = true;
              }
            },
            consent: AiConsentStatus(
              granted: true,
              policyVersion: chatgpt ? 'own-chatgpt' : 'system-openai',
            ),
            onUnauthorized: () async => expired++,
          );
          expect(controller.isAiEnabled, isTrue);
          repo
            ..coachError = ApiException(
              code: code,
              message: aiErrorMessage(code)!,
              retryable: false,
            )
            ..settingsError = ApiException(
              code: reload,
              message: '合成錯誤',
              retryable: reload == 'network_error',
            );
          expect(
            await controller.askLearningCoach(
              topic: 'general',
              question: '如何記帳',
            ),
            isFalse,
          );
          expect(controller.isAiEnabled, isFalse, reason: '$code $reload');
          expect(controller.aiSettings!.activeGiftEnded, !chatgpt);
          expect(controller.aiSettings!.activeNeedsReconnect, chatgpt);
          expect(expired, reload == 'unauthorized' ? 1 : 0);
          expect(controller.busy, isFalse);
        }
      }
    },
  );

  testWidgets('offers another source when this build cannot reconnect', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final (controller, _, _) = await _setup(
      appLinkHost: '',
      configure: (r) {
        r.activeSource = 'own';
        r.activeProvider = 'chatgpt';
        r.activeProviderName = 'ChatGPT';
        r.available = false;
        r.unavailableReason = 'reconnect';
        r.chatgptNeedsReconnect = true;
      },
    );
    await tester.pumpWidget(FutureMintApp(controller: controller));
    await tester.pumpAndSettle();
    expect(find.text('重新連結'), findsNothing);
    await tester.tap(find.text('選擇其他方式'));
    await tester.pumpAndSettle();
    expect(find.byType(AiAssistantScreen), findsOneWidget);
    expect(find.text('請改選其他方式，手動功能照常使用。'), findsOneWidget);
  });

  testWidgets(
    'gift-ended and reconnect states update AI Assistant and page notices for 18+ and 15-17 without dead AI buttons',
    (tester) async {
      SharedPreferences.setMockInitialValues({});

      // 1. 18+ adult with expired gift: sees '選擇其他方式' -> opens AI Assistant; system AI is unselectable.
      final (adult, _, _) = await _setup(
        configure: (r) {
          r.available = false;
          r.unavailableReason = 'gift-ended';
          r.gift = {
            'active': false,
            'endsAt': '2026-12-01T00:00:00Z',
            'days': 30,
            'dailyLimit': 30,
          };
        },
      );

      await tester.pumpWidget(FutureMintApp(controller: adult));
      await tester.pumpAndSettle();

      expect(find.text('免費 AI 體驗已結束'), findsOneWidget);
      expect(find.text('手動功能照常使用'), findsOneWidget);
      expect(find.text('選擇其他方式'), findsOneWidget);

      await tester.tap(find.text('選擇其他方式'));
      await tester.pumpAndSettle();
      expect(find.byType(AiAssistantScreen), findsOneWidget);
      expect(find.text('免費體驗已結束'), findsOneWidget);
      expect(
        tester.widget<ListTile>(find.widgetWithText(ListTile, '系統預設')).onTap,
        isNull,
      );
      expect(find.widgetWithText(FilledButton, '啟用 AI'), findsNothing);

      // 2. 15-17 minor with expired gift: NO '選擇其他方式' button, ChatGPT & own key locked, no dead AI buttons on any screen.
      final (minor, _, _) = await _setup(
        owner: 'minor-1',
        configure: (r) {
          r.available = false;
          r.unavailableReason = 'gift-ended';
          r.ownReason = 'age-restricted';
          r.gift = {
            'active': false,
            'endsAt': '2026-12-01T00:00:00Z',
            'days': 30,
            'dailyLimit': 30,
          };
        },
      );
      await minor.loadInvestmentLab();
      await minor.rollInvestmentDice();

      for (final screen in const <Widget>[
        CaptureScreen(),
        LearningScreen(),
        FutureSeedScreen(),
        InvestmentLabScreen(),
      ]) {
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: minor,
            child: MaterialApp(home: screen),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('免費 AI 體驗已結束'), findsOneWidget);
        expect(find.text('手動功能照常使用'), findsOneWidget);
        expect(find.text('選擇其他方式'), findsNothing);
        expect(find.byKey(const Key('ai-capture')), findsNothing);
        expect(find.byKey(const Key('ask-learning-coach')), findsNothing);
        expect(find.byKey(const Key('ask-future-seed-coach')), findsNothing);
        expect(find.text('問教練怎麼看'), findsNothing);
      }

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: minor,
          child: const MaterialApp(home: AiAssistantScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('未滿 18 歲僅能使用系統預設'), findsNWidgets(2));
      expect(
        tester
            .widget<ListTile>(find.widgetWithText(ListTile, 'ChatGPT 方案'))
            .onTap,
        isNull,
      );
      expect(
        tester
            .widget<ListTile>(find.widgetWithText(ListTile, '自己的 API 金鑰'))
            .onTap,
        isNull,
      );

      // 3. Active gift subtitle on AI Assistant shows Taipei end date and dailyLimit.
      final (gifted, _, _) = await _setup(
        owner: 'gifted-1',
        configure: (r) {
          r.gift = {
            'active': true,
            'endsAt': '2027-01-26T20:00:00Z',
            'days': 30,
            'dailyLimit': 30,
          };
        },
      );
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: gifted,
          child: const MaterialApp(home: AiAssistantScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('免費使用到 1 月 27 日，每天最多 30 次'), findsOneWidget);

      // 4. Reconnect state prompts to reconnect on pages and AI Assistant.
      final (reconnectUser, _, _) = await _setup(
        owner: 'reconnect-1',
        configure: (r) {
          r.activeSource = 'own';
          r.activeProvider = 'chatgpt';
          r.activeProviderName = 'ChatGPT';
          r.available = false;
          r.unavailableReason = 'reconnect';
          r.chatgptConnected = true;
          r.chatgptNeedsReconnect = true;
        },
      );
      await tester.pumpWidget(FutureMintApp(controller: reconnectUser));
      await tester.pumpAndSettle();
      expect(find.text('ChatGPT 需要重新連結'), findsOneWidget);
      expect(find.text('重新連結'), findsOneWidget);
      await tester.tap(find.text('重新連結'));
      await tester.pumpAndSettle();
      expect(find.byType(AiChatGptScreen), findsOneWidget);
      expect(find.byKey(const Key('chatgpt-reconnect-notice')), findsOneWidget);
    },
  );

  for (final size in const [Size(320, 640), Size(1280, 900)]) {
    for (final scale in const [1.0, 2.0]) {
      for (final themeMode in const [ThemeMode.light, ThemeMode.dark]) {
        testWidgets(
          'AI Assistant and ChatGPT screens have no overflow and meet accessibility guidelines '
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

              final (controller, _, _) = await _setup(
                configure: (r) {
                  r.gift = {
                    'active': true,
                    'endsAt': '2027-01-26T20:00:00Z',
                    'days': 30,
                    'dailyLimit': 30,
                  };
                  r.chatgptConnected = true;
                },
              );
              controller.setThemeMode(themeMode);

              for (final view in const <Widget>[
                AiAssistantScreen(),
                AiChatGptScreen(),
              ]) {
                await tester.pumpWidget(
                  ChangeNotifierProvider.value(
                    value: controller,
                    child: MaterialApp(
                      theme: FutureMintTheme.light(),
                      darkTheme: FutureMintTheme.dark(),
                      themeMode: themeMode,
                      home: view,
                    ),
                  ),
                );
                await tester.pumpAndSettle();
                expect(tester.takeException(), isNull);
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
              }
            } finally {
              semantics.dispose();
            }
          },
        );
      }
    }
  }
}
