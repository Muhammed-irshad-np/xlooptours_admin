import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/core/utils/phone_length.dart';

void main() {
  const valid = {
    '+966': '501234567',
    '+973': '33123456',
    '+971': '501234567',
    '+974': '33123456',
    '+968': '92123456',
    '+965': '50012345',
    '+91': '9812345678',
  };

  for (final MapEntry(key: code, value: number) in valid.entries) {
    test('$code: right length passes, longer and shorter do not', () {
      expect(phoneLengthError(code, number), isNull);
      expect(phoneLengthError(code, '0$number'), isNull);
      expect(phoneLengthError(code, '${number}12'), contains('too long'));
      expect(
        phoneLengthError(code, number.substring(2)),
        contains('too short'),
      );
    });
  }

  test('the message says what is expected', () {
    expect(
      phoneLengthError('+966', '5012'),
      'Number is too short: enter 9 digits for Saudi Arabia',
    );
  });

  test('other codes only get the international limits', () {
    expect(phoneLengthError('+44', '7911123456'), isNull);
    expect(phoneLengthError('+44', '123'), contains('6 to 14 digits'));
  });

  test('the leading 0 goes only where it is not part of the number', () {
    expect(withoutLeadingZero('+966', '0501234567'), '501234567');
    expect(withoutLeadingZero('+966', '501234567'), '501234567');
    expect(withoutLeadingZero('+39', '0612345678'), '0612345678');
  });
}
