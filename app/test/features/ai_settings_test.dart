import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremint_app/auth/auth_models.dart';
import 'package:futuremint_app/auth/service_policy.dart';
import 'package:futuremint_app/core/ai_settings.dart';
import 'package:futuremint_app/core/models.dart';
import 'package:futuremint_app/data/api_repository.dart';
import 'package:futuremint_app/features/settings/ai_assistant_screen.dart';
import 'package:futuremint_app/state/app_controller.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/ai_settings_test.dart' show settings, api, response;
import '../launch_client_test.dart' show Auth, Repo, controller, MemoryIntents;

class _Repo extends Repo implements AiSettingsRepository {
  bool own = false;
  String model = 'small';
  @override
  Future<AiSettings> getAiSettings() async =>
      AiSettings.fromJson(settings(own: own, model: model, saved: true));
  @override
  Future<AiSettings> selectAiSource(String? provider) async {
    own = provider != null;
    return getAiSettings();
  }

  @override
  Future<AiSettings> saveCredential(
    String provider,
    String model, {
    String? apiKey,
  }) async {
    this.model = model;
    return getAiSettings();
  }

  @override
  Future<AiSettings> removeCredential(String provider) => selectAiSource(null);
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
  Future<AiSettings> disconnectChatGpt() => selectAiSource(null);
}

class _FailingRepo extends _Repo {
  _FailingRepo(this.error);
  final ApiException error;
  bool offline = false;

  @override
  Future<AiSettings> getAiSettings() async =>
      offline ? throw error : super.getAiSettings();

  @override
  Future<AiSettings> saveCredential(
    String provider,
    String model, {
    String? apiKey,
  }) async => throw error;
}

