import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/release_config.dart';
import '../design/soft_components.dart';
import '../design/tokens.dart';

bool _isPublicHttps(Uri uri) =>
    uri.scheme == 'https' &&
    uri.host.isNotEmpty &&
    uri.host != 'localhost' &&
    uri.userInfo.isEmpty &&
    !uri.host.endsWith('.localhost');

Future<void> openPublicLink(
  BuildContext context,
  Uri uri, {
  required String label,
}) async {
  if (!_isPublicHttps(uri)) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('$label尚未完成設定，請稍後再試。')));
    return;
  }
  var opened = false;
  try {
    opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    // Platform handlers can fail even when a URL is well-formed.
  }
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('目前無法開啟$label，請稍後再試。')));
  }
}

class PrivacySupportLinks extends StatelessWidget {
  const PrivacySupportLinks({super.key, this.centered = false});

  final bool centered;

  @override
  Widget build(BuildContext context) {
    final config = ReleaseConfig.current;
    if (centered) {
      final style = TextButton.styleFrom(
        textStyle: Theme.of(context).textTheme.bodySmall,
        foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
      );
      return Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          TextButton(
            style: style,
            onPressed: () => openPublicLink(
              context,
              config.privacyPolicyUri,
              label: '隱私權政策',
            ),
            child: const Text('隱私權政策'),
          ),
          if (MediaQuery.textScalerOf(context).scale(16) < 20.8)
            const SizedBox(height: 16, child: VerticalDivider(width: 1)),
          TextButton(
            style: style,
            onPressed: () =>
                openPublicLink(context, config.supportUri, label: '支援頁面'),
            child: const Text('聯絡支援'),
          ),
        ],
      );
    }
    final children = [
      InlineLink(
        onPressed: () =>
            openPublicLink(context, config.privacyPolicyUri, label: '隱私權政策'),
        icon: Icons.privacy_tip_outlined,
        label: '隱私權政策',
      ),
      InlineLink(
        onPressed: () =>
            openPublicLink(context, config.supportUri, label: '支援頁面'),
        icon: Icons.support_agent_outlined,
        label: '聯絡支援',
      ),
    ];
    return Wrap(
      alignment: WrapAlignment.start,
      spacing: FutureMintTokens.space6,
      children: children,
    );
  }
}
