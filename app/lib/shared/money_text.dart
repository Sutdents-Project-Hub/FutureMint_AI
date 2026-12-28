import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

final _integer = NumberFormat.decimalPattern('zh_TW');

/// Formats a whole-dollar amount. The sign always precedes the currency.
String formatTwd(int amountMinor, {bool showPlus = false}) {
  final sign = amountMinor < 0 ? '-' : (showPlus && amountMinor > 0 ? '+' : '');
  return '${sign}NT\$ ${_integer.format(amountMinor.abs())}';
}

class MoneyText extends StatelessWidget {
  const MoneyText(
    this.amountMinor, {
    super.key,
    this.style,
    this.semanticLabel,
    this.showPlus = false,
  });

  final int amountMinor;
  final TextStyle? style;
  final String? semanticLabel;
  final bool showPlus;

  // A cut-off amount is a wrong amount: it shrinks to fit instead.
  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: AlignmentDirectional.centerStart,
    child: Text(
      formatTwd(amountMinor, showPlus: showPlus),
      semanticsLabel: semanticLabel ?? '${_integer.format(amountMinor)} 元',
      maxLines: 1,
      softWrap: false,
      style:
          style?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]) ??
          const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
    ),
  );
}
