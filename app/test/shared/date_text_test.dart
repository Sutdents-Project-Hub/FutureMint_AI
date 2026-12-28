import 'package:flutter_test/flutter_test.dart';
import 'package:futuremint_app/shared/date_text.dart';

void main() {
  test('formats API timestamps in Asia Taipei across a UTC date boundary', () {
    expect(
      formatTaipeiDateTime(
        DateTime.parse('2026-07-13T17:30:00Z'),
        includeYear: true,
      ),
      '2026/7/14 01:30',
    );
  });

  test('clamps an untrusted date into a picker range', () {
    final first = DateTime(2026, 1, 1);
    final last = DateTime(2026, 12, 31);

    expect(
      clampPickerDate(DateTime(2025), firstDate: first, lastDate: last),
      first,
    );
    expect(
      clampPickerDate(DateTime(2027), firstDate: first, lastDate: last),
      last,
    );
  });

  test('the next billing day stays inside the target month', () {
    DateTime next(DateTime day, {bool yearly = false}) =>
        nextBillingDay(day, yearly: yearly);
    expect(next(DateTime(2027, 1, 31)), DateTime(2027, 2, 28));
    expect(next(DateTime(2027, 12, 15)), DateTime(2028, 1, 15));
    expect(next(DateTime(2027, 1, 31), yearly: true), DateTime(2028, 1, 31));
    expect(next(DateTime(2028, 2, 29), yearly: true), DateTime(2029, 2, 28));
  });

  test('today is the Taipei date', () {
    expect(
      taipeiToday(DateTime.parse('2028-02-28T16:00:00Z')),
      DateTime(2028, 2, 29),
    );
  });
}
