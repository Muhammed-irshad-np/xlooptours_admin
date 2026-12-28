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
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_entity.dart';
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
  _Vehicles(this.vehicles);

  @override
  final List<VehicleEntity> vehicles;

  @override
  bool get isLoading => false;

  @override
  Future<void> fetchAllVehicles() async {}

  @override
  dynamic noSuchMethod(Invocation i) => null;
}

VehicleEntity _vehicle(String id, String model, int year) => VehicleEntity(
  id: id,
  make: 'Toyota',
  model: model,
  year: year,
  color: 'White',
  plateNumber: 'ABC 123',
  type: 'Van',
);

void main() {
  testWidgets('the fleet list is searched by year as well', (tester) async {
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
          ChangeNotifierProvider<VehicleProvider>(
            create: (_) => _Vehicles([
              _vehicle('v1', 'Hiace', 2024),
              _vehicle('v2', 'Camry', 2024),
              _vehicle('v3', 'Camry', 2019),
            ]),
          ),
        ],
        child: ScreenUtilInit(
          designSize: const Size(1400, 1200),
          child: const MaterialApp(home: VehiclesScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<(int, int)> search(String text) async {
      await tester.enterText(find.byType(TextField).first, text);
      await tester.pumpAndSettle();
      return (
        find.textContaining('Hiace').evaluate().length,
        find.textContaining('Camry').evaluate().length,
      );
    }

    expect(await search(''), (1, 2));
    expect(await search('2024'), (1, 1));
    expect(await search('camry 2024'), (0, 1));
    expect(await search('2019 toyota'), (0, 1));
    expect(await search('2030'), (0, 0));
  });
}
