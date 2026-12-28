import 'package:flutter/services.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';

import '../data/api_repository.dart';
import 'ai_settings.dart';

export 'platform_https_auth.dart';

const chatGptCallbackScheme = 'https';
const chatGptReturnPath = '/app/chatgpt';
final chatGptUsageUri = Uri.parse('https://chatgpt.com/settings/usage');

/// The API issues 32 random bytes as unpadded base64url.
bool validChatGptCode(String input) =>
    RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(input);

abstract interface class ChatGptWebAuth {
  Future<String> authenticate({
    required Uri authorizationUri,
    required String httpsHost,
    String httpsPath = chatGptReturnPath,
  });
}

class FlutterChatGptWebAuth implements ChatGptWebAuth {
  const FlutterChatGptWebAuth();

  @override
  Future<String> authenticate({
    required Uri authorizationUri,
    required String httpsHost,
    String httpsPath = chatGptReturnPath,
  }) => FlutterWebAuth2.authenticate(
    url: authorizationUri.toString(),
    callbackUrlScheme: chatGptCallbackScheme,
    options: FlutterWebAuth2Options(httpsHost: httpsHost, httpsPath: httpsPath),
  );
}

bool isChatGptWebAuthCancelled(Object error) =>
    error is PlatformException &&
    switch (error.code.toUpperCase()) {
      'CANCELED' || 'CANCELLED' => true,
      _ => false,
    };

bool _hasCustomHttpsPort(String rawUrl, Uri parsed) {
  if (parsed.hasPort) return true;
  // Dart's Uri normalizes explicit `:443` on https (`hasPort == false`); reject
  // explicit port notation as well so the URL has no custom port component.
  final authorityMatch = RegExp(
    r'^https://([^/?#]+)',
    caseSensitive: false,
  ).firstMatch(rawUrl.trim());
  if (authorityMatch == null) return true;
  final authority = authorityMatch.group(1)!;
  return authority.contains(':');
}

/// Verifies [auth.authorizationUrl] points to `https://auth.openai.com` and
/// [auth.returnUrl] matches `https://<expectedHost>/app/chatgpt` without
/// credentials or a custom port. Never includes URLs in error messages.
Uri validateChatGptAuthorization(
  AiChatGptAuthorization auth, {
  required String expectedHost,
}) {
  final targetHost = expectedHost.trim().toLowerCase();
  if (targetHost.isEmpty) {
    throw FormatException(aiErrorMessage('ai_chatgpt_connect_failed')!);
  }
  final authUri = Uri.tryParse(auth.authorizationUrl);
  if (authUri == null ||
      authUri.scheme != 'https' ||
      authUri.host.toLowerCase() != 'auth.openai.com' ||
      authUri.userInfo.isNotEmpty ||
      _hasCustomHttpsPort(auth.authorizationUrl, authUri)) {
    throw FormatException(aiErrorMessage('ai_chatgpt_connect_failed')!);
  }

  final returnUri = Uri.tryParse(auth.returnUrl);
  if (returnUri == null ||
      returnUri.scheme != 'https' ||
      returnUri.host.toLowerCase() != targetHost ||
      returnUri.path != chatGptReturnPath ||
      returnUri.userInfo.isNotEmpty ||
      _hasCustomHttpsPort(auth.returnUrl, returnUri) ||
      returnUri.hasQuery ||
      returnUri.hasFragment) {
    throw FormatException(aiErrorMessage('ai_chatgpt_connect_failed')!);
  }
  return authUri;
}

/// Validates the HTTPS App Link / Universal Link redirect URI and extracts the
/// one-time code or cancel flag. Never includes the URL or code in errors.
({bool cancelled, String? code}) parseChatGptCallbackUrl(
  String callbackUrl, {
  required String expectedHost,
}) {
  final targetHost = expectedHost.trim().toLowerCase();
  final uri = Uri.tryParse(callbackUrl);
  if (targetHost.isEmpty ||
      uri == null ||
      uri.scheme != 'https' ||
      uri.host.toLowerCase() != targetHost ||
      uri.path != chatGptReturnPath ||
      uri.userInfo.isNotEmpty ||
      _hasCustomHttpsPort(callbackUrl, uri) ||
      uri.fragment.isNotEmpty) {
    throw FormatException(aiErrorMessage('ai_chatgpt_connect_failed')!);
  }
  final errors = uri.queryParametersAll['error'];
  final codes = uri.queryParametersAll['code'];
  if ((errors != null && codes != null) || (errors == null && codes == null)) {
    throw FormatException(aiErrorMessage('ai_chatgpt_connect_failed')!);
  }
  if (errors != null) {
    if (errors.length != 1) {
      throw FormatException(aiErrorMessage('ai_chatgpt_connect_failed')!);
    }
    return switch (errors.single) {
      'cancelled' => (cancelled: true, code: null),
      'not_eligible' => throw ApiException(
        code: 'ai_chatgpt_not_eligible',
        message: aiErrorMessage('ai_chatgpt_not_eligible')!,
        retryable: false,
      ),
      _ => throw ApiException(
        code: 'ai_chatgpt_connect_failed',
        message: aiErrorMessage('ai_chatgpt_connect_failed')!,
        retryable: false,
      ),
    };
  }
  final code = codes!.length == 1 ? codes.single : null;
  if (code == null || !validChatGptCode(code)) {
    throw FormatException(aiErrorMessage('ai_chatgpt_connect_failed')!);
  }
  return (cancelled: false, code: code);
}
