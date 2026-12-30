import 'package:calling_app/countries.dart';
import 'package:calling_app/device.dart';
import 'package:calling_app/phone_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_numbers_parser/phone_numbers_parser.dart';

void main() {
  final bd = NumberMatcher(IsoCode.BD);

  test('every way of writing a number gives the same key', () {
    for (final n in [
      '01712345678', '01712-345678', '+8801712345678', '+880 1712-345678',
      '8801712345678', '008801712345678', //
    ]) {
      expect(bd.keyFor(n), '+8801712345678', reason: n);
      expect(bd.chatDigits(n), '8801712345678', reason: n);
    }
  });

  test('foreign numbers keep their own country', () {
    expect(bd.chatDigits('+1 415 555 2671'), '14155552671');
    expect(bd.keyFor('+91 98765 43210'), '+919876543210');
  });

  test('short codes and USSD are kept apart and get no WhatsApp', () {
    for (final n in ['121', '999', '16247', '*121#']) {
      expect(bd.keyFor(n), n);
      expect(bd.chatDigits(n), isNull, reason: n);
    }
    expect(bd.keyFor(''), '');
  });

  test('country is guessed from saved international numbers', () {
    expect(
      mostCommonCountry(['01712345678', '+8801712345678', '+8801812345678', '+14155552671']),
      IsoCode.BD,
    );
    expect(mostCommonCountry(['01712345678']), isNull);
  });

  test('keypad finds people by number and by name', () {
    expect(keypadMatches('72', name: 'Abdul Rahim', number: '019'), isTrue);
    expect(keypadMatches('1712', name: 'X', number: '+880 1712-345678'), isTrue);
    expect(keypadMatches('99', name: 'Rahim', number: '01712'), isFalse);
    expect(keypadMatches('', name: 'Rahim', number: '01712'), isFalse);
  });

  test('USSD codes are dialed whole', () => expect(telUri('*121#'), 'tel:*121%23'));

  test('every listed country exists in the parser', () {
    for (final code in countryNames.keys) {
      expect(PhoneNumber(isoCode: IsoCode.values.byName(code), nsn: '').countryCode, isNotEmpty);
    }
  });

  test('durations', () {
    expect(formatDuration(45), '45s');
    expect(formatDuration(125), '2m 5s');
    expect(formatDuration(3720), '1h 2m');
  });
}
