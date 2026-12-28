import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/models.dart';
import '../design/soft_components.dart';
import '../design/tokens.dart';
import '../state/app_controller.dart';

class AppDestination {
  const AppDestination(
    this.path,
    this.label,
    this.icon,
    this.selectedIcon, {
    this.primary = false,
  });
  final String path;
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  /// The main action of the product keeps a filled icon in every state.
  final bool primary;
}

const appDestinations = [
  AppDestination('/', '首頁', Icons.home_outlined, Icons.home_rounded),
  AppDestination(
    '/records',
    '紀錄',
    Icons.receipt_long_outlined,
    Icons.receipt_long_rounded,
  ),
  AppDestination(
    '/capture',
    '記一筆',
    Icons.add_rounded,
    Icons.add_rounded,
    primary: true,
  ),
  AppDestination(
    '/learning',
    '學習',
    Icons.school_outlined,
    Icons.school_rounded,
  ),
  AppDestination(
    '/future-seed',
    '未來',
    Icons.trending_up_rounded,
    Icons.trending_up_rounded,
  ),
];

class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  void _go(int index) {
    HapticFeedback.selectionClick();
    // Tapping the current tab returns it to its first page.
    shell.goBranch(index, initialLocation: index == shell.currentIndex);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= FutureMintTokens.railBreakpoint;
      if (!wide) {
        return Scaffold(
          body: shell,
          bottomNavigationBar: _MobileNavigation(
            selectedIndex: shell.currentIndex,
            onDestinationSelected: _go,
          ),
        );
      }
      return Scaffold(
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _DesktopRail(selectedIndex: shell.currentIndex, onSelected: _go),
            Expanded(
              child: SizedBox(
                key: const Key('app-web-content-canvas'),
                child: shell,
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _MobileNavigation extends StatelessWidget {
  const _MobileNavigation({
    required this.selectedIndex,
    required this.onDestinationSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final compactLabels =
        MediaQuery.sizeOf(context).width < 340 ||
        FutureMintTokens.largeText(context);
    return DecoratedBox(
      key: const Key('mobile-navigation-shell'),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: onDestinationSelected,
        labelBehavior: compactLabels
            ? NavigationDestinationLabelBehavior.alwaysHide
            : NavigationDestinationLabelBehavior.alwaysShow,
        destinations: [
          for (final item in appDestinations)
            NavigationDestination(
              icon: item.primary ? const _PrimaryIcon() : Icon(item.icon),
              selectedIcon: item.primary
                  ? const _PrimaryIcon()
                  : Icon(item.selectedIcon),
              label: item.label,
            ),
        ],
      ),
    );
  }
}

/// Same 64×32 footprint as the selection pill, so all five items keep one
/// centre line and equal spacing.
class _PrimaryIcon extends StatelessWidget {
  const _PrimaryIcon();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: scheme.primary,
        shape: const StadiumBorder(),
      ),
      child: SizedBox(
        width: 56,
        height: 32,
        child: Icon(Icons.add_rounded, size: 24, color: scheme.onPrimary),
      ),
    );
  }
}

class _DesktopRail extends StatelessWidget {
  const _DesktopRail({required this.selectedIndex, required this.onSelected});

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final scheme = Theme.of(context).colorScheme;
    final notices = controller.insights?.notices.length ?? 0;
    final rail = NavigationRail(
      extended: true,
      minExtendedWidth: 263,
      selectedIndex: selectedIndex,
      onDestinationSelected: onSelected,
      groupAlignment: -1,
      labelType: NavigationRailLabelType.none,
      destinations: [
        for (final item in appDestinations)
          NavigationRailDestination(
            icon: Icon(item.icon),
            selectedIcon: Icon(item.selectedIcon),
            label: Text(item.label),
          ),
      ],
    );
    final header = <Widget>[
      const Padding(
        padding: EdgeInsets.fromLTRB(20, 24, 16, 12),
        child: BrandMark(),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 16, FutureMintTokens.space5),
        child: Text(
          controller.mode == AppMode.guest
              ? '訪客模式'
              : (controller.accountEmail ?? '已登入'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    ];
    final footer = Padding(
      padding: const EdgeInsets.all(FutureMintTokens.space3),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            ListTile(
              shape: const StadiumBorder(),
              leading: CountBadge(
                count: notices,
                child: const Icon(Icons.notifications_none_rounded),
              ),
              title: const Text('提醒'),
              onTap: () => context.push('/notifications'),
            ),
            ListTile(
              shape: const StadiumBorder(),
              leading: const Icon(Icons.settings_outlined),
              title: const Text('設定'),
              onTap: () => context.push('/settings'),
            ),
          ],
        ),
      ),
    );
    return Container(
      width: 264,
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(right: BorderSide(color: scheme.outlineVariant)),
      ),
      child: SafeArea(
        right: false,
        child: LayoutBuilder(
          builder: (context, constraints) => constraints.maxHeight < 560
              ? SingleChildScrollView(
                  key: const Key('short-rail-scroll'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ...header,
                      SizedBox(
                        height: appDestinations.length * 56 + 16,
                        child: rail,
                      ),
                      footer,
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ...header,
                    Expanded(child: rail),
                    footer,
                  ],
                ),
        ),
      ),
    );
  }
}

class BrandMark extends StatelessWidget {
  const BrandMark({super.key});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const MoneyBuddy(
        size: 34,
        color: FutureMintTokens.mint,
        excludeSemantics: true,
      ),
      const SizedBox(width: 10),
      Flexible(
        child: Text(
          'FutureMint AI',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    ],
  );
}
