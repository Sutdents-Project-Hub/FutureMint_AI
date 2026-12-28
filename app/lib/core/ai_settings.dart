import '../auth/service_policy.dart';

const aiProviderIds = {'openai', 'anthropic', 'gemini', 'xai'};
bool validAiKey(String input) =>
    RegExp(r'^[a-zA-Z0-9._~+/=\-]{16,512}$').hasMatch(input.trim());

/// Copy for the AI settings endpoints, whose requests can contain an API key.
/// Other endpoints keep the server message: a rejected question may carry
/// personal-safety guidance that must reach the user.
String? aiErrorMessage(String code) => switch (code) {
  'ai_own_key_not_allowed' => '請先完成年齡聲明，自己的金鑰僅限年滿 18 歲使用。',
  'ai_own_key_unavailable' => '這項服務暫未開放，請選系統預設。',
  'ai_key_invalid' => '金鑰無效，請到供應商網站確認或更換金鑰。',
  'ai_model_unavailable' => '金鑰無法使用這個模型，請改選其他模型。',
  'ai_key_quota' => '額度不足，請到供應商帳戶檢查餘額與用量。',
  'ai_provider_unreachable' => '連不上 AI 供應商，請稍後再試。',
  'ai_key_missing' => '請先貼上金鑰並驗證儲存。',
  'ai_not_configured' => '系統 AI 尚未設定，請先使用手動功能。',
  'rate_limited' => '驗證次數過多，請等一分鐘再試。',
  'ai_invalid_output' => 'AI 回覆格式異常，請再試一次。',
  _ => null,
};

typedef JsonMap = Map<String, dynamic>;

class AiModel {
  AiModel.fromJson(JsonMap j)
    : id = j['id'] as String,
      name = j['name'] as String,
      description = j['description'] as String,
      recommended = j['recommended'] == true;
  final String id, name, description;
  final bool recommended;
}

class AiCredential {
  AiCredential.fromJson(JsonMap j)
    : lastFour = j['lastFour'] as String,
      model = j['model'] as String {
    if (lastFour.length != 4) throw const FormatException();
  }
  final String lastFour, model;
}

class AiProvider {
  AiProvider.fromJson(JsonMap j)
    : id = j['id'] as String,
      name = j['name'] as String,
      product = j['product'] as String,
      enabled = j['enabled'] == true,
      keyUrl = Uri.parse(j['keyUrl'] as String),
      notice = j['notice'] as String,
      models = (j['models'] as List)
          .cast<JsonMap>()
          .map(AiModel.fromJson)
          .toList(),
      stored = j['stored'] == true || j['credential'] != null,
      policy = ServicePolicy.fromJson({
        'ai': {
          ...j['policy'] as JsonMap,
          'provider': j['id'],
          'displayName': j['name'],
        },
      }),
      credential = j['credential'] == null
          ? null
          : AiCredential.fromJson(j['credential'] as JsonMap);
  final String id, name, product, notice;
  String get label => id == 'openai' ? name : product;
  final Uri keyUrl;
  final bool enabled;

  /// A key is saved, even when the account may no longer use or preview it.
  final bool stored;
  final List<AiModel> models;
  final ServicePolicy policy;
  final AiCredential? credential;
}

class AiSettings {
  AiSettings._(
    this.source,
    this.provider,
    this.providerName,
    this.model,
    this.available,
    this.policy,
    this.allowed,
    this.reason,
    this.providers,
  );
  factory AiSettings.fromJson(JsonMap j) {
    final a = j['active'] as JsonMap, own = j['own'] as JsonMap;
    return AiSettings._(
      a['source'] as String,
      a['provider'] as String,
      a['providerName'] as String,
      a['model'] as String?,
      a['available'] == true,
      a['policy'] == null
          ? null
          : ServicePolicy.fromJson({
              'ai': {
                ...a['policy'] as JsonMap,
                'provider': a['provider'],
                'displayName': a['providerName'],
                'model': a['model'],
              },
            }),
      own['allowed'] == true,
      own['reason'] as String?,
      (own['providers'] as List)
          .cast<JsonMap>()
          .where((p) => aiProviderIds.contains(p['id']))
          .map(AiProvider.fromJson)
          .toList(),
    );
  }
  final String source, provider, providerName;
  final String? model, reason;
  final bool available, allowed;
  final ServicePolicy? policy;
  final List<AiProvider> providers;
  bool uses(String id) => source == 'own' && provider == id;

  /// Readable model name; falls back to the id for models not in the list.
  String? get modelName =>
      providers
          .where((p) => p.id == provider)
          .expand((p) => p.models)
          .where((m) => m.id == model)
          .firstOrNull
          ?.name ??
      model;
  String get lockMessage => switch (reason) {
    'declaration-required' => '請先完成年齡聲明',
    'age-restricted' => '未滿 18 歲僅能使用系統預設',
    _ => '服務尚未開放',
  };
}

abstract interface class AiSettingsRepository {
  Future<AiSettings?> getAiSettings();
  Future<AiSettings> selectAiSource(String? provider);
  Future<AiSettings> saveCredential(
    String provider,
    String model, {
    String? apiKey,
  });
  Future<AiSettings> testCredential(String provider);
  Future<AiSettings> removeCredential(String provider);
}
