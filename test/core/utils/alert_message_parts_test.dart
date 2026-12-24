import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/core/utils/alert_message_parts.dart';

void main() {
  test('splits the alert ID and driver off a maintenance alert', () {
    final parts = splitAlertTracking(
      'Chevrolet Suburban (8946 EGR): last serviced at 71812 km, due at '
      '81812 km — 3188 km overdue (current: 85000 km) • Alert ID: MA-4TSD4A '
      '• Driver: Hilal K',
    );
    expect(parts.body, endsWith('(current: 85000 km)'));
    expect(parts.tracking, 'Alert ID: MA-4TSD4A • Driver: Hilal K');
  });

  test('a driver-only tail is split too', () {
    final parts = splitAlertTracking('Due soon • Driver: No driver assigned');
    expect(parts.body, 'Due soon');
    expect(parts.tracking, 'Driver: No driver assigned');
  });

  test('other alerts are left whole', () {
    final parts = splitAlertTracking("Vehicle 567 LOP's Insurance expired.");
    expect(parts.body, "Vehicle 567 LOP's Insurance expired.");
    expect(parts.tracking, isNull);
  });
}
