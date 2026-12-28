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

    // Same vectors as scripts/backfill_maintenance_alert_ids.mjs --selftest:
    // the backfill must store exactly the IDs the app shows.
    test('derives the same IDs as the backfill script', () {
      MaintenanceRecord rec(String date, int km, String type) =>
          VehicleModel.fromJson({
            ...VehicleModel.fromEntity(vehicle()).toJson(),
            'maintenanceHistory': [
              {'date': date, 'mileage': km, 'serviceType': type},
            ],
          }).maintenanceHistory!.single;

      expect(
        MaintenanceAlertId.of(
          'veh1',
          rec('2026-11-01T00:00:00.000', 10000, 'Engine Oil'),
        ),
        'MA-T9Q4GP',
      );
      expect(
        MaintenanceAlertId.of(
          'veh1',
          rec('2026-11-01T10:22:33.123456', 15000, 'Engine Oil'),
        ),
        'MA-MFSMDP',
      );
      expect(
        MaintenanceAlertId.of(
          'abc',
          rec('2026-01-05T08:00:00.000Z', 0, 'Gear Oil'),
        ),
        'MA-W97VEG',
      );
    });

    test('links an older extension to its service and a service to the one '
        'before it', () {
      final first = MaintenanceRecord(
        date: DateTime(2026, 1, 1),
        mileage: 5000,
        serviceType: 'Engine Oil Change',
      );
      final ext = MaintenanceRecord(
        date: DateTime(2026, 3, 1),
        mileage: 9000,
        serviceType: 'Extension: Engine Oil',
      );
      final second = MaintenanceRecord(
        date: DateTime(2026, 4, 1),
        mileage: 11000,
        serviceType: 'Engine Oil',
      );
      final v = vehicle(history: [first, ext, second]);
      final firstId = MaintenanceAlertId.forRecord(v, first, const [oil]);

      expect(firstId, MaintenanceAlertId.of('veh1', first));
      expect(MaintenanceAlertId.forRecord(v, ext, const [oil]), firstId);
      expect(MaintenanceAlertId.closedBy(v, second, const [oil]), firstId);
      expect(MaintenanceAlertId.closedBy(v, first, const [oil]), isNull);

      // A second line of the same visit closes the same earlier alert, not
      // its sibling.
      final sibling = MaintenanceRecord(
        date: DateTime(2026, 4, 1, 9),
        mileage: 11000,
        serviceType: 'Oil filter',
      );
      final v2 = vehicle(history: [first, ext, second, sibling]);
      expect(MaintenanceAlertId.closedBy(v2, sibling, const [oil]), firstId);

      // A new record (random ID) was linked when saved: none is guessed.
      final fresh = second.copyWith(alertId: 'MA-NEWONE');
      expect(MaintenanceAlertId.closedBy(v, fresh, const [oil]), isNull);
      // Types that raise no alert get no ID.
      const quiet = MaintenanceTypeEntity(
        id: 'oil',
        name: 'Engine Oil',
        suvIntervalKm: 0,
        sedanIntervalKm: 0,
        triggerType: 'none',
      );
      expect(MaintenanceAlertId.forRecord(v, first, const [quiet]), isNull);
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
