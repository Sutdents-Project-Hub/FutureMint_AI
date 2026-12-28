import 'package:shared_preferences/shared_preferences.dart';

abstract final class AiNoticePrefs {
  static String giftSeenKey(String accountId) =>
      'futuremint.ai-gift-seen.v1.${Uri.encodeComponent(accountId)}';

  static String chatGptFirstConnectKey(String accountId) =>
      'futuremint.ai-chatgpt-connected-seen.v1.${Uri.encodeComponent(accountId)}';

  static Future<bool> hasSeenGiftNotice(
    String accountId, {
    SharedPreferences? preferences,
  }) async {
    final prefs = preferences ?? await SharedPreferences.getInstance();
    return prefs.getBool(giftSeenKey(accountId)) == true;
  }

  static Future<void> markGiftNoticeSeen(
    String accountId, {
    SharedPreferences? preferences,
  }) async {
    final prefs = preferences ?? await SharedPreferences.getInstance();
    await prefs.setBool(giftSeenKey(accountId), true);
  }

  static Future<bool> hasSeenChatGptFirstConnect(
    String accountId, {
    SharedPreferences? preferences,
  }) async {
    final prefs = preferences ?? await SharedPreferences.getInstance();
    return prefs.getBool(chatGptFirstConnectKey(accountId)) == true;
  }

  static Future<void> markChatGptFirstConnectSeen(
    String accountId, {
    SharedPreferences? preferences,
  }) async {
    final prefs = preferences ?? await SharedPreferences.getInstance();
    await prefs.setBool(chatGptFirstConnectKey(accountId), true);
  }

  static Future<void> clearForAccount(
    String accountId, {
    SharedPreferences? preferences,
  }) async {
    final prefs = preferences ?? await SharedPreferences.getInstance();
    await prefs.remove(giftSeenKey(accountId));
    await prefs.remove(chatGptFirstConnectKey(accountId));
  }
}
