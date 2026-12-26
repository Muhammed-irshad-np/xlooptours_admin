import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_entity.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_expiry_alert.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_settings_entity.dart';
import 'package:xloop_invoice/features/employee/domain/usecases/get_employee_expiry_alerts_usecase.dart';
import 'package:xloop_invoice/features/notifications/domain/entities/notification_entity.dart';
import 'package:xloop_invoice/features/notifications/domain/usecases/mark_all_notifications_as_read.dart';
import 'package:xloop_invoice/features/notifications/domain/usecases/notification_usecases.dart';
import 'package:xloop_invoice/features/notifications/domain/utils/alert_urgency.dart';
import 'package:xloop_invoice/features/notifications/presentation/providers/notification_provider.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/maintenance_type_entity.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_documents.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_entity.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_expiry_alert.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_settings_entity.dart';
import 'package:xloop_invoice/features/vehicle/domain/usecases/get_vehicle_expiry_alerts_usecase.dart';
import 'package:xloop_invoice/features/vehicle/domain/usecases/get_vehicle_followup_alerts_usecase.dart';
import 'package:xloop_invoice/features/vehicle/domain/usecases/get_vehicle_maintenance_alerts_usecase.dart';
import 'package:xloop_invoice/features/xloop_vault/domain/entities/vault_data.dart';
import 'package:xloop_invoice/features/xloop_vault/domain/entities/vault_expiry_alert.dart';
import 'package:xloop_invoice/features/xloop_vault/domain/usecases/get_vault_expiry_alerts_usecase.dart';

DateTime _inDays(int days) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day + days);
}

class _GetNotifications extends Fake implements GetNotifications {
  @override
  Stream<List<NotificationEntity>> call() => Stream.value([]);
}

class _Insert extends Fake implements InsertNotification {}

class _MarkRead extends Fake implements MarkNotificationAsRead {}

class _MarkAllRead extends Fake implements MarkAllNotificationsAsRead {}

class _EmployeeAlerts extends Fake implements GetEmployeeExpiryAlertsUseCase {
  List<int> days = [];

  /// How long the next call takes, to make refreshes overlap.
  Duration delay = Duration.zero;

  @override
  Future<List<EmployeeExpiryAlert>> call({
    bool includeAll = false,
    List<EmployeeEntity>? localEmployees,
    EmployeeSettingsEntity? localSettings,
  }) async {
    final result = [
      for (final n in days)
        EmployeeExpiryAlert(
          employeeId: 'iqama $n',
          employeeName: 'Employee',
          documentType: 'Iqama',
          expiryDate: _inDays(n),
          daysUntilExpiry: n,
        ),
    ];
    await Future<void>.delayed(delay);
    return result;
  }
}

class _VehicleAlerts extends Fake implements GetVehicleExpiryAlertsUseCase {
  @override
  Future<List<VehicleExpiryAlert>> call({
    bool includeAll = false,
    List<VehicleEntity>? localVehicles,
    VehicleSettingsEntity? localSettings,
    List<EmployeeEntity>? localEmployees,
  }) async =>
      [];
}

class _VaultAlerts extends Fake implements GetVaultExpiryAlertsUseCase {
  @override
  Future<List<VaultExpiryAlert>> call({VaultData? localVaultData}) async => [];
}

const _types = [
  MaintenanceTypeEntity(
    id: 'tyres',
    name: 'Tyres',
    suvIntervalKm: 5000,
    sedanIntervalKm: 5000,
  ),
  MaintenanceTypeEntity(
    id: 'battery',
    name: 'Battery',
    suvIntervalKm: 0,
    sedanIntervalKm: 0,
    triggerType: 'date',
    notificationDays: 7,
  ),
];

/// A vehicle at 20,000 km; its id names the alert in the expected order.
VehicleEntity _vehicle(String id, MaintenanceRecord record) => VehicleEntity(
      id: id,
      make: 'Toyota',
      model: 'Prado',
      year: 2022,
      color: 'White',
      plateNumber: id,
      type: 'SUV',
      currentOdometer: 20000,
      maintenanceHistory: [record],
    );

VehicleEntity _tyres(String id, {required int kmOverdue}) => _vehicle(
      id,
      MaintenanceRecord(
        date: _inDays(-60),
        mileage: 15000 - kmOverdue,
        serviceType: 'Tyres',
      ),
    );

VehicleEntity _extendedTyres(String id, {required int kmOverdue}) => _vehicle(
      id,
      MaintenanceRecord(
        date: _inDays(-60),
        mileage: 10000,
        serviceType: 'Tyres',
        isExtended: true,
        nextServiceMileage: 20000 - kmOverdue,
      ),
    );

VehicleEntity _battery(String id, {required int dueIn}) => _vehicle(
      id,
      MaintenanceRecord(
        date: _inDays(-90),
        mileage: 1000,
        serviceType: 'Battery',
        nextServiceDate: _inDays(dueIn),
      ),
    );

