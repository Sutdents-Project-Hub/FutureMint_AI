import 'dart:async';
import '../features/auth/auth_page.dart';
import '../design/soft_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import '../design/theme.dart';
import '../design/tokens.dart';
import '../features/auth/auth_screen.dart';
import '../features/auth/email_verification_screen.dart';
import '../features/auth/onboarding_screen.dart';
import '../features/auth/eligibility_screen.dart';
import '../features/auth/account_safety_actions.dart';
import '../state/app_controller.dart';
import '../state/session_controller.dart';
import 'app_router.dart';

class FutureMintApp extends StatefulWidget {
  const FutureMintApp({
    super.key,
    this.controller,
    this.session,
    this.startupKey,
  }) : assert(controller != null || session != null),
       assert(controller == null || session == null);

  final Key? startupKey;
  final AppController? controller;
  final SessionController? session;

  @override
  State<FutureMintApp> createState() => _FutureMintAppState();
}

class _FutureMintAppState extends State<FutureMintApp>
    with WidgetsBindingObserver {
  late final router = createAppRouter();
  String? _pendingReminderOwner;
  void _onSessionChanged() {
    final session = widget.session;
    if (!mounted || session == null) return;
    if (session.status == SessionStatus.authenticated &&
        session.account?.id == _pendingReminderOwner) {
      final owner = _pendingReminderOwner;
      _pendingReminderOwner = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // Another account may have signed in before this frame.
        if (mounted &&
            session.status == SessionStatus.authenticated &&
            session.account?.id == owner) {
          router.go('/');
          router.push('/subscriptions');
        }
      });
    } else if (session.status == SessionStatus.signedOut ||
        session.status == SessionStatus.guest) {
      _pendingReminderOwner = null;
    }
    // The router outlives a session: the next account must not open on the
    // page the previous one left behind.
    if (session.status == SessionStatus.signedOut) router.go('/');
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.session?.addListener(_onSessionChanged);
    widget.session?.reminders.onOpen = (owner) async {
      final session = widget.session;
      if (session?.account?.id != owner) return;
      _pendingReminderOwner = owner;
      if (!session!.busy) await session.resume();
      _onSessionChanged();
    };
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Notification settings must refresh even if the API is offline.
      (widget.session?.app ?? widget.controller)?.refreshReminderPermission();
      widget.session?.resume();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.session?.removeListener(_onSessionChanged);
    widget.session?.reminders.onOpen = null;
    router.dispose();
    super.dispose();
  }

  static const _supportedLocales = [Locale('zh', 'TW')];
  static const _localizationsDelegates = [
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ];

  ThemeData get _light => FutureMintTheme.light();
  ThemeData get _dark => FutureMintTheme.dark();

  @override
  Widget build(BuildContext context) {
    final legacyController = widget.controller;
    if (legacyController != null) {
      return ChangeNotifierProvider.value(
        value: legacyController,
        child: Consumer<AppController>(
          builder: (context, controller, _) => MaterialApp.router(
            title: 'FutureMint AI',
            debugShowCheckedModeBanner: false,
            theme: _light,
            darkTheme: _dark,
            themeMode: controller.themeMode,
            locale: const Locale('zh', 'TW'),
            supportedLocales: _supportedLocales,
            localizationsDelegates: _localizationsDelegates,
            routerConfig: router,
          ),
        ),
      );
    }

    return ChangeNotifierProvider.value(
      value: widget.session!,
      child: Consumer<SessionController>(
        builder: (context, session, _) {
          final home = switch (session.status) {
            SessionStatus.loading => StartupScreen(key: widget.startupKey),
            SessionStatus.signedOut => const AuthScreen(),
            SessionStatus.restorationFailed => _SessionRecoveryScreen(
              message: session.message,
              busy: session.busy,
              onRetry: session.start,
              onUseAnotherAccount: session.discardStoredSession,
              session: session,
            ),
            SessionStatus.verificationRequired =>
              const EmailVerificationScreen(),
            SessionStatus.onboarding => const OnboardingScreen(),
            SessionStatus.eligibilityRequired => const EligibilityScreen(),
            SessionStatus.authenticated || SessionStatus.guest => null,
          };
          if (home != null) {
            return MaterialApp(
              title: 'FutureMint AI',
              debugShowCheckedModeBanner: false,
              theme: _light,
              darkTheme: _dark,
              themeMode: session.themePreference?.mode ?? ThemeMode.system,
              locale: const Locale('zh', 'TW'),
              supportedLocales: _supportedLocales,
              localizationsDelegates: _localizationsDelegates,
              builder: session.status == SessionStatus.loading ? null : _fadeIn,
              home: home,
            );
          }
          final app = session.app!;
          return ChangeNotifierProvider.value(
            value: app,
            child: Consumer<AppController>(
              builder: (context, controller, _) => MaterialApp.router(
                title: 'FutureMint AI',
                debugShowCheckedModeBanner: false,
                theme: _light,
                darkTheme: _dark,
                themeMode: controller.themeMode,
                locale: const Locale('zh', 'TW'),
                supportedLocales: _supportedLocales,
                localizationsDelegates: _localizationsDelegates,
                builder: _fadeIn,
                routerConfig: router,
              ),
            ),
          );
        },
      ),
    );
  }
}

