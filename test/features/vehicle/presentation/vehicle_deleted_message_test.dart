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
  _Vehicles(this.vehicles, {required this.failDelete});

  final bool failDelete;

  @override
  final List<VehicleEntity> vehicles;

  @override
  bool get isLoading => false;

  @override
  Future<void> fetchAllVehicles() async {}

  @override
  Future<void> deleteVehicle(String id) async {
    if (failDelete) throw StateError('no permission');
    vehicles.removeWhere((v) => v.id == id);
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation i) => null;
}

Future<void> _deleteFirst(
  WidgetTester tester, {
  bool failDelete = false,
}) async {
  GoogleFonts.config.allowRuntimeFetching = false;
  tester.view.physicalSize = const Size(1400, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final vehicles = _Vehicles([
    const VehicleEntity(
      id: 'v1',
      make: 'Toyota',
      model: 'Hiace',
      year: 2024,
      color: 'White',
      plateNumber: 'ABC 123',
      type: 'Van',
      isActive: true,
    ),
  ], failDelete: failDelete);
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
  await tester.tap(find.text('Delete').last);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  const message = 'Vehicle detail for Toyota Hiace deleted successfully.';

  testWidgets('deleting a vehicle says which one was deleted', (tester) async {
    await _deleteFirst(tester);
    expect(find.text(message), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 10));
  });

  testWidgets('a failed delete shows an error', (tester) async {
    await _deleteFirst(tester, failDelete: true);
    expect(find.text(message), findsNothing);
    expect(find.textContaining('The vehicle was not deleted'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 10));
  });
}
