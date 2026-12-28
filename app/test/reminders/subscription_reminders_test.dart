import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremint_app/auth/service_policy.dart';
import 'package:futuremint_app/reminders/subscription_reminders.dart';
import 'package:futuremint_app/state/app_controller.dart';
import 'package:futuremint_app/state/session_controller.dart';
import 'package:futuremint_app/core/models.dart';
import 'package:futuremint_app/data/guest_repository.dart';

import '../launch_client_test.dart' show Auth, Repo;
import '../state/session_controller_test.dart' show FakeStore;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('subscription-reminders-test');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('iOS and Android support local reminders; other platforms do not', () {
    for (final platform in TargetPlatform.values) {
      debugDefaultTargetPlatformOverride = platform;
      expect(
        SubscriptionReminders().supported,
        platform == TargetPlatform.iOS || platform == TargetPlatform.android,
        reason: platform.name,
      );
    }
  });

  test(
    'settings recovery reads actual state without requesting permission',
    () async {
      final calls = <MethodCall>[];
      var permission = 'denied';
      var preference = true;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'openSettings') return true;
        if (call.method == 'replace') return null;
        return {
          'enabled': preference && permission == 'authorized',
          'permission': permission,
        };
      });
      final service = SubscriptionReminders(channel: channel, supported: true);
      await service.bind('account-1');
      expect(service.enabled, isFalse);
      expect(await service.openSettings(), isTrue);
      permission = 'authorized';
      await service.refreshPermission();
      await service.synchronize([]);
      expect(service.enabled, isTrue);
      expect(service.permission, 'authorized');
      expect(calls.map((call) => call.method), [
        'bind',
        'openSettings',
        'status',
        'replace',
      ]);
      expect(calls[2].arguments, {'owner': 'account-1', 'generation': 1});
      preference = false;
      await service.refreshPermission();
      expect(service.enabled, isFalse);
    },
  );

  test('late status cannot restore reminders after logout', () async {
    final gate = Completer<Map<String, Object>>();
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'status') return gate.future;
      return {'enabled': false, 'permission': 'notDetermined'};
    });
    final service = SubscriptionReminders(channel: channel, supported: true);
    await service.bind('account-1');
    final refresh = service.refreshPermission();
    await Future<void>.delayed(Duration.zero);
    final logout = service.clear();
    // Logout cleanup must finish while the old status call is still pending.
    await logout.timeout(const Duration(seconds: 1));
    gate.complete({'enabled': true, 'permission': 'authorized'});
    await refresh;
    await logout;
    expect(service.enabled, isFalse);
    expect(await service.openSettings(), isFalse);
  });

  test(
    'logout reaches native without waiting for a permission dialog',
    () async {
      final gate = Completer<Map<String, Object>>();
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        if (call.method == 'setEnabled') return gate.future;
        return {'enabled': false, 'permission': 'notDetermined'};
      });
      final service = SubscriptionReminders(channel: channel, supported: true);
      await service.bind('account-1');
      final enabling = service.setEnabled(true);
      await Future<void>.delayed(Duration.zero);
      await service.clear().timeout(const Duration(seconds: 1));
      expect(calls, ['bind', 'setEnabled', 'bind']);
      gate.complete({'enabled': true, 'permission': 'authorized'});
      await enabling;
      expect(service.enabled, isFalse);
    },
  );

  test(
    'old controller cannot replace the new account reminders after permission returns',
    () async {
      final gate = Completer<Map<String, Object>>();
      final replacements = <Object?>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'setEnabled') return gate.future;
        if (call.method == 'replace') {
          replacements.add(call.arguments);
          return null;
        }
        return {
          'enabled': (call.arguments as Map)['owner'] == 'account-2',
          'permission': 'authorized',
        };
      });
      final service = SubscriptionReminders(channel: channel, supported: true);
      await service.bind('account-1');
      final old = AppController(
        repository: await GuestRepository.create(),
        mode: AppMode.authenticated,
        reminders: service,
        intentOwner: 'account-1',
      );
      final enabling = old.setRemindersEnabled(true);
      await Future<void>.delayed(Duration.zero);
      // The new account owns the service even before the old controller is
      // disposed; it must not receive the old controller's subscription list.
      await service.bind('account-2');
      gate.complete({'enabled': true, 'permission': 'authorized'});
      await enabling;
      expect(service.enabled, isTrue);
      expect(replacements, isEmpty);
      await old.refreshReminderPermission();
      expect(replacements, isEmpty);
      old.dispose();
    },
  );

  test('deleting an account asks native to drop only its own choice', () async {
    final binds = <Map<Object?, Object?>>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      binds.add(call.arguments as Map<Object?, Object?>);
      return {'enabled': false, 'permission': 'notDetermined'};
    });
    final service = SubscriptionReminders(channel: channel, supported: true);
    await service.bind('account-1');
    await service.clear();
    // Read-only mode unbinds first; the deleted account is still named.
    await service.clear(forget: 'account-1');
    expect(binds.map((call) => call['forget']), [null, null, 'account-1']);
    expect(binds.last['owner'], isNull);
  });

  test(
    'deleting a read-only account still drops its reminder choice',
    () async {
      final binds = <Map<Object?, Object?>>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'bind') {
          binds.add(call.arguments as Map<Object?, Object?>);
        }
        return {'enabled': false, 'permission': 'notDetermined'};
      });
      final session = SessionController(
        auth: Auth()
          ..eligibility = const EligibilityStatus(
            status: 'eligible',
            canWrite: true,
            ageBand: '15-17',
            guardianStatus: 'approved',
          ),
        store: FakeStore()..token = 'a' * 43,
        authenticatedRepository: (_) => Repo(),
        guestRepository: GuestRepository.create,
        reminders: SubscriptionReminders(channel: channel, supported: true),
      );
      addTearDown(session.dispose);
      await session.start();
      // Withdrawing guardian consent unbinds the reminders first.
      await session.withdrawGuardian();
      expect(binds.last['owner'], isNull);
      await session.deleteAccount('synthetic');
      expect(session.status, SessionStatus.signedOut);
      expect(binds.last['forget'], 'account-1');
    },
  );

  test(
    'unsupported platform never opens or requests system settings',
    () async {
      messenger.setMockMethodCallHandler(channel, (_) async {
        fail('Unsupported platforms must not invoke a native channel');
      });
      final service = SubscriptionReminders(channel: channel, supported: false);
      await service.bind('account-1');
      await service.refreshPermission();
      expect(await service.openSettings(), isFalse);
      expect(await service.setEnabled(true), isFalse);
    },
  );
}
