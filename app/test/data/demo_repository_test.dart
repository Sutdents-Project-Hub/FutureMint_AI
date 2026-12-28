import 'package:flutter_test/flutter_test.dart';
import 'package:futuremint_app/core/launch_models.dart';
import 'package:futuremint_app/core/models.dart';
import 'package:futuremint_app/data/guest_repository.dart';

void main() {
  late GuestRepository repository;
  final fixedNow = DateTime.parse('2026-08-30T10:00:00+08:00');

  setUp(() async {
    repository = await GuestRepository.create(now: () => fixedNow);
  });

  test('starts with a complete temporary guest profile and ledger', () async {
    final profile = await repository.getProfile();
    final events = await repository.listMoneyEvents();

    expect(profile.userId, 'guest-user');
    expect(profile.monthlyBudgetMinor, 6000);
    expect(events.any((event) => event.type == MoneyEventType.income), isTrue);
    expect(
      events.any((event) => event.type == MoneyEventType.subscription),
      isTrue,
    );
  });

  test(
    'seeds the current Taipei month with a future goal and renewal',
    () async {
      final profile = await repository.getProfile();
      final events = await repository.listMoneyEvents();
      final taipeiNow = fixedNow.toUtc().add(const Duration(hours: 8));
      DateTime taipei(DateTime value) =>
          value.toUtc().add(const Duration(hours: 8));

      expect(
        events.every((event) {
          final occurredAt = taipei(event.occurredAt);
          return occurredAt.year == taipeiNow.year &&
              occurredAt.month == taipeiNow.month &&
              !event.occurredAt.isAfter(fixedNow);
        }),
        isTrue,
      );
      expect(events.map((event) => event.id), [
        'seed-income',
        'seed-drink',
        'seed-game',
        'seed-subscription',
      ]);
      expect(events.map((event) => event.amountMinor), [1500, 75, 450, 390]);

      final chronological = [...events]
        ..sort((a, b) => a.occurredAt.compareTo(b.occurredAt));
      expect(chronological.map((event) => event.id), [
        'seed-subscription',
        'seed-income',
        'seed-drink',
        'seed-game',
      ]);

      final subscription = events.singleWhere(
        (event) => event.type == MoneyEventType.subscription,
      );
      final renewal = taipei(subscription.recurrence!.nextBillingAt!);
      expect(taipei(subscription.occurredAt).day, 22);
      expect(renewal.year, 2026);
      expect(renewal.month, 9);
      expect(renewal.day, 22);
      expect(profile.goalDate.isAfter(fixedNow), isTrue);
    },
  );

  test('parsing does not persist until a draft is confirmed', () async {
    final before = await repository.listMoneyEvents();
    final result = await repository.parseCapture(
      '今天買珍奶 75',
      referenceTime: DateTime.parse('2026-07-13T12:00:00+08:00'),
    );
    final after = await repository.listMoneyEvents();

    expect(result.drafts.single.amountMinor, 75);
    expect(result.drafts.single.source.name, 'deterministicDemo');
    expect(result.drafts.single.spendingIntent, SpendingIntent.want);
    expect(result.drafts.single.intentReason, contains('建議'));
    expect(after, before);
  });

  test('confirmed saves are idempotent within a guest session', () async {
    final result = await repository.parseCapture(
      '今天買珍奶 75',
      referenceTime: DateTime.parse('2026-07-13T12:00:00+08:00'),
    );

    final first = await repository.saveDraft(
      result.drafts.single,
      idempotencyKey: 'same-demo-capture',
    );
    final second = await repository.saveDraft(
      result.drafts.single,
      idempotencyKey: 'same-demo-capture',
    );
    final events = await repository.listMoneyEvents();

    expect(second.id, first.id);
    expect(
      events.where((event) => event.idempotencyKey == 'same-demo-capture'),
      hasLength(1),
    );
  });

  test(
    'updates and deletes one guest event without changing the others',
    () async {
      final initial = await repository.getDashboard();
      final draft = (await repository.parseCapture(
        '今天買珍奶 75',
        referenceTime: fixedNow,
      )).drafts.single;
      final saved = await repository.saveDraft(
        draft,
        idempotencyKey: 'guest-editable-drink',
      );
      final edited = await repository.updateMoneyEvent(
        saved.id,
        draft.copyWith(amountMinor: 30, merchant: '買筆'),
      );

      expect(edited.merchant, '買筆');
      expect(edited.amountMinor, 30);
      expect(
        (await repository.getDashboard()).availableMinor,
        initial.availableMinor - 30,
      );

      await repository.deleteMoneyEvent(saved.id);
      expect(
        (await repository.getDashboard()).availableMinor,
        initial.availableMinor,
      );
    },
  );

  test(
    'negative purchase text is rejected instead of becoming an expense',
    () async {
      final result = await repository.parseCapture(
        '本來想買耳機 3000，但沒有買',
        referenceTime: DateTime.parse('2026-07-13T12:00:00+08:00'),
      );

      expect(result.drafts, isEmpty);
      expect(result.rejectedReason, contains('沒有發生'));
    },
  );

  test('ordinary non-financial conversation is rejected', () async {
    final result = await repository.parseCapture(
      '今天心情很好',
      referenceTime: DateTime.parse('2026-07-13T12:00:00+08:00'),
    );

    expect(result.drafts, isEmpty);
    expect(result.rejectedReason, contains('不像'));
  });

  test(
    'separates multiple purchases and respects an explicitly paid price',
    () async {
      final multiple = await repository.parseCapture(
        '早餐 65，飲料 40',
        referenceTime: DateTime.parse('2026-07-13T12:00:00+08:00'),
      );
      final discounted = await repository.parseCapture(
        '文具原價 200，折扣後實付 150',
        referenceTime: DateTime.parse('2026-07-13T12:00:00+08:00'),
      );

      expect(multiple.drafts.map((draft) => draft.amountMinor), [65, 40]);
      expect(discounted.drafts.single.amountMinor, 150);
    },
  );

  test('never cuts an amount it cannot store as whole dollars', () async {
    for (final text in ['今天買珍奶 12.5', '今天買珍奶 12,50']) {
      final result = await repository.parseCapture(
        text,
        referenceTime: DateTime.parse('2026-07-13T12:00:00+08:00'),
      );
      final draft = result.drafts.single;
      expect(draft.amountMinor, isNull, reason: text);
      expect(draft.missingFields, contains('amountMinor'), reason: text);
    }
    final grouped = await repository.parseCapture(
      '今天買耳機 1,250',
      referenceTime: DateTime.parse('2026-07-13T12:00:00+08:00'),
    );
    expect(grouped.drafts.single.amountMinor, 1250);
  });

  test('refuses amounts and splits the account API would refuse', () async {
    final draft = (await repository.parseCapture(
      '今天買珍奶 75',
      referenceTime: DateTime.parse('2026-07-13T12:00:00+08:00'),
    )).drafts.single;
    final event = (await repository.listMoneyEvents()).first;
    for (final bad in [
      draft.copyWith(amountMinor: 0),
      draft.copyWith(amountMinor: 100000001),
      draft.copyWith(
        amountMinor: 1,
        split: const SplitDetails(participants: 3, userShareMinor: 0),
      ),
    ]) {
      await expectLater(
        repository.saveDraft(bad, idempotencyKey: 'bad'),
        throwsFormatException,
      );
      await expectLater(
        repository.updateMoneyEvent(event.id, bad),
        throwsFormatException,
      );
    }
  });

  test('resolves yesterday from the provided reference time', () async {
    final result = await repository.parseCapture(
      '昨天晚餐 180',
      referenceTime: DateTime.parse('2026-07-13T12:00:00+08:00'),
    );

    expect(result.drafts.single.occurredAt.day, 12);
  });

  test(
    'does not retain a selected micro-lesson action in a new guest session',
    () async {
      final lesson = await repository.generateLesson();
      await repository.completeLesson(lesson, lesson.options.first);

      final reloaded = await GuestRepository.create(now: () => fixedNow);
      final persisted = await reloaded.generateLesson();

      expect(persisted.selectedOption, isNull);
    },
  );

  test(
    'builds analysis from confirmed need and want classifications',
    () async {
      final insights = await repository.getInsights();

      expect(insights.monthlyCashflow, hasLength(6));
      expect(insights.wantMinor, greaterThan(0));
      expect(insights.summary, contains('想要'));
      expect(
        insights.notices.any((notice) => notice.kind == InsightKind.saving),
        isTrue,
      );
    },
  );

  for (final (day, text) in [(30, '今天續訂'), (31, '明天續訂')]) {
    test('the renewal notice names the Taipei day: $text', () async {
      await repository.createSubscription(
        SubscriptionInput(
          name: '合成影音',
          amountMinor: 1,
          billingCycle: BillingCycle.monthly,
          anchorDate: DateTime(2026, 8, day),
        ),
        idempotencyKey: 'renewal-$day',
      );
      final insights = await repository.getInsights();
      expect(insights.notices.first.message, contains('合成影音$text'));
    });
  }

  test(
    'simulates three versioned paths with visible risk differences',
    () async {
      final simulation = await repository.simulateInvestments(
        initialAmountMinor: 4200,
        monthlyContributionMinor: 500,
        years: 10,
      );

      expect(simulation.scenarios, hasLength(3));
      expect(simulation.assumptionVersion, 'education-scenarios-2026-07-v1');
      expect(
        simulation.scenarios
            .firstWhere(
              (scenario) => scenario.id == InvestmentScenarioId.highRisk,
            )
            .maxDrawdownPercent,
        greaterThan(0),
      );
      expect(simulation.disclaimer, contains('不是即時行情'));
    },
  );

  test('tailors the learning plan to a parent companion role', () async {
    final profile = await repository.getProfile();
    await repository.updateProfile(
      UserProfile(
        userId: profile.userId,
        accountRole: AccountRole.parent,
        monthlyBudgetMinor: profile.monthlyBudgetMinor,
        weeklyBudgetMinor: profile.weeklyBudgetMinor,
        goalName: profile.goalName,
        goalTargetMinor: profile.goalTargetMinor,
        goalSavedMinor: profile.goalSavedMinor,
        goalDate: profile.goalDate,
      ),
    );

    final plan = await repository.getLearningPlan();

    expect(plan.title, contains('親子'));
    expect(plan.modules.map((module) => module.id), contains('compound'));
  });

  test(
    'uses saved money for an idempotent virtual investment practice',
    () async {
      final initial = await repository.getInvestmentLab();
      final bought = await repository.placeInvestmentOrder(
        symbol: '0050',
        side: InvestmentOrderSide.buy,
        quantity: 2,
        idempotencyKey: 'guest-buy-0050',
      );
      final repeated = await repository.placeInvestmentOrder(
        symbol: '0050',
        side: InvestmentOrderSide.buy,
        quantity: 2,
        idempotencyKey: 'guest-buy-0050',
      );

      expect(initial.startingCashMinor, 4200);
      expect(initial.market.isFallback, isTrue);
      expect(bought.holdings.single, isA<VirtualHolding>());
      expect(bought.holdings.single.quantity, 2);
      expect(repeated.orders, hasLength(1));
    },
  );

  test('rejects selling more than the virtual holding', () async {
    await expectLater(
      repository.placeInvestmentOrder(
        symbol: '0050',
        side: InvestmentOrderSide.sell,
        quantity: 1,
        idempotencyKey: 'guest-sell-too-much',
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('returns a versioned market event card', () async {
    final event = await repository.rollInvestmentDice(rollIndex: 0);

    expect(event.deckVersion, 'investment-lab-events-v1');
    expect(event.practicePrompt, isNotEmpty);
    expect(event.disclaimer, contains('不是市場預測'));
  });

  test('guest simulation matches the calibrated backend path', () async {
    // Same figures as backend/test for 300 a month over 3 years from zero.
    final simulation = await repository.simulateInvestments(
      initialAmountMinor: 0,
      monthlyContributionMinor: 300,
      years: 3,
    );
    expect(simulation.scenarios.map((s) => s.principalMinor), [
      10800,
      10800,
      10800,
    ]);
    expect(simulation.scenarios.map((s) => s.endingBalanceMinor), [
      11054,
      11934,
      13493,
    ]);
    expect(simulation.scenarios.map((s) => s.maxDrawdownPercent), [
      0,
      2.4,
      8.6,
    ]);
  });
}
