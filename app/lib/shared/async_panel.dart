import 'package:flutter/material.dart';

import '../design/soft_components.dart';

class AsyncPanel extends StatelessWidget {
  const AsyncPanel({
    super.key,
    required this.busy,
    required this.errorMessage,
    required this.child,
    this.onRetry,
  });

  final bool busy;
  final String? errorMessage;
  final Widget child;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    if (busy) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(semanticsLabel: '正在整理資料'),
            const SizedBox(height: 16),
            Text('正在整理你的資料…', style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      );
    }
    if (errorMessage != null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: EmptyState(
            image: 'assets/images/crew_offline.webp',
            title: '暫時連不上服務',
            message: errorMessage,
            actionLabel: onRetry == null ? null : '再試一次',
            onAction: onRetry,
          ),
        ),
      );
    }
    return child;
  }
}
