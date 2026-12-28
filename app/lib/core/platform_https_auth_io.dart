import 'dart:io';

bool isSupportedIosVersion(String versionString) {
  final match = RegExp(r'(\d+)\.(\d+)').firstMatch(versionString);
  if (match == null) return false;
  final major = int.tryParse(match.group(1)!);
  final minor = int.tryParse(match.group(2)!);
  if (major == null || minor == null) return false;
  return major > 17 || (major == 17 && minor >= 4);
}

bool defaultHttpsCallbackSupported() =>
    !Platform.isIOS || isSupportedIosVersion(Platform.operatingSystemVersion);
