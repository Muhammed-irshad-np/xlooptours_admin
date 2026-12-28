import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/maintenance_alert_id.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/maintenance_type_entity.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_documents.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_entity.dart';
import 'package:xloop_invoice/features/vehicle/presentation/widgets/maintenance_log_tracking.dart';

void main() {
  const types = [
    MaintenanceTypeEntity(
      id: 't',
      name: 'test car',
      suvIntervalKm: 100,
      sedanIntervalKm: 100,
    ),
  ];
  final service = MaintenanceRecord(
    date: DateTime(2026, 12, 10, 17, 20),
    mileage: 20650,
    serviceType: 'test car',
  );
  final extension = MaintenanceRecord(
    date: DateTime(2026, 12, 10, 2, 52, 3),
    mileage: 20620,
    serviceType: 'Extension: test car',
  );
  final vehicle = VehicleEntity(
    id: 'mustang',
    make: 'Ford',
    model: 'Mustang',
    year: 2024,
    color: 'Red',
    plateNumber: '1234 AZA',
    type: 'Sedan',
    maintenanceHistory: [
      MaintenanceRecord(
        date: DateTime(2026, 12, 1),
        mileage: 20500,
        serviceType: 'test car',
      ),
      extension,
      service,
    ],
    tafweeds: [
      TafweedRecord(
        driverId: 'd1',
        issuedDate: DateTime(2026, 11, 1),
        expiryDate: DateTime(2027, 11, 1),
      ),
    ],
  );

  MaintenanceLogTracking? resolve(String title, String message, DateTime at) =>
      MaintenanceLogTracking.resolve(
        title: title,
        message: message,
        timestamp: at,
        vehicle: vehicle,
        types: types,
        driverNameOf: (id) => id == 'd1' ? 'Afsal Abdul Jabbar' : null,
      );

  test('an older "Maintenance Added" entry finds its record by type and km', () {
    final t = resolve(
      'Maintenance Added',
      'Maintenance added for Ford Mustang (1234 AZA): test car, '
          'Service Odometer: 20,650 km.',
      DateTime(2026, 12, 10, 17, 24),
    )!;
    expect(t.fromMessage, isFalse);
    expect(t.driverName, 'Afsal Abdul Jabbar');
    expect(t.alertIds, [MaintenanceAlertId.of('mustang', service)]);
  });

  test('a service dated after its log entry is still found by type and km', () {
    final t = resolve(
      'Maintenance Updated',
      'test car maintenance completed for 1234 AZA — Cost: SAR 677.00, '
          'Service Odometer: 20,650 km.',
      // Logged a week before the service date typed in.
      DateTime(2026, 12, 3, 19, 5),
    )!;
    expect(t.alertIds, [MaintenanceAlertId.of('mustang', service)]);
  });

  test('an older "Alert Extended" entry finds the extension saved with it', () {
    final t = resolve(
      'Alert Extended',
      'Maintenance alert for test car on vehicle Ford Mustang (1234 AZA) '
          'extended by 10 km.',
      DateTime(2026, 12, 10, 2, 52, 5),
    )!;
    // The extension belongs to the Dec 1 service before it.
    expect(t.alertIds, [
      MaintenanceAlertId.of('mustang', vehicle.maintenanceHistory!.first),
    ]);
    expect(t.driverName, 'Afsal Abdul Jabbar');
  });

  test('no ID is guessed when nothing matches', () {
    final t = resolve(
      'Alert Extended',
      'Maintenance alert for test car extended by 10 km.',
      DateTime(2026, 12, 12),
    )!;
    expect(t.alertIds, isEmpty);
    expect(t.driverName, 'Afsal Abdul Jabbar');
  });

  test('a newer entry is read from its own message', () {
    final t = resolve(
      'Maintenance Added',
      'Maintenance added for Ford Mustang (1234 AZA): test car, Service '
          'Odometer: 20,650 km, Driver: Mohd. Ali, Alert ID: MA-7K3F9Q, '
          'Closes alert: MA-P4XH2D.',
      DateTime(2026, 12, 24),
    )!;
    expect(t.fromMessage, isTrue);
    expect(t.driverName, 'Mohd. Ali');
    expect(t.alertIds, ['MA-7K3F9Q']);
  });

  test('other log entries are left alone', () {
    expect(
      resolve('Employee Added', 'Employee X has been added.', DateTime(2026)),
      isNull,
    );
  });
}
