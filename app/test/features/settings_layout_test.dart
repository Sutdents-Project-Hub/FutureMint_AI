import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremint_app/app/future_mint_app.dart';
import 'package:futuremint_app/core/ai_settings.dart';
import 'package:futuremint_app/core/models.dart';
import 'package:futuremint_app/design/theme.dart';
import 'package:futuremint_app/features/settings/ai_assistant_screen.dart';
import 'package:futuremint_app/features/settings/settings_screen.dart';
import 'package:futuremint_app/features/settings/family_screen.dart';
import 'package:futuremint_app/features/settings/plan_screen.dart';
import 'package:futuremint_app/state/app_controller.dart';
import 'package:futuremint_app/state/session_controller.dart';
import 'package:futuremint_app/state/theme_preference.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/ai_settings_test.dart' show settings;
import '../launch_client_test.dart' show Auth, Repo, controller, policy;

void main() {
  for (final size in [
    const Size(320, 640),
    const Size(375, 812),
    const Size(1200, 900),
  ]) {
    for (final brightness in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('session and settings $size $brightness $scale', (
          tester,
        ) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          final a = Auth();
          final session = controller(a, Repo())
            ..servicePolicy = policy
            ..eligibility = a.eligibility;
          addTearDown(session.dispose);
          for (final (status, action) in [
            (SessionStatus.signedOut, '登入'),
            (SessionStatus.onboarding, '儲存並開始使用'),
            (SessionStatus.eligibilityRequired, '確認同意並繼續'),
            (SessionStatus.verificationRequired, '我已完成驗證'),
            (SessionStatus.restorationFailed, '重新連線'),
            (SessionStatus.loading, 'FutureMint AI'),
          ]) {
            session.status = status;
            await tester.pumpWidget(
              FutureMintApp(key: UniqueKey(), session: session),
            );
            await tester.pump();
            expect(tester.takeException(), isNull, reason: status.name);
            // The sign-in card has the same word as its title.
            final target = status == SessionStatus.signedOut
                ? find.widgetWithText(FilledButton, action)
                : find.text(action);
            expect(target.hitTestable(), findsOneWidget, reason: status.name);
            if (status == SessionStatus.signedOut) {
              if (scale == 1) {
                expect(find.text('先以訪客試用').hitTestable(), findsOneWidget);
              }
              await tester.ensureVisible(find.text('建立帳號'));
              await tester.tap(find.text('建立帳號'));
              await tester.pumpAndSettle();
              expect(find.byKey(const Key('registration-age')), findsOneWidget);
              // The button ends the form; large text may need one scroll.
              await tester.ensureVisible(find.byKey(const Key('auth-submit')));
              await tester.pumpAndSettle();
              expect(
                find.byKey(const Key('auth-submit')).hitTestable(),
                findsOneWidget,
              );
              expect(tester.takeException(), isNull);
            }
          }
          final c = AppController(
            repository: Repo(),
            mode: AppMode.authenticated,
            servicePolicy: policy,
          )..aiSettings = AiSettings.fromJson(settings());
          await c.initialize();
          for (final (view, action) in <(Widget, String)>[
            (const SettingsScreen(), '預算與目標'),
            (const PlanScreen(), '儲存設定'),
            (const FamilyScreen(), '加入家庭'),
            (const AiAssistantScreen(), '啟用 AI'),
            (const AiProviderScreen(provider: 'openai'), '驗證並儲存'),
          ]) {
            await tester.pumpWidget(
              ChangeNotifierProvider.value(
                value: c,
                child: MaterialApp(
                  theme: FutureMintTheme.light(),
                  darkTheme: FutureMintTheme.dark(),
                  home: view,
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: view.toString());
            expect(
              find.text(action).hitTestable(),
              findsOneWidget,
              reason: view.toString(),
            );
            expect(find.byTooltip('返回').hitTestable(), findsOneWidget);
            if (view is AiAssistantScreen) {
              final own = find.text('自己的 API 金鑰');
              await tester.ensureVisible(own);
              await tester.tap(own);
              await tester.pumpAndSettle();
              for (final label in ['OpenAI', 'Claude', 'Gemini', 'Grok']) {
                expect(find.text(label), findsOneWidget);
              }
              expect(tester.takeException(), isNull);
            }
            if (view is PlanScreen || view is AiProviderScreen) {
              tester.view.viewInsets = const FakeViewPadding(bottom: 260);
              await tester.pumpAndSettle();
              expect(find.text(action).hitTestable(), findsOneWidget);
              tester.view.resetViewInsets();
              await tester.pumpAndSettle();
            }
          }
        });
      }
    }
  }
  testWidgets('login next and done handle keyboard and credentials', (
    tester,
  ) async {
    final session = controller(Auth(), Repo())
      ..status = SessionStatus.signedOut;
    await tester.pumpWidget(FutureMintApp(session: session));
    final fields = find.byType(TextField);
    await tester.enterText(fields.first, 'test@example.com');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();
    expect(
      tester
          .widget<EditableText>(find.byType(EditableText).last)
          .focusNode
          .hasFocus,
      isTrue,
    );
    expect(
      tester.widget<TextField>(fields.last).autofillHints,
      contains(AutofillHints.password),
    );
    await tester.enterText(fields.last, 'SyntheticPass1');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(session.status, SessionStatus.eligibilityRequired);
  });
  testWidgets(
    'theme is loaded before sign-in and persists after guest logout and restart',
    (tester) async {
      SharedPreferences.setMockInitialValues({'futuremint.themeMode': 'dark'});
      final session = controller(Auth(), Repo())
        ..themePreference = await ThemePreference.load()
        ..status = SessionStatus.signedOut;
      await tester.pumpWidget(FutureMintApp(session: session));
      expect(
        Theme.of(tester.element(find.byType(Scaffold))).brightness,
        Brightness.dark,
      );
      await session.continueAsGuest();
      await tester.pumpAndSettle();
      expect(session.app!.themeMode, ThemeMode.dark);
      session.app!.setThemeMode(ThemeMode.light);
      await session.logout();
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(Scaffold))).brightness,
        Brightness.light,
      );
      expect((await ThemePreference.load()).mode, ThemeMode.light);
    },
  );
  testWidgets('Android export calls native shareExport with JSON text', (
    tester,
  ) async {
    const channel = MethodChannel('futuremint/subscription-reminders');
    MethodCall? sent;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      sent = call;
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    final c = AppController(repository: Repo(), mode: AppMode.authenticated);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: c,
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    final export = find.byKey(const Key('export-self'));
    await tester.ensureVisible(export);
    await tester.tap(export);
    await tester.pumpAndSettle();
    await tester.tap(find.text('分享／儲存檔案'));
    await tester.pumpAndSettle();
    expect(sent?.method, 'shareExport');
    expect(sent?.arguments['text'], startsWith('{'));
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
