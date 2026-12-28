import 'package:flutter_test/flutter_test.dart';
import 'package:futuremint_app/core/models.dart';
import 'package:futuremint_app/features/subscriptions/plan_calculator.dart';
import 'package:futuremint_app/shared/amount_input.dart';
import 'package:futuremint_app/shared/date_text.dart' show daysUntil;

PlanComparison compare({
  int current = 390,
  BillingCycle currentCycle = BillingCycle.monthly,
  required int price,
  BillingCycle cycle = BillingCycle.monthly,
  int people = 1,
}) => comparePlan(
  currentAmountMinor: current,
  currentCycle: currentCycle,
  newPriceMinor: price,
  newCycle: cycle,
  people: people,
);

void main() {
  group('roundedDivide', () {
    test('rounds half away from zero', () {
      expect(roundedDivide(10, 4), 3); // 2.5
      expect(roundedDivide(9, 4), 2); // 2.25
      expect(roundedDivide(0, 7), 0);
      expect(roundedDivide(-10, 4), -3);
      expect(roundedDivide(-9, 4), -2);
    });
  });

  group('yearly to monthly', () {
    test('divides evenly', () {
      expect(monthlyCostMinor(1200, BillingCycle.yearly), 100);
      expect(monthlyCostMinor(390, BillingCycle.monthly), 390);
    });

    test('rounds a remainder to the nearest dollar', () {
      expect(monthlyCostMinor(1000, BillingCycle.yearly), 83); // 83.33
      expect(monthlyCostMinor(1002, BillingCycle.yearly), 84); // 83.5
      expect(monthlyCostMinor(5, BillingCycle.yearly), 0); // 0.42
    });

    test('a year of monthly payments is twelve payments', () {
      expect(yearlyCostMinor(390, BillingCycle.monthly), 4680);
      expect(yearlyCostMinor(4680, BillingCycle.yearly), 4680);
    });
  });

  group('comparePlan', () {
    test('a cheaper plan saves money every month and year', () {
      final result = compare(price: 300);
      expect(result.currentMonthlyMinor, 390);
      expect(result.newMonthlyMinor, 300);
      expect(result.monthlyDifferenceMinor, -90);
      expect(result.yearlyDifferenceMinor, -1080);
      expect(result.verdict, PlanVerdict.cheaper);
    });

    test('a pricier plan costs more', () {
      final result = compare(price: 490);
      expect(result.monthlyDifferenceMinor, 100);
      expect(result.yearlyDifferenceMinor, 1200);
      expect(result.verdict, PlanVerdict.pricier);
    });

    test('the same price is the same', () {
      final result = compare(price: 390);
      expect(result.monthlyDifferenceMinor, 0);
      expect(result.yearlyDifferenceMinor, 0);
      expect(result.verdict, PlanVerdict.same);
    });

    test('a yearly plan is compared per month and per year', () {
      final result = compare(price: 3600, cycle: BillingCycle.yearly);
      expect(result.newMonthlyMinor, 300);
      expect(result.newYearlyMinor, 3600);
      expect(result.yearlyDifferenceMinor, 3600 - 4680);
    });

    test('a yearly current plan compares against a monthly one', () {
      final same = compare(
        current: 1200,
        currentCycle: BillingCycle.yearly,
        price: 100,
      );
      expect(same.currentMonthlyMinor, 100);
      expect(same.verdict, PlanVerdict.same); // 100 * 12 = 1200
      final pricier = compare(
        current: 1200,
        currentCycle: BillingCycle.yearly,
        price: 120,
      );
      expect(pricier.monthlyDifferenceMinor, 20);
      expect(pricier.yearlyDifferenceMinor, 240);
    });

    test('splitting divides the price between people', () {
      // 390 / 4 people = 97.5 a month, which shows as 98.
      final result = compare(price: 390, people: 4);
      expect(result.newYearlyMinor, 1170);
      expect(result.newMonthlyMinor, 98);
      expect(result.yearlyDifferenceMinor, 1170 - 4680);
    });

    test('splitting that does not divide evenly rounds once, per year', () {
      final result = compare(price: 100, people: 3, current: 0);
      expect(result.newYearlyMinor, 400);
      expect(result.newMonthlyMinor, 33);
    });

    test('a free plan saves the whole current cost', () {
      final result = compare(price: 0);
      expect(result.newMonthlyMinor, 0);
      expect(result.monthlyDifferenceMinor, -390);
      expect(result.yearlyDifferenceMinor, -4680);
      expect(result.verdict, PlanVerdict.cheaper);
    });

    test('a free current plan can only get pricier or stay free', () {
      expect(compare(current: 0, price: 0).verdict, PlanVerdict.same);
      expect(compare(current: 0, price: 50).verdict, PlanVerdict.pricier);
    });

    test('the largest accepted price stays exact', () {
      final result = compare(
        current: 1,
        price: maxPlanPriceMinor,
        cycle: BillingCycle.yearly,
      );
      expect(result.newYearlyMinor, maxPlanPriceMinor);
      expect(result.yearlyDifferenceMinor, maxPlanPriceMinor - 12);
    });

    test('rejects values outside the supported range', () {
      expect(() => compare(price: maxPlanPriceMinor + 1), throwsArgumentError);
      expect(() => compare(price: -1), throwsArgumentError);
      expect(() => compare(price: 100, people: 0), throwsArgumentError);
      expect(
        () => compare(price: 100, people: maxPlanPeople + 1),
        throwsArgumentError,
      );
      expect(() => compare(current: -5, price: 100), throwsArgumentError);
    });
  });

  group('parseTwd', () {
    test('accepts whole numbers, spaces and thousand separators', () {
      expect(parseTwd('300'), 300);
      expect(parseTwd(' 1,200 '), 1200);
      expect(parseTwd('0'), 0);
      expect(parseTwd('007'), 7);
    });

    test('rejects empty, decimals, signs and text', () {
      expect(parseTwd(''), isNull);
      expect(parseTwd('   '), isNull);
      expect(parseTwd('12.5'), isNull);
      expect(parseTwd('-5'), isNull);
      expect(parseTwd('abc'), isNull);
      expect(parseTwd('1e5'), isNull);
      expect(parseTwd('0x100'), isNull);
      expect(parseTwd('12,50'), isNull);
      expect(parseTwd('1,2000'), isNull);
    });

    test('rejects oversized numbers without overflowing', () {
      expect(parseTwd('$maxPlanPriceMinor'), maxPlanPriceMinor);
      expect(parseTwd('${maxPlanPriceMinor + 1}'), isNull);
      expect(parseTwd('99999999999999999999999'), isNull);
    });
  });

  test('daysUntil counts calendar days', () {
    final now = DateTime.parse('2026-12-28T23:59:00+08:00');
    expect(daysUntil(DateTime(2026, 12, 28), now), 0);
    expect(daysUntil(DateTime(2026, 12, 29, 0, 1), now), 1);
    expect(daysUntil(DateTime(2027, 1, 31), now), 34);
    expect(daysUntil(DateTime(2026, 12, 25), now), -3);
  });

  test('daysUntil follows the Taipei date, not the device date', () {
    // 00:01 on 1 January in Taipei is still 31 December in UTC.
    final now = DateTime.parse('2026-12-31T16:01:00Z');
    expect(daysUntil(DateTime(2027, 1, 1), now), 0);
  });

  test('monthly and yearly figures round once from the exact share', () {
    final result = comparePlan(
      currentAmountMinor: 100,
      currentCycle: BillingCycle.monthly,
      newPriceMinor: 58,
      newCycle: BillingCycle.monthly,
      people: 13,
    );
    expect(result.newMonthlyMinor, 4);
    expect(result.newYearlyMinor, 54);
  });
}