Widget page(AppController c, Widget view) => ChangeNotifierProvider.value(
  value: c,
  child: MaterialApp(home: view),
);
void main() {
  testWidgets(
    'source and model changes require active policy consent; refusal keeps manual features',
    (tester) async {
      final a = Auth()
        ..eligibility = const EligibilityStatus(
          status: 'eligible',
          canWrite: true,
          ageBand: '18-plus',
        )
        ..consent = const AiConsentStatus(
          granted: true,
          policyVersion: 'system-small',
        );
      final session = controller(a, _Repo());
      addTearDown(session.dispose);
      await session.start();
      final c = session.app!;
      expect(c.isAiEnabled, isTrue);
      await tester.pumpWidget(
        page(c, const AiProviderScreen(provider: 'anthropic')),
      );
      Future<void> tap(String text) async {
        final f = find.text(text);
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tap('設為使用中');
      expect(find.text('terms own'), findsOneWidget);
      expect(c.isAiEnabled, isFalse);
      await tap('同意並啟用');
      expect(a.version, 'own-small');
      expect(c.isAiEnabled, isTrue);
      await tap('large');
      await tap('驗證並儲存');
      expect(c.isAiEnabled, isFalse);
      expect(c.activePolicy!.aiPolicyVersion, 'own-large');
      await tap('暫不啟用');
      expect(c.canWrite, isTrue);
      expect(c.isAiEnabled, isFalse);
      await tap('移除金鑰');
      await tap('取消');
      expect(c.aiSettings!.source, 'own');
      await tap('移除金鑰');
      await tap('確認移除');
      expect(find.text('terms system'), findsOneWidget);
      expect(c.aiSettings!.source, 'system');
    },
  );
  testWidgets(
    'key clears before response, does not enter storage, and field errors are local',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final pending = Completer<http.Response>();
      final store = MemoryIntents();
      final c = AppController(
        mode: AppMode.authenticated,
        repository: api((_) => pending.future),
        intentOwner: 'test',
        intentStore: store,
      )..aiSettings = AiSettings.fromJson(settings());
      await tester.pumpWidget(
        page(c, const AiProviderScreen(provider: 'anthropic')),
      );
      final field = find.byKey(const Key('ai-key'));
      final tf = tester.widget<TextField>(field);
      expect(tf.obscureText, isTrue);
      expect(tf.enableIMEPersonalizedLearning, isFalse);
      expect(tf.autocorrect, isFalse);
      expect(tf.enableSuggestions, isFalse);
      expect(tf.autofillHints, isNull);
      await tester.enterText(field, 'abcdefghijklmnop');
      await tester.tap(find.text('驗證並儲存'));
      await tester.pump();
      expect(tf.controller!.text, isEmpty);
      expect(c.busy, isTrue);
      pending.complete(
        http.Response(
          '{"code":"ai_key_invalid","message":"abcdefghijklmnop"}',
          422,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('abcdefghijklmnop'), findsNothing);
      expect(
        tester.widget<TextField>(field).decoration!.errorText,
        aiErrorMessage('ai_key_invalid'),
      );
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
      expect(store.values, isEmpty);
    },
  );
  for (final (reason, label) in [
    ('age-restricted', '未滿 18 歲僅能使用系統預設'),
    ('declaration-required', '請先完成年齡聲明'),
    ('not-configured', '服務尚未開放'),
  ]) {
    testWidgets('locked provider $reason is visible but cannot be selected', (
      tester,
    ) async {
      final c = AppController(
        mode: AppMode.authenticated,
        repository: api((_) async => response(settings(reason: reason))),
      );
      await c.loadAiSettings();
      await tester.pumpWidget(page(c, const AiAssistantScreen()));
      expect(find.text(label), findsOneWidget);
      expect(
        tester
            .widget<ListTile>(find.widgetWithText(ListTile, '自己的 API 金鑰'))
            .onTap,
        isNull,
      );
    });
  }
  testWidgets('legacy backend hides own keys and guest never loads settings', (
    tester,
  ) async {
    var count = 0;
    for (final mode in [AppMode.authenticated, AppMode.guest]) {
      final c = AppController(
        mode: mode,
        repository: api((_) async {
          count++;
          return http.Response('', 404);
        }),
      );
      await c.loadAiSettings();
      await tester.pumpWidget(page(c, const AiAssistantScreen()));
      expect(find.text('系統預設（推薦）'), findsOneWidget);
      if (mode == AppMode.guest) {
        expect(find.text('登入後可設定'), findsWidgets);
      } else {
        expect(find.text('自己的 API 金鑰'), findsNothing);
      }
    }
    expect(count, 1);
  });

  Future<(Auth, AppController)> signedIn(_Repo repo) async {
    final a = Auth()
      ..eligibility = const EligibilityStatus(
        status: 'eligible',
        canWrite: true,
        ageBand: '18-plus',
      )
      ..consent = const AiConsentStatus(
        granted: true,
        policyVersion: 'system-small',
      );
    final session = controller(a, repo);
    addTearDown(session.dispose);
    await session.start();
    return (a, session.app!);
  }

  for (final code in ['ai_provider_unreachable', 'rate_limited']) {
    test('$code on a new key leaves the AI in use running', () async {
      final repo = _FailingRepo(
        ApiException(code: code, message: '合成錯誤', retryable: true),
      );
      final (_, c) = await signedIn(repo);
      expect(c.isAiEnabled, isTrue);
      final saved = await c.updateAiSettings(
        (r) => r.saveCredential('gemini', 'small', apiKey: 'a' * 20),
      );
      expect(saved, isFalse);
      expect(c.errorMessage, '合成錯誤');
      expect(c.aiSettingsFailed, isFalse);
      expect(c.isAiEnabled, isTrue);
    });
  }

  test('a lost answer re-reads the settings and consent', () async {
    final repo = _FailingRepo(
      const ApiException(
        code: 'request_timeout',
        message: '連線逾時',
        retryable: true,
      ),
    );
    final (_, c) = await signedIn(repo);
    Future<bool> save() => c.updateAiSettings(
      (r) => r.saveCredential('gemini', 'small', apiKey: 'a' * 20),
    );
    // The server answers the re-read: nothing changed, so AI stays on.
    expect(await save(), isFalse);
    expect(c.isAiEnabled, isTrue);

    // It switched after all: the old consent no longer applies.
    repo.own = true;
    expect(await save(), isFalse);
    expect(c.aiSettings!.source, 'own');
    expect(c.isAiEnabled, isFalse);

    // Still offline: fail closed, then reload restores the granted consent.
    repo
      ..own = false
      ..offline = true;
    expect(await save(), isFalse);
    expect(c.aiSettingsFailed, isTrue);
    expect(c.isAiEnabled, isFalse);
    repo.offline = false;
    expect(await c.retryAiSettings(), isTrue);
    expect(c.aiSettingsFailed, isFalse);
    expect(c.isAiEnabled, isTrue);
  });

  testWidgets('the provider page offers a reload after a failed load', (
    tester,
  ) async {
    final (_, c) = await signedIn(_Repo());
    c.aiSettingsFailed = true;
    await tester.pumpWidget(
      page(c, const AiProviderScreen(provider: 'anthropic')),
    );
    await tester.tap(find.text('重新載入'));
    await tester.pumpAndSettle();
    expect(find.text('1  建立金鑰'), findsOneWidget);
  });

  testWidgets('a restricted account can still delete its stored key', (
    tester,
  ) async {
    var stored = true;
    final requests = <String>[];
    JsonMap body() {
      final json = settings(reason: 'age-restricted');
      ((json['own'] as JsonMap)['providers'] as List)
              .cast<JsonMap>()[1]['stored'] =
          stored;
      return json;
    }

    final c = AppController(
      mode: AppMode.authenticated,
      repository: api((request) async {
        requests.add('${request.method} ${request.url.path}');
        stored = false;
        return response(body());
      }),
    )..aiSettings = AiSettings.fromJson(body());
    await tester.pumpWidget(page(c, const AiAssistantScreen()));
    await tester.ensureVisible(find.text('先前存的金鑰'));
    expect(find.text('Claude'), findsOneWidget);
    await tester.tap(find.text('移除'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('確認移除'));
    await tester.pumpAndSettle();
    expect(requests.single, startsWith('DELETE '));
    expect(requests.single, endsWith('ai/credentials/anthropic'));
    expect(find.text('先前存的金鑰'), findsNothing);
  });

  testWidgets('a key the server can no longer read can be removed', (
    tester,
  ) async {
    final json = settings();
    final claude = ((json['own'] as JsonMap)['providers'] as List)
        .cast<JsonMap>()
        .firstWhere((p) => p['id'] == 'anthropic');
    claude
      ..['stored'] = true
      ..['credential'] = null;
    final requests = <String>[];
    final c = AppController(
      mode: AppMode.authenticated,
      repository: api((request) async {
        requests.add('${request.method} ${request.url.path}');
        claude['stored'] = false;
        return response(json);
      }),
    )..aiSettings = AiSettings.fromJson(json);
    await tester.pumpWidget(
      page(c, const AiProviderScreen(provider: 'anthropic')),
    );
    await tester.pumpAndSettle();
    expect(find.text('先前存的金鑰已無法使用，請重新輸入或移除。'), findsOneWidget);
    expect(find.text('重新驗證'), findsNothing);
    await tester.ensureVisible(find.text('移除金鑰'));
    await tester.tap(find.text('移除金鑰'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('確認移除'));
    await tester.pumpAndSettle();
    expect(requests.single, startsWith('DELETE '));
    expect(find.text('移除金鑰'), findsNothing);
  });

  testWidgets('an unreadable key of a disabled provider can be found', (
    tester,
  ) async {
    final json = settings();
    ((json['own'] as JsonMap)['providers'] as List).cast<JsonMap>().firstWhere(
        (p) => p['id'] == 'gemini',
      )
      ..['enabled'] = false
      ..['stored'] = true
      ..['credential'] = null;
    final c = AppController(
      mode: AppMode.authenticated,
      repository: api((_) async => response(json)),
    )..aiSettings = AiSettings.fromJson(json);
    await tester.pumpWidget(page(c, const AiAssistantScreen()));
    await tester.tap(find.text('自己的 API 金鑰'));
    await tester.pumpAndSettle();
    expect(find.text('Gemini'), findsOneWidget);
    expect(find.text('服務尚未開放，可移除金鑰'), findsOneWidget);
  });

  testWidgets('disabled providers without a key are not offered', (
    tester,
  ) async {
    final json = settings();
    for (final p in ((json['own'] as JsonMap)['providers'] as List)) {
      if ((p as JsonMap)['id'] == 'gemini') p['enabled'] = false;
    }
    final c = AppController(
      mode: AppMode.authenticated,
      repository: api((_) async => response(json)),
    )..aiSettings = AiSettings.fromJson(json);
    await tester.pumpWidget(page(c, const AiAssistantScreen()));
    await tester.tap(find.text('自己的 API 金鑰'));
    await tester.pumpAndSettle();
    expect(find.text('Claude'), findsOneWidget);
    expect(find.text('Gemini'), findsNothing);
  });
}
