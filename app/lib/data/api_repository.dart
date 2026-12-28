import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/future_mint_repository.dart';
import '../core/models.dart';
import '../core/ai_settings.dart';
import '../core/launch_models.dart';

class ApiException implements Exception {
  const ApiException({
    required this.code,
    required this.message,
    required this.retryable,
  });

  final String code;
  final String message;
  final bool retryable;

  @override
  String toString() => message;
}

class ApiRepository
    implements
        FutureMintRepository,
        AiSettingsRepository,
        LaunchRepository,
        ControlledEducationRepository {
  ApiRepository({
    required this.baseUri,
    this.accessToken,
    http.Client? client,
    this.requestTimeout = const Duration(seconds: 12),
  }) : _client = client ?? http.Client();

  final Uri baseUri;
  final String? accessToken;
  final http.Client _client;
  final Duration requestTimeout;

  String _apiDateTime(DateTime value) {
    if (value.isUtc) return value.toIso8601String();
    final minutes = value.timeZoneOffset.inMinutes;
    final sign = minutes < 0 ? '-' : '+';
    final absolute = minutes.abs();
    final hoursText = (absolute ~/ 60).toString().padLeft(2, '0');
    final minutesText = (absolute % 60).toString().padLeft(2, '0');
    return '${value.toIso8601String()}$sign$hoursText:$minutesText';
  }

  Uri _uri(String path) {
    final prefix = baseUri.path.endsWith('/')
        ? baseUri.path
        : '${baseUri.path}/';
    return baseUri.replace(
      path:
          '$prefix${Uri.parse(path).path.startsWith('/') ? Uri.parse(path).path.substring(1) : Uri.parse(path).path}',
      query: Uri.parse(path).query.isEmpty ? null : Uri.parse(path).query,
      fragment: null,
    );
  }

  Future<dynamic> _send(String method, String path, {Object? body}) async {
    late http.Response response;
    try {
      final headers = <String, String>{
        if (body != null) 'content-type': 'application/json',
        if (accessToken != null) 'authorization': 'Bearer $accessToken',
      };
      final encoded = body == null ? null : jsonEncode(body);
      final request = switch (method) {
        'GET' => _client.get(_uri(path), headers: headers),
        'PUT' => _client.put(_uri(path), headers: headers, body: encoded),
        'PATCH' => _client.patch(_uri(path), headers: headers, body: encoded),
        'DELETE' => _client.delete(_uri(path), headers: headers),
        _ => _client.post(_uri(path), headers: headers, body: encoded),
      };
      final ai =
          path == 'captures/parse' ||
          path == 'coach/chat' ||
          path.startsWith('ai/credentials/') ||
          path.startsWith('ai/chatgpt') ||
          path == 'lessons/generate' ||
          path == 'learning-plan';
      response = await request.timeout(
        ai && requestTimeout == const Duration(seconds: 12)
            ? const Duration(seconds: 20)
            : requestTimeout,
      );
    } on TimeoutException {
      throw const ApiException(
        code: 'request_timeout',
        message: '連線逾時，請檢查網路後再試一次。',
        retryable: true,
      );
    } on http.ClientException {
      throw const ApiException(
        code: 'network_error',
        message: '目前無法連上服務，請檢查網路後再試。',
        retryable: true,
      );
    }

    if (path == 'ai/settings' && response.statusCode == 404) return null;
    Map<String, dynamic> decoded;
    try {
      decoded = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw _invalidResponse;
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final code = decoded['code'] as String? ?? 'request_failed';
      final settings = path.startsWith('ai/');
      throw ApiException(
        code: response.statusCode == 401 ? 'unauthorized' : code,
        message: response.statusCode == 401
            ? '登入已過期，請重新登入。'
            : settings
            ? aiErrorMessage(code) ?? '無法更新 AI 設定，請稍後再試。'
            : (code.startsWith('ai_chatgpt_') || code == 'ai_gift_ended')
            ? aiErrorMessage(code) ??
                  decoded['message'] as String? ??
                  '目前無法完成請求。'
            : decoded['message'] as String? ?? '目前無法完成請求。',
        retryable: decoded['retryable'] as bool? ?? response.statusCode >= 500,
      );
    }
    return decoded['data'];
  }

  static const _invalidResponse = ApiException(
    code: 'invalid_response',
    message: '服務回覆格式異常，請稍後再試。',
    retryable: true,
  );

  /// Sends a request and reads its answer. An answer that cannot be read is
  /// reported as such: the server may have applied the request already, so it
  /// must never look like an input the device refused to send.
  Future<T> _typed<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on ApiException {
      rethrow;
    } catch (_) {
      throw _invalidResponse;
    }
  }

  @override
  Future<AiSettings?> getAiSettings() => _typed(() async {
    final data = await _send('GET', 'ai/settings');
    return data == null ? null : AiSettings.fromJson(data as JsonMap);
  });

  String _credentialPath(String id) {
    if (!aiProviderIds.contains(id)) throw const FormatException('請選擇支援的供應商。');
    return 'ai/credentials/$id';
  }

  @override
  Future<AiSettings> selectAiSource(String? provider) => _typed(
    () async => AiSettings.fromJson(
      await _send(
            'PUT',
            'ai/settings/source',
            body: {
              'source': provider == null ? 'system' : 'own',
              'provider': ?provider,
            },
          )
          as JsonMap,
    ),
  );
  @override
  Future<AiSettings> saveCredential(
    String provider,
    String model, {
    String? apiKey,
  }) async {
    if (apiKey != null && !validAiKey(apiKey)) {
      throw const FormatException('請檢查金鑰格式。');
    }
    return await _typed(
      () async => AiSettings.fromJson(
        await _send(
              'PUT',
              _credentialPath(provider),
              body: {
                if (apiKey != null) 'apiKey': apiKey.trim(),
                'model': model,
              },
            )
            as JsonMap,
      ),
    );
  }

  @override
  Future<AiSettings> testCredential(String provider) => _typed(
    () async => AiSettings.fromJson(
      await _send('POST', '${_credentialPath(provider)}/test') as JsonMap,
    ),
  );
  @override
  Future<AiSettings> removeCredential(String provider) => _typed(
    () async => AiSettings.fromJson(
      await _send('DELETE', _credentialPath(provider)) as JsonMap,
    ),
  );

  @override
  Future<AiChatGptAuthorization> authorizeChatGpt() => _typed(
    () async => AiChatGptAuthorization.fromJson(
      await _send('POST', 'ai/chatgpt/authorize', body: const {}) as JsonMap,
    ),
  );

  @override
  Future<AiSettings> completeChatGpt(String code) => _typed(
    () async => AiSettings.fromJson(
      await _send('POST', 'ai/chatgpt/complete', body: {'code': code})
          as JsonMap,
    ),
  );

  @override
  Future<AiSettings> disconnectChatGpt() => _typed(
    () async =>
        AiSettings.fromJson(await _send('DELETE', 'ai/chatgpt') as JsonMap),
  );

  @override
  Future<UserProfile> getProfile() => _typed(
    () async => UserProfile.fromJson(
      await _send('GET', 'profile') as Map<String, dynamic>,
    ),
  );

  @override
  Future<UserProfile> updateProfile(UserProfile profile) => _typed(
    () async => UserProfile.fromJson(
      await _send('PUT', 'profile', body: profile.toJson())
          as Map<String, dynamic>,
    ),
  );

  @override
  Future<List<MoneyEvent>> listMoneyEvents() => _typed(
    () async => (await _send('GET', 'money-events') as List<dynamic>)
        .map((item) => MoneyEvent.fromJson(item as Map<String, dynamic>))
        .toList(),
  );

  @override
  Future<DashboardSummary> getDashboard() => _typed(
    () async => DashboardSummary.fromJson(
      await _send('GET', 'dashboard') as Map<String, dynamic>,
    ),
  );

  @override
  Future<FinancialInsights> getInsights() => _typed(
    () async => FinancialInsights.fromJson(
      await _send('GET', 'insights') as Map<String, dynamic>,
    ),
  );

  @override
  Future<CaptureResult> parseCapture(
    String text, {
    required DateTime referenceTime,
  }) async {
    final json =
        await _send(
              'POST',
              'captures/parse',
              body: {
                'text': text,
                'locale': 'zh-TW',
                'referenceTime': _apiDateTime(referenceTime),
              },
            )
            as Map<String, dynamic>;
    return CaptureResult(
      drafts: (json['drafts'] as List<dynamic>)
          .map((item) => CaptureDraft.fromJson(item as Map<String, dynamic>))
          .toList(),
      clarificationQuestion: json['clarificationQuestion'] as String?,
      rejectedReason: json['rejectedReason'] as String?,
    );
  }

  @override
  Future<MoneyEvent> saveDraft(
    CaptureDraft draft, {
    required String idempotencyKey,
  }) async {
    final amount = draft.amountMinor;
    if (amount == null || amount <= 0) {
      throw const FormatException('請先補上正確金額。');
    }
    return await _typed(
      () async => MoneyEvent.fromJson(
        await _send(
              'POST',
              'money-events',
              body: {
                'type': draft.type.name,
                'amountMinor': amount,
                'currency': 'TWD',
                'category': draft.category.name,
                if (draft.merchant != null) 'merchant': draft.merchant,
                'occurredAt': _apiDateTime(draft.occurredAt),
                if (draft.recurrence != null)
                  'recurrence': {
                    'billingCycle': draft.recurrence!.billingCycle.name,
                    if (draft.recurrence!.nextBillingAt != null)
                      'nextBillingAt': _apiDateTime(
                        draft.recurrence!.nextBillingAt!,
                      ),
                  },
                if (draft.split != null) 'split': draft.split!.toJson(),
                if (draft.spendingIntent != null)
                  'spendingIntent': draft.spendingIntent!.name,
                if (draft.intentReason != null)
                  'intentReason': draft.intentReason,
                if (draft.source == CaptureSource.manual) 'source': 'manual',
                'confirmed': true,
                'idempotencyKey': idempotencyKey,
              },
            )
            as Map<String, dynamic>,
      ),
    );
  }

  Map<String, dynamic> _moneyEventPayload(CaptureDraft draft) {
    final amount = draft.amountMinor;
    if (amount == null || amount <= 0) {
      throw const FormatException('請先補上正確金額。');
    }
    return {
      'type': draft.type.name,
      'amountMinor': amount,
      'currency': 'TWD',
      'category': draft.category.name,
      if (draft.merchant != null) 'merchant': draft.merchant,
      'occurredAt': _apiDateTime(draft.occurredAt),
      if (draft.recurrence != null)
        'recurrence': {
          'billingCycle': draft.recurrence!.billingCycle.name,
          if (draft.recurrence!.nextBillingAt != null)
            'nextBillingAt': _apiDateTime(draft.recurrence!.nextBillingAt!),
        },
      if (draft.split != null) 'split': draft.split!.toJson(),
      if (draft.spendingIntent != null)
        'spendingIntent': draft.spendingIntent!.name,
      if (draft.intentReason != null) 'intentReason': draft.intentReason,
      if (draft.source == CaptureSource.manual) 'source': 'manual',
      'confirmed': true,
      if (draft.subscriptionId != null) 'subscriptionId': draft.subscriptionId,
    };
  }

  @override
  Future<MoneyEvent> updateMoneyEvent(
    String eventId,
    CaptureDraft draft,
  ) async {
    final body = _moneyEventPayload(draft);
    return _typed(
      () async => MoneyEvent.fromJson(
        await _send('PUT', 'money-events/$eventId', body: body)
            as Map<String, dynamic>,
      ),
    );
  }

  @override
  Future<void> deleteMoneyEvent(String eventId) async {
    await _send('DELETE', 'money-events/$eventId');
  }

  @override
  Future<Lesson> getControlledLesson() async {
    final catalog =
        await _send('GET', 'education/catalog') as Map<String, dynamic>;
    final items = catalog['items'] as List<dynamic>;
    if (items.isEmpty) throw const FormatException('教材暫時無法載入，請稍後再試。');
    return Lesson.fromJson(items.first as Map<String, dynamic>);
  }

  @override
  Future<Lesson> generateLesson() async {
    try {
      return await _typed(
        () async => Lesson.fromJson(
          await _send('GET', 'lessons/current') as Map<String, dynamic>,
        ),
      );
    } on ApiException catch (error) {
      if (error.code != 'lesson_not_found') rethrow;
      return await _typed(
        () async => Lesson.fromJson(
          await _send('POST', 'lessons/generate', body: const {})
              as Map<String, dynamic>,
        ),
      );
    }
  }

  @override
  Future<Lesson> completeLesson(Lesson lesson, String selectedOption) => _typed(
    () async => Lesson.fromJson(
      await _send(
            'PATCH',
            'lessons/${lesson.id}',
            body: {'selectedOption': selectedOption},
          )
          as Map<String, dynamic>,
    ),
  );

  @override
  Future<LearningPlan> getLearningPlan() => _typed(
    () async => LearningPlan.fromJson(
      await _send('GET', 'learning-plan') as Map<String, dynamic>,
    ),
  );

  @override
  Future<FutureSeedPreview> previewFutureSeed({
    required int monthlyContributionMinor,
    required int years,
    required double annualRatePercent,
  }) => _typed(
    () async => FutureSeedPreview.fromJson(
      await _send(
            'POST',
            'future-seed/preview',
            body: {
              'monthlyContributionMinor': monthlyContributionMinor,
              'years': years,
              'annualRatePercent': annualRatePercent,
            },
          )
          as Map<String, dynamic>,
    ),
  );

  @override
  Future<InvestmentSimulation> simulateInvestments({
    required int initialAmountMinor,
    required int monthlyContributionMinor,
    required int years,
  }) => _typed(
    () async => InvestmentSimulation.fromJson(
      await _send(
            'POST',
            'future-seed/simulate',
            body: {
              'initialAmountMinor': initialAmountMinor,
              'monthlyContributionMinor': monthlyContributionMinor,
              'years': years,
            },
          )
          as Map<String, dynamic>,
    ),
  );

  @override
  Future<CoachReply> askCoach({
    required String topic,
    required String question,
    String style = 'example',
    InvestmentScenarioId? scenarioId,
    int? selectedYear,
  }) => _typed(
    () async => CoachReply.fromJson(
      await _send(
            'POST',
            'coach/chat',
            body: {
              'topic': topic,
              'question': question,
              'style': style,
              if (scenarioId != null) 'scenarioId': scenarioToJson(scenarioId),
              'selectedYear': ?selectedYear,
            },
          )
          as Map<String, dynamic>,
    ),
  );

  @override
  Future<FamilyOverview?> getFamilyOverview() async {
    final data = await _send('GET', 'family');
    return data == null
        ? null
        : FamilyOverview.fromJson(data as Map<String, dynamic>);
  }

  @override
  Future<FamilyOverview> createFamilyInvite() => _typed(
    () async => FamilyOverview.fromJson(
      await _send('POST', 'family/invite') as Map<String, dynamic>,
    ),
  );

  @override
  Future<FamilyOverview> rotateFamilyInvite() => _typed(
    () async => FamilyOverview.fromJson(
      await _send('POST', 'family/invite/rotate') as Map<String, dynamic>,
    ),
  );

  @override
  Future<FamilyOverview> revokeFamilyInvite() => _typed(
    () async => FamilyOverview.fromJson(
      await _send('DELETE', 'family/invite') as Map<String, dynamic>,
    ),
  );

  @override
  Future<FamilyOverview> joinFamily(String inviteCode) => _typed(
    () async => FamilyOverview.fromJson(
      await _send('POST', 'family/join', body: {'inviteCode': inviteCode})
          as Map<String, dynamic>,
    ),
  );

  @override
  Future<void> leaveFamily() async {
    await _send('POST', 'family/leave');
  }

  @override
  Future<MarketSnapshot> getMarketSnapshot() => _typed(
    () async => MarketSnapshot.fromJson(
      await _send('GET', 'market/quotes') as Map<String, dynamic>,
    ),
  );

  @override
  Future<InvestmentLab> getInvestmentLab() => _typed(
    () async => InvestmentLab.fromJson(
      await _send('GET', 'investment-lab') as Map<String, dynamic>,
    ),
  );

  @override
  Future<InvestmentLab> placeInvestmentOrder({
    required String symbol,
    required InvestmentOrderSide side,
    required int quantity,
    required String idempotencyKey,
  }) => _typed(
    () async => InvestmentLab.fromJson(
      await _send(
            'POST',
            'investment-lab/orders',
            body: {
              'symbol': symbol,
              'side': side.name,
              'quantity': quantity,
              'idempotencyKey': idempotencyKey,
            },
          )
          as Map<String, dynamic>,
    ),
  );

  @override
  Future<PracticeDiceEvent> rollInvestmentDice({required int rollIndex}) =>
      _typed(
        () async => PracticeDiceEvent.fromJson(
          await _send(
                'POST',
                'investment-lab/dice',
                body: {'rollIndex': rollIndex},
              )
              as Map<String, dynamic>,
        ),
      );

  @override
  Future<MoneyEventPage> listMoneyEventPage({
    String? cursor,
    MoneyEventType? type,
  }) async {
    final j =
        await _send(
              'GET',
              'money-events?limit=50'
                  '${type == null ? '' : '&type=${type.name}'}'
                  '${cursor == null ? '' : '&cursor=${Uri.encodeQueryComponent(cursor)}'}',
            )
            as Map<String, dynamic>;
    return MoneyEventPage(
      (j['items'] as List)
          .map((v) => MoneyEvent.fromJson(v as Map<String, dynamic>))
          .toList(),
      j['nextCursor'] as String?,
    );
  }

  @override
  Future<SubscriptionCollection> getSubscriptions() async {
    final j = await _send('GET', 'subscriptions') as Map<String, dynamic>;
    return SubscriptionCollection(
      items: (j['items'] as List)
          .map((v) => ActiveSubscription.fromJson(v as Map<String, dynamic>))
          .toList(),
      legacyCandidates: (j['legacyCandidates'] as List)
          .map((v) => MoneyEvent.fromJson(v as Map<String, dynamic>))
          .toList(),
    );
  }

  @override
  Future<void> createSubscription(
    SubscriptionInput input, {
    required String idempotencyKey,
    String? legacyPaymentId,
    CaptureDraft? initialPayment,
  }) async {
    final body = {
      ...input.toJson(),
      'idempotencyKey': idempotencyKey,
      'legacyPaymentId': ?legacyPaymentId,
      if (initialPayment != null)
        'initialPayment': {
          ..._moneyEventPayload(initialPayment),
          'idempotencyKey': 'subscription-payment-${initialPayment.draftId}',
        },
    };
    await _typed(
      () async => ActiveSubscription.fromJson(
        await _send('POST', 'subscriptions', body: body)
            as Map<String, dynamic>,
      ),
    );
  }

  @override
  Future<void> updateSubscription(String id, SubscriptionInput input) async {
    await _send('PUT', 'subscriptions/$id', body: input.toJson());
  }

  @override
  Future<void> deactivateSubscription(String id) async {
    await _send('DELETE', 'subscriptions/$id');
  }

  @override
  Future<Map<String, dynamic>> exportSelf() async =>
      await _send('GET', 'privacy/export') as Map<String, dynamic>;

  @override
  Future<void> resetDemo() async {
    await _send('POST', 'demo/reset', body: const {});
  }
}
