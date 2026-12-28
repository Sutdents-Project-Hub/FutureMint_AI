import 'package:flutter/material.dart';

import '../core/models.dart';

String categoryLabel(MoneyCategory category) => switch (category) {
  MoneyCategory.food => '餐飲',
  MoneyCategory.transport => '交通',
  MoneyCategory.entertainment => '娛樂',
  MoneyCategory.education => '學習',
  MoneyCategory.shopping => '購物',
  MoneyCategory.income => '收入',
  MoneyCategory.subscription => '訂閱',
  MoneyCategory.other => '其他',
};

IconData categoryIcon(MoneyCategory category) => switch (category) {
  MoneyCategory.food => Icons.restaurant_rounded,
  MoneyCategory.transport => Icons.directions_bus_rounded,
  MoneyCategory.entertainment => Icons.sports_esports_rounded,
  MoneyCategory.education => Icons.menu_book_rounded,
  MoneyCategory.shopping => Icons.shopping_bag_rounded,
  MoneyCategory.income => Icons.savings_rounded,
  MoneyCategory.subscription => Icons.autorenew_rounded,
  MoneyCategory.other => Icons.receipt_long_rounded,
};

/// Base hue per category. Pair it with `IconTile`, which derives a readable
/// glyph and tinted background for both themes.
Color categoryColor(MoneyCategory category) => switch (category) {
  MoneyCategory.food => const Color(0xFFF08A3C),
  MoneyCategory.transport => const Color(0xFF3D9BE0),
  MoneyCategory.entertainment => const Color(0xFF9A6BEA),
  MoneyCategory.education => const Color(0xFF1FAE8E),
  MoneyCategory.shopping => const Color(0xFFE0A21B),
  MoneyCategory.income => const Color(0xFF26A269),
  MoneyCategory.subscription => const Color(0xFFE05B9F),
  MoneyCategory.other => const Color(0xFF7D8799),
};
