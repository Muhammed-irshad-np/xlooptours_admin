import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:xloop_invoice/features/auth/domain/entities/user_entity.dart';
import 'package:xloop_invoice/features/auth/presentation/providers/auth_provider.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_entity.dart';
import 'package:xloop_invoice/features/employee/presentation/providers/employee_provider.dart';
import 'package:xloop_invoice/features/notifications/domain/entities/notification_entity.dart';
import 'package:xloop_invoice/features/notifications/presentation/providers/notification_provider.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_documents.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_entity.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_in_use.dart';
import 'package:xloop_invoice/features/vehicle/presentation/providers/vehicle_provider.dart';
import 'package:xloop_invoice/features/xloop_vault/presentation/providers/vault_provider.dart';
import 'package:xloop_invoice/screens/vehicles_screen.dart';

class _Auth extends ChangeNotifier implements AuthProvider {
  @override
  UserEntity? get user => const UserEntity(
    id: 'u1',
    email: 'user@example.com',
    roleId: 'super_admin',
  );

  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Vault extends ChangeNotifier implements VaultProvider {
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Notifications extends ChangeNotifier implements NotificationProvider {
  @override
  List<NotificationEntity> get notifications => const [];

  @override
  List<NotificationEntity> getNotificationsByRelatedId(String relatedId) =>
      const [];

  @override
  dynamic noSuchMethod(Invocation i) => Future<bool>.value(true);
}

class _Employees extends ChangeNotifier implements EmployeeProvider {
  @override
  List<EmployeeEntity> get employees => [
    for (final name in ['Omar', 'Sara'])
      EmployeeEntity.empty().copyWith(id: name, fullName: name),
  ];

  @override
  Future<void> fetchAllEmployees() async {}

  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Vehicles extends ChangeNotifier implements VehicleProvider {
  _Vehicles(this.vehicles, {this.deleteError});

  final Object? deleteError;
  int deleteCalls = 0;

  @override
  final List<VehicleEntity> vehicles;

  @override
  bool get isLoading => false;

  @override
  Future<void> fetchAllVehicles() async {}

  @override
  Future<void> deleteVehicle(String id) async {
    deleteCalls++;
    if (deleteError != null) throw deleteError!;
    vehicles.removeWhere((v) => v.id == id);
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation i) => null;
}

const _unused = VehicleEntity(
  id: 'v1',
  make: 'Toyota',
  model: 'Hiace',
  year: 2024,
  color: 'White',
  plateNumber: 'ABC 123',
  type: 'Van',
);

final _service = MaintenanceRecord(
  serviceType: 'Gear Oil',
  date: DateTime(2026, 4, 4),
  mileage: 298470,
);

Future<void> _tapDelete(WidgetTester tester, _Vehicles vehicles) async {
  GoogleFonts.config.allowRuntimeFetching = false;
  tester.view.physicalSize = const Size(1400, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>(create: (_) => _Auth()),
        ChangeNotifierProvider<VaultProvider>(create: (_) => _Vault()),
        ChangeNotifierProvider<NotificationProvider>(
          create: (_) => _Notifications(),
        ),
        ChangeNotifierProvider<EmployeeProvider>(create: (_) => _Employees()),
        ChangeNotifierProvider<VehicleProvider>.value(value: vehicles),
      ],
      child: ScreenUtilInit(
        designSize: const Size(1400, 1200),
        child: const MaterialApp(home: VehiclesScreen()),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byWidgetPredicate((w) => w is PopupMenuButton).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Delete').last);
  await tester.pumpAndSettle();
}

void main() {
  test('only a vehicle with nothing recorded on it is not in use', () {
    expect(_unused.inUseReasons, isEmpty);
    expect(
      _unused.copyWith(maintenanceHistory: [_service]).inUseReasons,
      ['1 maintenance record'],
    );
    final tafweed = TafweedRecord(
      driverId: 'd1',
      issuedDate: DateTime(2026),
      expiryDate: DateTime(2027),
    );
    expect(
      _unused
          .copyWith(tafweeds: [tafweed], tafweedHistory: [tafweed])
          .inUseReasons,
      ['2 tafweeds'],
    );
    expect(
      _unused
          .copyWith(
            insurance: VehicleDocument(expiryDate: DateTime(2027)),
            fahas: VehicleDocument(
              expiryDate: DateTime(2027),
              attachmentUrl: 'https://example.com/fahas',
            ),
          )
          .inUseReasons,
      ['1 uploaded document'],
    );
  });

  testWidgets('a vehicle in use is never deleted', (tester) async {
    final vehicles = _Vehicles([
      _unused.copyWith(maintenanceHistory: [_service]),
    ]);
    await _tapDelete(tester, vehicles);
    expect(find.text('Cannot Delete'), findsOneWidget);
    expect(find.textContaining('1 maintenance record'), findsOneWidget);
    expect(find.text('Delete Vehicle'), findsNothing);
    expect(vehicles.deleteCalls, 0);
  });

  testWidgets('a record added since the page loaded still blocks it', (
    tester,
  ) async {
    final vehicles = _Vehicles(
      [_unused],
      deleteError: const VehicleInUseException(['1 maintenance record']),
    );
    await _tapDelete(tester, vehicles);
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(find.text('Cannot Delete'), findsOneWidget);
    expect(vehicles.vehicles, hasLength(1));
  });

  testWidgets('an unused vehicle can be deleted', (tester) async {
    final vehicles = _Vehicles([_unused]);
    await _tapDelete(tester, vehicles);
    await tester.tap(find.text('Delete').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(vehicles.deleteCalls, 1);
    expect(vehicles.vehicles, isEmpty);
    await tester.pumpAndSettle(const Duration(seconds: 10));
  });
}
