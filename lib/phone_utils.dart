import 'package:phone_numbers_parser/phone_numbers_parser.dart';

/// Turns the many ways one number can be written (01712…, +880 1712-…,
/// 8801712…) into a single key, so calls, contacts and notes line up.
class NumberMatcher {
  NumberMatcher(this.country);

  /// Country assumed for numbers written without a country code.
  final IsoCode country;

  final _cache = <String, PhoneNumber?>{};

  PhoneNumber? _parse(String raw) => _cache.putIfAbsent(raw, () {
    try {
      final parsed = PhoneNumber.parse(raw, callerCountry: country);
      return parsed.isValid() ? parsed : null;
    } on Object {
      return null; // Short codes, USSD, alphanumeric senders.
    }
  });

  /// Same key == same phone line. Empty for private/unknown callers.
  String keyFor(String raw) =>
      _parse(raw)?.international ?? raw.replaceAll(RegExp(r'[^0-9*#]'), '');

  /// "+880 1628-318125", or the number as it came if it isn't a full one.
  String pretty(String raw) => _parse(raw)?.format() ?? raw;

  IsoCode? countryOf(String raw) => _parse(raw)?.isoCode;

  /// Digits for a chat link (country code first, no plus), or null when the
  /// number can't have a chat account, e.g. a short code.
  String? chatDigits(String raw) {
    final parsed = _parse(raw);
    if (parsed != null) return parsed.international.substring(1);
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    return raw.trim().startsWith('+') && digits.length >= 8 ? digits : null;
  }
}

/// The country most of the "+…" numbers belong to, or null if there are none.
IsoCode? mostCommonCountry(Iterable<String> numbers) {
  final counts = <IsoCode, int>{};
  for (final n in numbers) {
    if (!n.trim().startsWith('+')) continue;
    try {
      final p = PhoneNumber.parse(n);
      if (p.isValid()) counts.update(p.isoCode, (c) => c + 1, ifAbsent: () => 1);
    } on Object {
      continue;
    }
  }
  if (counts.isEmpty) return null;
  return counts.entries.reduce((a, b) => b.value > a.value ? b : a).key;
}

const _t9 = {
  'abc': '2', 'def': '3', 'ghi': '4', 'jkl': '5',
  'mno': '6', 'pqrs': '7', 'tuv': '8', 'wxyz': '9', //
};

/// "Rahim" -> "72446", for finding people by name on the keypad.
String toKeypadDigits(String text) {
  final out = StringBuffer();
  for (final ch in text.toLowerCase().split('')) {
    final hit = _t9.entries.where((e) => e.key.contains(ch));
    out.write(hit.isNotEmpty ? hit.first.value : ch);
  }
  return out.toString();
}

/// True when [typed] digits match the number, or the start of a word in [name].
bool keypadMatches(String typed, {required String name, required String number}) {
  final digits = typed.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return false;
  if (number.replaceAll(RegExp(r'\D'), '').contains(digits)) return true;
  return name.split(RegExp(r'\s+')).any((w) => toKeypadDigits(w).startsWith(digits));
}

String formatDuration(int seconds) {
  final h = seconds ~/ 3600, m = seconds % 3600 ~/ 60, s = seconds % 60;
  if (h > 0) return '${h}h ${m}m';
  if (m > 0) return '${m}m ${s}s';
  return '${s}s';
}
