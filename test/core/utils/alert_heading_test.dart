import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/core/utils/alert_heading.dart';

void main() {
  test('names the vehicle and plate after the alert type', () {
    final label = vehicleHeadingLabel(
      make: 'Toyota',
      model: 'Hiace',
      plateNumber: '1234 ABC',
    );
    expect(
      alertHeading('Vehicle Insurance Expired', label),
      'Vehicle Insurance Expired – Toyota Hiace (1234 ABC)',
    );
  });

  test('blank vehicle parts leave no gaps or empty brackets', () {
    expect(
      vehicleHeadingLabel(make: 'Toyota', model: ' ', plateNumber: ''),
      'Toyota',
    );
    expect(
      vehicleHeadingLabel(make: '', model: '', plateNumber: '1234 ABC'),
      '1234 ABC',
    );
  });

  test('names the employee, and keeps the plain heading without a name', () {
    expect(alertHeading('Iqama Expired', 'Ali Khan '), 'Iqama Expired – Ali Khan');
    expect(alertHeading('Iqama Expired', ' '), 'Iqama Expired');
  });
}
