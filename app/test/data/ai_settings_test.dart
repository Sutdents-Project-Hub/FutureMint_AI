import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremint_app/core/ai_settings.dart';
import 'package:futuremint_app/data/api_repository.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

JsonMap settings({
  bool own = false,
  String model = 'small',
  String? reason,
  bool saved = false,
}) {
  final source = own ? 'own' : 'system';
  final policy = {
    'dataRecipients': ['recipient $source'],
    'dataTerms': 'terms $source',
    'policyVersion': '$source-$model',
    'reviewed': true,
  };
  return {
    'source': source,
    'active': {
      'source': source,
      'provider': own ? 'anthropic' : 'openai',
      'providerName': own ? 'Anthropic' : 'OpenAI',
      'model': model,
      'available': true,
      'policy': policy,
    },
    'system': {
      'provider': 'openai',
      'providerName': 'OpenAI',
      'model': 'small',
      'available': true,
    },
    'own': {
      'reason': reason,
      'allowed': reason == null,
      'providers': [
        for (final (id, name, product) in [
          ('openai', 'OpenAI', 'GPT'),
          ('anthropic', 'Anthropic', 'Claude'),
          ('gemini', 'Google', 'Gemini'),
          ('xai', 'xAI', 'Grok'),
        ])
          {
            'id': id,
            'name': name,
            'product': product,
            'enabled': true,
            'keyUrl': 'https://example.com/keys',
            'notice': 'synthetic notice',
            'policy': policy,
            'credential': (own || saved) && id == 'anthropic'
                ? {'lastFour': 'a1B2', 'model': model}
                : null,
            'models': [
              for (final m in ['small', 'large'])
                {
                  'id': m,
                  'name': m,
                  'description': 'synthetic description',
                  'recommended': m == 'small',
                },
            ],
          },
      ],
    },
  };
}

ApiRepository api(Future<http.Response> Function(http.Request) handler) =>
    ApiRepository(
      baseUri: Uri.parse('https://example.com/api/'),
      accessToken: 'synthetic',
      client: MockClient(handler),
    );
http.Response response(JsonMap data) =>
    http.Response.bytes(utf8.encode(jsonEncode({'data': data})), 200);

