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
import 'package:xloop_invoice/features/vehicle/presentation/providers/vehicle_provider.dart';
import 'package:xloop_invoice/features/xloop_vault/presentation/providers/vault_provider.dart';
import 'package:xloop_invoice/screens/vehicles_screen.dart';

class _Auth extends ChangeNotifier implements AuthProvider {
  @override
  UserEntity? get user => const UserEntity(id: 'u1', email: 'user@example.com');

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
  dynamic noSuchMethod(Invocation i) => Future<void>.value();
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

VehicleEntity _vehicle(String plate, {String? driver, int expiresInDays = 0}) {
  final now = DateTime.now();
  return VehicleEntity(
    id: plate,
    make: 'Toyota',
    model: 'Camry',
    year: 2024,
    color: 'White',
    plateNumber: plate,
    type: 'Sedan',
    isActive: true,
    tafweeds: [
      if (driver != null)
        TafweedRecord(
          driverId: driver,
          issuedDate: DateTime(2020),
          expiryDate: DateTime(now.year, now.month, now.day + expiresInDays),
        ),
    ],
  );
}

void main() {
  test('a tafweed is still valid on its expiry date', () {
    expect(_vehicle('A', driver: 'Omar').isTafweedExpired, isFalse);
    expect(
      _vehicle('A', driver: 'Omar', expiresInDays: -1).isTafweedExpired,
      isTrue,
    );
    expect(_vehicle('A').isTafweedExpired, isFalse);
  });

  testWidgets('the card marks only the expired tafweed', (tester) async {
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
              _vehicle('AAA 1', driver: 'Omar', expiresInDays: -5),
              _vehicle('BBB 2', driver: 'Sara', expiresInDays: 5),
              _vehicle('CCC 3'),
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

    expect(find.text('No Tafweed Issued'), findsOneWidget);
    expect(find.text('Sara'), findsOneWidget);
    expect(find.text('Tafweed Expired'), findsOneWidget);
    expect(
      (tester.getCenter(find.text('Tafweed Expired')).dy -
              tester.getCenter(find.text('Omar')).dy)
          .abs(),
      lessThan(2),
    );
  });
}