VehicleEntity _revisit(String id, {int? dueIn, int? dueAtKm}) => _vehicle(
      id,
      MaintenanceRecord(
        date: _inDays(-300),
        mileage: 1000,
        serviceType: 'Other',
        isFollowUpRequired: true,
        followUpReason: 'Noise',
        nextServiceDate: dueIn == null ? null : _inDays(dueIn),
        nextServiceMileage: dueAtKm,
      ),
    );

void main() {
  late _EmployeeAlerts employeeAlerts;
  late NotificationProvider provider;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    employeeAlerts = _EmployeeAlerts();
    provider = NotificationProvider(
      getNotifications: _GetNotifications(),
      insertNotification: _Insert(),
      markNotificationAsRead: _MarkRead(),
      markAllNotificationsAsRead: _MarkAllRead(),
      getEmployeeExpiryAlerts: employeeAlerts,
      getVehicleMaintenanceAlerts: GetVehicleMaintenanceAlertsUseCase(),
      getVehicleExpiryAlerts: _VehicleAlerts(),
      getVehicleFollowUpAlerts: GetVehicleFollowUpAlertsUseCase(),
      getVaultExpiryAlerts: _VaultAlerts(),
      sharedPreferences: await SharedPreferences.getInstance(),
    );
  });

  tearDown(() => provider.dispose());

  Future<void> refresh([List<VehicleEntity> vehicles = const []]) =>
      provider.refreshAlerts(vehicles: vehicles, maintenanceTypes: _types);

  List<String?> order() =>
      provider.expiryAlerts.map((alert) => alert.relatedId).toList();

  test('most overdue first, then upcoming, with 100 km counted as a day',
      () async {
    employeeAlerts.days = [20, -10, 3, -400];
    await refresh([
      _battery('battery in 6 days', dueIn: 6),
      _tyres('tyres 50 km late', kmOverdue: 50),
      _revisit('revisit 200 days late', dueIn: -200),
      _tyres('tyres 800 km late', kmOverdue: 800),
      _extendedTyres('extended tyres 900 km late', kmOverdue: 900),
      _battery('battery 30 days late', dueIn: -30),
      _revisit('revisit 2000 km late', dueAtKm: 18000),
    ]);

    expect(order(), [
      'iqama -400',
      'revisit 200 days late',
      'battery 30 days late',
      'revisit 2000 km late',
      'iqama -10',
      'extended tyres 900 km late',
      'tyres 800 km late',
      'tyres 50 km late',
      'iqama 3',
      'battery in 6 days',
      'iqama 20',
    ]);
  });

  test('equally late alerts keep the same order on every refresh', () async {
    final vehicles = [
      for (final id in ['c', 'a', 'b']) _tyres(id, kmOverdue: 500),
    ];
    await refresh(vehicles);
    expect(order(), ['a', 'b', 'c']);
    await refresh(vehicles.reversed.toList());
    expect(order(), ['a', 'b', 'c']);
  });

  test('a service that is not late yet is not called overdue', () async {
    await refresh([
      _battery('late', dueIn: -1),
      _battery('today', dueIn: 0),
      _battery('soon', dueIn: 6),
    ]);

    final [late, today, soon] = provider.expiryAlerts;
    expect(late.title, contains('Battery Overdue'));
    expect(late.message, contains('1 days overdue'));
    expect(today.title, contains('Battery Due Today'));
    expect(today.message, contains('due today'));
    expect(soon.title, contains('Battery Due Soon'));
    expect(soon.message, contains('6 days left'));
  });

  test('refreshes that overlap do not list an alert twice', () async {
    employeeAlerts.days = [-10];
    await Future.wait([
      refresh([_tyres('tyres', kmOverdue: 50)]),
      refresh([_tyres('tyres', kmOverdue: 50)]),
    ]);
    expect(order(), ['iqama -10', 'tyres']);
  });

  test('a slow earlier refresh does not replace a later one', () async {
    employeeAlerts
      ..days = [-10]
      ..delay = const Duration(milliseconds: 50);
    final slow = refresh();
    employeeAlerts
      ..days = [-20]
      ..delay = Duration.zero;
    await refresh();
    await slow;
    expect(order(), ['iqama -20']);
  });

  test('a revisit is due on its date or mileage, whichever is first', () {
    double urgency({DateTime? date, int? km}) => AlertUrgency.followUp(
          VehicleFollowUpAlert(
            vehicle: _tyres('v', kmOverdue: 0),
            record: MaintenanceRecord(date: DateTime(2026), mileage: 0),
            currentMileage: 20000,
            nextServiceDate: date,
            nextServiceMileage: km,
            reason: '',
            isOverdue: false,
          ),
          now: DateTime(2026, 5, 10, 18),
        );

    expect(urgency(date: DateTime(2026, 5, 13), km: 21000), 3);
    expect(urgency(date: DateTime(2026, 5, 30), km: 20500), 5);
    expect(urgency(date: DateTime(2026, 5, 30), km: 19000), -10);
    expect(urgency(), 0);
  });
}
