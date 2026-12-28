import 'package:flutter/widgets.dart';

/// Keeps the last two characters of a Chinese sentence from wrapping alone:
/// a word joiner forbids a break in front of them. Trailing punctuation never
/// starts a line anyway, so it is left out of the count.
String noOrphan(String text) {
  final chars = text.characters.toList();
  var end = chars.length;
  while (end > 0 && '。，、！？；：.,!?'.contains(chars[end - 1])) {
    end--;
  }
  if (end < 8) return text;
  return [
    ...chars.take(end - 2),
    '\u2060',
    chars[end - 2],
    '\u2060',
    ...chars.skip(end - 1),
  ].join();
}
