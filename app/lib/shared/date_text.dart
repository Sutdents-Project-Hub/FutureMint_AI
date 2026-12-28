DateTime toTaipeiTime(DateTime value) =>
    value.toUtc().add(const Duration(hours: 8));

DateTime dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

/// Today's calendar date in Taipei, whatever the device time zone is.
DateTime taipeiToday([DateTime? now]) =>
    dateOnly(toTaipeiTime(now ?? DateTime.now()));

/// The same day one month or one year later, kept inside the target month.
DateTime nextBillingDay(DateTime day, {required bool yearly}) {
  final month = day.month + (yearly ? 12 : 1);
  final lastDay = DateTime(day.year, month + 1, 0).day;
  return DateTime(day.year, month, day.day < lastDay ? day.day : lastDay);
}

DateTime clampPickerDate(
  DateTime value, {
  required DateTime firstDate,
  required DateTime lastDate,
}) {
  final candidate = dateOnly(value);
  final first = dateOnly(firstDate);
  final last = dateOnly(lastDate);
  if (candidate.isBefore(first)) return first;
  if (candidate.isAfter(last)) return last;
  return candidate;
}

/// A calendar date as shown in the app: 2027/6/30.
String formatDay(DateTime day) => '${day.year}/${day.month}/${day.day}';

String formatTaipeiDateTime(DateTime value, {bool includeYear = false}) {
  final taipei = toTaipeiTime(value);
  final time =
      '${taipei.hour.toString().padLeft(2, '0')}:${taipei.minute.toString().padLeft(2, '0')}';
  return includeYear
      ? '${taipei.year}/${taipei.month}/${taipei.day} $time'
      : '${taipei.month}/${taipei.day} $time';
}

String formatTaipeiMonthDay(DateTime value) {
  final taipei = toTaipeiTime(value);
  return '${taipei.month} 月 ${taipei.day} 日';
}

/// Whole days from Taipei's date at [now] to the calendar date [next].
/// Negative when overdue.
int daysUntil(DateTime next, DateTime now) {
  final today = taipeiToday(now);
  return DateTime.utc(
    next.year,
    next.month,
    next.day,
  ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
}