Widget _fadeIn(BuildContext context, Widget? child) => ColoredBox(
  color: Theme.of(context).scaffoldBackgroundColor,
  child: TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200),
    curve: Curves.easeOut,
    builder: (_, opacity, child) => Opacity(opacity: opacity, child: child),
    child: child,
  ),
);

class StartupScreen extends StatelessWidget {
  const StartupScreen({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: SafeArea(
      child: Center(child: SingleChildScrollView(child: StartupBrand())),
    ),
  );
}

class StartupBrand extends StatefulWidget {
  const StartupBrand({super.key});
  @override
  State<StartupBrand> createState() => _StartupBrandState();
}

class _StartupBrandState extends State<StartupBrand> {
  late final Timer _delay;
  bool _showProgress = false;

  @override
  void initState() {
    super.initState();
    _delay = Timer(
      const Duration(milliseconds: 700),
      () => setState(() => _showProgress = true),
    );
  }

  @override
  void dispose() {
    _delay.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _fadeIn(
    context,
    Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 48),
        const BrandIcon(size: 72),
        const SizedBox(height: 12),
        Text(
          'FutureMint AI',
          style: Theme.of(context).textTheme.headlineSmall,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        SizedBox.square(
          dimension: 24,
          child: _showProgress
              ? const CircularProgressIndicator(
                  strokeWidth: 2,
                  semanticsLabel: '正在啟動',
                )
              : null,
        ),
      ],
    ),
  );
}

class _SessionRecoveryScreen extends StatelessWidget {
  const _SessionRecoveryScreen({
    required this.message,
    required this.busy,
    required this.onRetry,
    required this.onUseAnotherAccount,
    required this.session,
  });

  final String? message;
  final bool busy;
  final Future<void> Function() onRetry;
  final Future<void> Function() onUseAnotherAccount;
  final SessionController session;

  @override
  Widget build(BuildContext context) => AuthPage(
    artwork: 'assets/images/crew_offline.webp',
    bottomAction: FilledButton.icon(
      onPressed: busy ? null : onRetry,
      icon: busy
          ? const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                semanticsLabel: '正在重試',
              ),
            )
          : const Icon(Icons.refresh_rounded),
      label: Text(busy ? '正在重試…' : '重新連線'),
    ),
    children: [
      SoftCard(
        borderWidth: 1,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '暫時無法恢復登入',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              message ?? '請確認網路後再試一次；你的登入資訊仍保留在這台裝置。',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: busy ? null : onUseAnotherAccount,
              child: const Text('改用其他帳號'),
            ),
          ],
        ),
      ),
      const SizedBox(height: FutureMintTokens.sectionGap),
      AccountSafetyActions(session: session),
    ],
  );
}
