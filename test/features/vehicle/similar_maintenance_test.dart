import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_documents.dart';
import 'package:xloop_invoice/features/vehicle/domain/similar_maintenance.dart';

void main() {
  final record = MaintenanceRecord(
    date: DateTime(2026, 12, 20, 9),
    mileage: 50000,
    serviceType: 'Engine Oil',
    serviceProvider: 'Al Noor Garage',
  );

  MaintenanceRecord? find({
    String type = 'Engine Oil',
    String workshop = 'Al Noor Garage',
    int odometer = 50000,
    DateTime? date,
    List<MaintenanceRecord>? history,
  }) => findSimilarMaintenance(
    history ?? [record],
    type: type,
    workshop: workshop,
    odometer: odometer,
    date: date ?? DateTime(2026, 12, 20, 18),
  );

  test('the same job on the same day matches, whatever the time or case', () {
    expect(find(), record);
    expect(find(type: 'engine  oil', workshop: 'al noor garage '), record);
  });

  test('any different detail is a different job', () {
    expect(find(type: 'Gear Oil'), isNull);
    expect(find(workshop: 'Other Garage'), isNull);
    expect(find(odometer: 50001), isNull);
    expect(find(date: DateTime(2026, 12, 21)), isNull);
  });

  test('a service whose alert was extended still matches', () {
    final extended = record.copyWith(isExtended: true);
    expect(find(history: [extended]), extended);
  });

  test('the log entry for an extension is not a service', () {
    final log = record.copyWith(serviceType: 'Extension: Engine Oil');
    expect(find(history: [log]), isNull);
  });
}
