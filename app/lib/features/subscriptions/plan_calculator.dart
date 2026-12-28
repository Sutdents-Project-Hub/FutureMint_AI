import '../../core/models.dart';
import '../../shared/amount_input.dart';

/// The trial accepts every amount a subscription can have. Yearly totals stay
/// well inside exact integer range, including Flutter Web's JS numbers.
const maxPlanPriceMinor = maxAmountMinor;
const minPlanPeople = 1;
const maxPlanPeople = 20;

/// Integer division rounding half away from zero.
int roundedDivide(int numerator, int denominator) {
  assert(denominator > 0);
  final half = denominator ~/ 2;
  return numerator >= 0
      ? (numerator + half) ~/ denominator
      : -((-numerator + half) ~/ denominator);
}

/// What a plan costs per year, in whole NT$.
int yearlyCostMinor(int amountMinor, BillingCycle cycle) =>
    cycle == BillingCycle.yearly ? amountMinor : amountMinor * 12;

/// A plan's cost per month, in whole NT$, rounded half up.
int monthlyCostMinor(int amountMinor, BillingCycle cycle) =>
    roundedDivide(yearlyCostMinor(amountMinor, cycle), 12);

enum PlanVerdict { cheaper, same, pricier }

/// Your cost today next to your cost on a plan you typed in yourself.
class PlanComparison {
  const PlanComparison({
    required this.currentMonthlyMinor,
    required this.currentYearlyMinor,
    required this.newMonthlyMinor,
    required this.newYearlyMinor,
  });

  final int currentMonthlyMinor;
  final int currentYearlyMinor;
  final int newMonthlyMinor;
  final int newYearlyMinor;

  /// Positive when the new plan costs more.
  int get monthlyDifferenceMinor => newMonthlyMinor - currentMonthlyMinor;
  int get yearlyDifferenceMinor => newYearlyMinor - currentYearlyMinor;

  PlanVerdict get verdict => yearlyDifferenceMinor < 0
      ? PlanVerdict.cheaper
      : yearlyDifferenceMinor > 0
      ? PlanVerdict.pricier
      : PlanVerdict.same;
}

/// Compares what you pay now with a typed-in plan, using integers only.
///
/// [currentAmountMinor] is already your own share per [currentCycle].
/// [newPriceMinor] is the plan's full price per [newCycle], split between
/// [people]. Throws [ArgumentError] for values outside the supported range.
PlanComparison comparePlan({
  required int currentAmountMinor,
  required BillingCycle currentCycle,
  required int newPriceMinor,
  required BillingCycle newCycle,
  required int people,
}) {
  if (currentAmountMinor < 0 || currentAmountMinor > maxPlanPriceMinor) {
    throw ArgumentError.value(currentAmountMinor, 'currentAmountMinor');
  }
  if (newPriceMinor < 0 || newPriceMinor > maxPlanPriceMinor) {
    throw ArgumentError.value(newPriceMinor, 'newPriceMinor');
  }
  if (people < minPlanPeople || people > maxPlanPeople) {
    throw ArgumentError.value(people, 'people');
  }
  final currentYearly = yearlyCostMinor(currentAmountMinor, currentCycle);
  final newYearlyTotal = yearlyCostMinor(newPriceMinor, newCycle);
  return PlanComparison(
    currentMonthlyMinor: roundedDivide(currentYearly, 12),
    currentYearlyMinor: currentYearly,
    // Each figure rounds once from the exact fraction, not from the other.
    newMonthlyMinor: roundedDivide(newYearlyTotal, people * 12),
    newYearlyMinor: roundedDivide(newYearlyTotal, people),
  );
}
