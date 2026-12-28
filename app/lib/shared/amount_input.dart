/// Largest amount the service stores, in whole NT$.
const maxAmountMinor = 100000000;

final _wholeAmount = RegExp(r'^(\d{1,9}|\d{1,3}(,\d{3}){1,2})$');

/// Parses a typed whole-dollar amount: plain digits, or digits grouped in
/// threes. Anything else ("12,50", "0x100", "1.5") is null, never a guess.
int? parseTwd(String text) {
  final trimmed = text.trim();
  if (!_wholeAmount.hasMatch(trimmed)) return null;
  final value = int.parse(trimmed.replaceAll(',', ''));
  return value > maxAmountMinor ? null : value;
}
