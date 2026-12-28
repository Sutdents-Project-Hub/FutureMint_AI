import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../design/soft_components.dart';
import '../features/capture/capture_screen.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/future_seed/future_seed_screen.dart';
import '../features/future_seed/investment_lab_screen.dart';
import '../features/learning/learning_screen.dart';
import '../features/notifications/notification_center_screen.dart';
import '../features/records/records_screen.dart';
import '../features/settings/ai_assistant_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/settings/family_screen.dart';
import '../features/settings/plan_screen.dart';
import '../features/subscriptions/subscription_coach.dart';
import '../shared/app_page.dart';
import 'app_shell.dart';

/// Five tabs keep their own scroll position and form state. Everything else is
/// pushed above the tabs, so system back and the iOS edge swipe work.
GoRouter createAppRouter() {
  final rootKey = GlobalKey<NavigatorState>(debugLabel: 'root');
  StatefulShellBranch tab(String path, Widget page) => StatefulShellBranch(
    routes: [GoRoute(path: path, builder: (_, _) => page)],
  );
  GoRoute detail(
    String path,
    Widget page, {
    List<RouteBase> routes = const [],
  }) => GoRoute(
    path: path,
    parentNavigatorKey: rootKey,
    builder: (_, _) => page,
    routes: routes,
  );

  return GoRouter(
    navigatorKey: rootKey,
    initialLocation: '/',
    errorBuilder: (context, state) => AppPage(
      title: '找不到頁面',
      children: [
        EmptyState(
          image: 'assets/images/mascot_history_green.webp',
          title: '這個頁面不存在',
          message: '連結可能已經失效。',
          actionLabel: '回到首頁',
          onAction: () => context.go('/'),
        ),
      ],
    ),
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => AppShell(shell: shell),
        branches: [
          tab('/', const DashboardScreen()),
          tab('/records', const RecordsScreen()),
          tab('/capture', const CaptureScreen()),
          tab('/learning', const LearningScreen()),
          tab('/future-seed', const FutureSeedScreen()),
        ],
      ),
      detail('/future-seed/investment-lab', const InvestmentLabScreen()),
      detail('/subscriptions', const SubscriptionCoachScreen()),
      detail('/notifications', const NotificationCenterScreen()),
      detail(
        '/settings',
        const SettingsScreen(),
        routes: [
          detail('family', const FamilyScreen()),
          detail('plan', const PlanScreen()),
          detail(
            'ai',
            const AiAssistantScreen(),
            routes: [
              GoRoute(
                path: 'chatgpt',
                parentNavigatorKey: rootKey,
                builder: (_, _) => const AiChatGptScreen(),
              ),
              GoRoute(
                path: ':provider',
                parentNavigatorKey: rootKey,
                builder: (_, state) => AiProviderScreen(
                  provider: state.pathParameters['provider']!,
                ),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}

/// Opens a path the way a tap would: tabs switch, details stack on top.
void openAppPath(BuildContext context, String path) {
  final isTab = appDestinations.any((item) => item.path == path);
  isTab ? context.go(path) : context.push(path);
}
