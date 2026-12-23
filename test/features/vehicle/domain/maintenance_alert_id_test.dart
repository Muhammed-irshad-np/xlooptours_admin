import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/features/vehicle/data/models/vehicle_model.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/maintenance_alert_id.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/maintenance_type_entity.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_documents.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_entity.dart';
import 'package:xloop_invoice/features/vehicle/domain/repositories/vehicle_repository.dart';
import 'package:xloop_invoice/features/vehicle/domain/usecases/extend_vehicle_maintenance_usecase.dart';
import 'package:xloop_invoice/features/vehicle/domain/usecases/get_vehicle_maintenance_alerts_usecase.dart';

class _JsonRepo implements VehicleRepository {
  Map<String, dynamic> doc;
  _JsonRepo(VehicleEntity v) : doc = VehicleModel.fromEntity(v).toJson();

  VehicleEntity get stored => VehicleModel.fromJson(doc);

  @override
  Future<VehicleEntity> modifyVehicle(
    String vehicleId,
    VehicleEntity Function(VehicleEntity latest) change,
  ) async {
    final updated = change(stored);
    doc = VehicleModel.fromEntity(updated).toJson();
    return stored;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const oil = MaintenanceTypeEntity(
    id: 'oil',
    name: 'Engine Oil',
    suvIntervalKm: 5000,
    sedanIntervalKm: 5000,
  );

  VehicleEntity vehicle({
    List<MaintenanceRecord>? history,
    List<TafweedRecord>? tafweeds,
    List<TafweedRecord>? tafweedHistory,
  }) => VehicleEntity(
    id: 'veh1',
    make: 'Toyota',
    model: 'Camry',
    year: 2022,
    color: 'White',
    plateNumber: 'ABC 123',
    type: 'Sedan',
    currentOdometer: 16000,
    maintenanceHistory: history,
    tafweeds: tafweeds,
    tafweedHistory: tafweedHistory,
  );

  final service = MaintenanceRecord(
    date: DateTime(2026, 11, 1),
    mileage: 10000,
    serviceType: 'Engine Oil',
  );

  group('MaintenanceAlertId', () {
    test('generates MA- plus six unambiguous characters', () {
      final id = MaintenanceAlertId.generate();
      expect(id, matches(RegExp(r'^MA-[2-9A-HJ-NP-Z]{6}$')));
    });

    test('prefers the stored ID', () {
      final r = service.copyWith(alertId: 'MA-STORED');
      expect(MaintenanceAlertId.of('veh1', r), 'MA-STORED');
    });

    test('derives the same ID for an older record every time', () {
      final a = MaintenanceAlertId.of('veh1', service);
      final b = MaintenanceAlertId.of('veh1', service.copyWith());
      expect(a, b);
      expect(a, matches(RegExp(r'^MA-[2-9A-HJ-NP-Z]{6}$')));
      expect(MaintenanceAlertId.of('veh2', service), isNot(a));
    });

    test('survives a JSON round trip with driver fields', () {
      final r = service.copyWith(
        alertId: 'MA-ABCDEF',
        closesAlertId: 'MA-ZZZZZZ',
        driverId: 'd1',
        driverName: 'Ali',
      );
      final back = VehicleModel.fromJson(
        VehicleModel.fromEntity(vehicle(history: [r])).toJson(),
      ).maintenanceHistory!.single;
      expect(back.alertId, 'MA-ABCDEF');
      expect(back.closesAlertId, 'MA-ZZZZZZ');
      expect(back.driverId, 'd1');
      expect(back.driverName, 'Ali');
    });
  });

  group('driverIdAt', () {
    final old = TafweedRecord(
      driverId: 'old',
      issuedDate: DateTime(2026, 1, 1),
      expiryDate: DateTime(2026, 6, 30),
    );
    final current = TafweedRecord(
      driverId: 'new',
      issuedDate: DateTime(2026, 7, 1),
      expiryDate: DateTime(2026, 9, 30),
    );
    final v = vehicle(tafweeds: [current], tafweedHistory: [old]);

    test('picks the tafweed that covered the date', () {
      expect(v.driverIdAt(DateTime(2026, 3, 15)), 'old');
      expect(v.driverIdAt(DateTime(2026, 8, 1)), 'new');
    });

    test('keeps the current driver after an unrenewed tafweed expires', () {
      expect(v.driverIdAt(DateTime(2026, 12, 1)), 'new');
    });

    test('names nobody before the first tafweed', () {
      expect(v.driverIdAt(DateTime(2025, 12, 1)), isNull);
    });
  });

  test('alert and its extension share one alert ID', () async {
    final repo = _JsonRepo(
      vehicle(history: [service.copyWith(alertId: 'MA-OPEN01')]),
    );

    final alert = GetVehicleMaintenanceAlertsUseCase()(
      vehicles: [repo.stored],
      maintenanceTypes: const [oil],
    ).single;
    expect(alert.alertId, 'MA-OPEN01');

    await ExtendVehicleMaintenanceUseCase(repo)(
      vehicle: repo.stored,
      category: 'Engine Oil',
      extensionKm: 2000,
      reason: 'Tyres first',
      performedBy: 'admin',
      baseOdometer: alert.nextServiceMileage,
      driverId: 'd1',
      driverName: 'Ali',
    );

    final ext = repo.stored.maintenanceHistory!.firstWhere(
      (r) => r.serviceType!.startsWith('Extension:'),
    );
    expect(ext.alertId, 'MA-OPEN01');
    expect(ext.driverName, 'Ali');

    final after = GetVehicleMaintenanceAlertsUseCase()(
      vehicles: [repo.stored],
      maintenanceTypes: const [oil],
      includeAll: true,
    ).single;
    expect(after.alertId, 'MA-OPEN01');
    expect(after.extensionHistory.single.driverName, 'Ali');
  });

  test('an older record keeps its derived ID once extended', () async {
    final derived = MaintenanceAlertId.of('veh1', service);
    final repo = _JsonRepo(vehicle(history: [service]));
    await ExtendVehicleMaintenanceUseCase(repo)(
      vehicle: repo.stored,
      category: 'Engine Oil',
      extensionKm: 1000,
      reason: 'r',
    );
    final serviceAfter = repo.stored.maintenanceHistory!.firstWhere(
      (r) => r.serviceType == 'Engine Oil',
    );
    expect(serviceAfter.alertId, derived);
  });
}
