import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/odometer_policy.dart';

void main() {
  String? check(String? typed, {int? last = 50000}) =>
      OdometerPolicy.serviceOdometerError(typed, last: last);

  test('empty, zero and text are refused, with or without a last reading', () {
    for (final last in [null, 0, 50000]) {
      expect(check(null, last: last), 'Required');
      expect(check('', last: last), 'Required');
      expect(check('0', last: last), 'Must be more than 0 km');
      expect(check('000', last: last), 'Must be more than 0 km');
      expect(check('abc', last: last), 'Invalid');
    }
  });

  test('a late bill up to 5000 km below the last reading is allowed', () {
    expect(check('45000'), isNull);
    expect(check('44999'), contains('below last (50000 km)'));
  });

  test('a normal reading is allowed', () {
    expect(check('50500'), isNull);
    expect(check('1', last: null), isNull);
  });
}