void main() {
  test(
    'all settings requests use Bearer authentication, correct body and method',
    () async {
      final calls = <Object>[];
      final r = api((req) async {
        expect(req.headers['authorization'], 'Bearer synthetic');
        calls.add([
          req.method,
          req.url.path,
          if (req.body.isNotEmpty) jsonDecode(req.body),
        ]);
        return response(settings());
      });
      expect((await r.getAiSettings())!.providers.map((e) => e.label), [
        'OpenAI',
        'Claude',
        'Gemini',
        'Grok',
      ]);
      await r.saveCredential(
        'anthropic',
        'small',
        apiKey: '  abcdefghijklmnop  ',
      );
      await r.saveCredential('anthropic', 'large');
      await r.testCredential('anthropic');
      await r.selectAiSource('anthropic');
      await r.selectAiSource(null);
      await r.removeCredential('anthropic');
      expect(calls, [
        ['GET', '/api/ai/settings'],
        [
          'PUT',
          '/api/ai/credentials/anthropic',
          {'apiKey': 'abcdefghijklmnop', 'model': 'small'},
        ],
        [
          'PUT',
          '/api/ai/credentials/anthropic',
          {'model': 'large'},
        ],
        ['POST', '/api/ai/credentials/anthropic/test'],
        [
          'PUT',
          '/api/ai/settings/source',
          {'source': 'own', 'provider': 'anthropic'},
        ],
        [
          'PUT',
          '/api/ai/settings/source',
          {'source': 'system'},
        ],
        ['DELETE', '/api/ai/credentials/anthropic'],
      ]);
    },
  );
  test('only legacy GET 404 falls back to system', () async {
    final r = api((_) async => http.Response('Not Found', 404));
    expect(await r.getAiSettings(), isNull);
    await expectLater(
      r.removeCredential('gemini'),
      throwsA(isA<ApiException>()),
    );
  });
  test('key boundaries and allowed characters', () {
    for (final value in [
      'a' * 15,
      'a' * 513,
      'a' * 20 + '!',
      'a' * 20 + ' 中',
    ]) {
      expect(validAiKey(value), isFalse);
    }
    for (final value in ['a' * 16, 'a' * 512, '  aZ0123456789._~+/=-  ']) {
      expect(validAiKey(value), isTrue);
    }
  });
  for (final (code, status, retry) in [
    ('ai_own_key_not_allowed', 403, false),
    ('ai_own_key_unavailable', 503, false),
    ('ai_key_invalid', 422, false),
    ('ai_model_unavailable', 422, false),
    ('ai_key_quota', 402, false),
    ('ai_provider_unreachable', 503, true),
    ('ai_key_missing', 409, false),
    ('ai_not_configured', 503, false),
    ('ai_gift_ended', 403, false),
    ('ai_chatgpt_unavailable', 503, false),
    ('ai_chatgpt_connect_failed', 422, false),
    ('ai_chatgpt_connect_expired', 409, false),
    ('ai_chatgpt_not_eligible', 403, false),
    ('ai_chatgpt_limit', 429, false),
    ('ai_chatgpt_reconnect', 409, false),
    ('rate_limited', 429, true),
    ('ai_invalid_output', 503, true),
  ]) {
    test('$code uses local copy and never reflects the request', () async {
      final r = api(
        (req) async => http.Response(
          jsonEncode({
            'code': code,
            'message': req.body,
            'fieldErrors': {'apiKey': req.body},
            'retryable': retry,
          }),
          status,
        ),
      );
      await expectLater(
        r.saveCredential('openai', 'small', apiKey: 'abcdefghijklmnop'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', code)
              .having((e) => e.retryable, 'retryable', retry)
              .having(
                (e) => e.message,
                'message',
                allOf(
                  isNot(contains('abcdefghijklmnop')),
                  contains('請'),
                  equals(aiErrorMessage(code)),
                ),
              ),
        ),
      );
    });
  }

  test(
    'a rejected question keeps the safety guidance from the server',
    () async {
      const guidance = '涉及人身安全時，請立即向可信任的成年人或當地緊急服務求助。';
      final r = api(
        (_) async => http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'code': 'ai_scope_rejected',
              'message': guidance,
              'retryable': false,
            }),
          ),
          422,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );
      await expectLater(
        r.askCoach(topic: 'general', question: '合成提問'),
        throwsA(
          isA<ApiException>().having((e) => e.message, 'message', guidance),
        ),
      );
    },
  );

  test('rate limits outside AI settings keep their own message', () async {
    final r = api(
      (_) async => http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'code': 'rate_limited',
            'message': '請求過於頻繁，請稍後再試。',
            'retryable': true,
          }),
        ),
        429,
        headers: {'content-type': 'application/json; charset=utf-8'},
      ),
    );
    await expectLater(
      r.listMoneyEvents(),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          '請求過於頻繁，請稍後再試。',
        ),
      ),
    );
  });

  test(
    'legacy settings without gift, unavailableReason or chatgpt parse cleanly',
    () {
      final parsed = AiSettings.fromJson(settings());
      expect(parsed.gift, isNull);
      expect(parsed.unavailableReason, isNull);
      expect(parsed.chatgpt, isNull);
      expect(parsed.systemGiftEnded, isFalse);
      expect(parsed.activeGiftEnded, isFalse);
      expect(parsed.activeNeedsReconnect, isFalse);
    },
  );

  test(
    'ChatGPT endpoints and new settings fields match shared API contract',
    () async {
      final calls = <Object>[];
      final payload = {
        ...settings(),
        'gift': {
          'active': true,
          'endsAt': '2027-01-26T20:00:00Z',
          'days': 30,
          'dailyLimit': 30,
        },
        'active': {
          ...(settings()['active'] as JsonMap),
          'source': 'own',
          'provider': 'chatgpt',
          'providerName': 'ChatGPT',
          'model': 'gpt-5',
          'unavailableReason': null,
        },
        'own': {
          ...(settings()['own'] as JsonMap),
          'chatgpt': {
            'enabled': true,
            'connected': true,
            'needsReconnect': false,
            'model': 'gpt-5',
            'modelName': 'GPT-5',
            'connectedAt': '2026-12-28T10:00:00Z',
            'policy': {
              'policyVersion': 'chatgpt-v1',
              'dataRecipients': ['OpenAI'],
              'dataTerms': '使用你的 ChatGPT 方案處理請求。',
              'reviewed': true,
            },
          },
        },
      };
      final r = api((req) async {
        expect(req.headers['authorization'], 'Bearer synthetic');
        calls.add([
          req.method,
          req.url.path,
          if (req.body.isNotEmpty) jsonDecode(req.body),
        ]);
        if (req.url.path == '/api/ai/chatgpt/authorize') {
          return response({
            'authorizationUrl':
                'https://auth.openai.com/oauth/authorize?state=1',
            'returnUrl': 'https://example.com/app/chatgpt',
            'expiresAt': '2026-12-28T12:00:00Z',
          });
        }
        return response(payload);
      });

      final loaded = (await r.getAiSettings())!;
      expect(loaded.gift!.active, isTrue);
      expect(loaded.gift!.days, 30);
      expect(loaded.gift!.dailyLimit, 30);
      expect(loaded.uses('chatgpt'), isTrue);
      expect(loaded.providerName, 'ChatGPT');
      expect(loaded.modelName, 'GPT-5');
      expect(loaded.providers.map((p) => p.id), isNot(contains('chatgpt')));
      expect(loaded.chatgpt!.enabled, isTrue);
      expect(loaded.chatgpt!.connected, isTrue);
      expect(loaded.chatgpt!.policy.aiPolicyVersion, 'chatgpt-v1');

      final auth = await r.authorizeChatGpt();
      expect(auth.returnUrl, 'https://example.com/app/chatgpt');
      expect(auth.authorizationUrl, startsWith('https://auth.openai.com'));
      await r.completeChatGpt('one_time_code_123');
      await r.selectAiSource('chatgpt');
      await r.disconnectChatGpt();

      expect(calls, [
        ['GET', '/api/ai/settings'],
        ['POST', '/api/ai/chatgpt/authorize', <String, dynamic>{}],
        [
          'POST',
          '/api/ai/chatgpt/complete',
          {'code': 'one_time_code_123'},
        ],
        [
          'PUT',
          '/api/ai/settings/source',
          {'source': 'own', 'provider': 'chatgpt'},
        ],
        ['DELETE', '/api/ai/chatgpt'],
      ]);
      expect(aiErrorMessage('ai_chatgpt_limit'), contains('ChatGPT'));
      expect(aiErrorMessage('ai_chatgpt_limit'), contains('用量'));
    },
  );
}
