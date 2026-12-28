import 'dart:io';

// The release scripts run this before `flutter pub get`, so a package import
// would not resolve in a fresh checkout.
// ignore: avoid_relative_lib_imports
import '../lib/core/release_config.dart';

void main() {
  final env = Platform.environment;
  try {
    ReleaseConfig(
      apiBaseUri: Uri.parse(env['API_BASE_URL'] ?? ''),
      privacyPolicyUri: Uri.parse(env['PRIVACY_POLICY_URL'] ?? ''),
      supportUri: Uri.parse(env['SUPPORT_URL'] ?? ''),
      supportEmail: env['SUPPORT_EMAIL'] ?? '',
      serviceOperator: env['SERVICE_OPERATOR'] ?? '',
      buildEnvironment: env['BUILD_ENV'] ?? '',
      appLinkHost: env['APP_LINK_HOST'] ?? '',
    ).validateForRuntime(isReleaseMode: true);
  } on Object catch (error) {
    stderr.writeln('Invalid release configuration: $error');
    exitCode = 1;
  }
}
