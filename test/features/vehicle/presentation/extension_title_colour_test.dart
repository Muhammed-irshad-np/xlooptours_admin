import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:xloop_invoice/features/auth/domain/entities/user_entity.dart';
import 'package:xloop_invoice/features/auth/presentation/providers/auth_provider.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_entity.dart';
import 'package:xloop_invoice/features/employee/presentation/providers/employee_provider.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/maintenance_type_entity.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_documents.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_entity.dart';
import 'package:xloop_invoice/features/vehicle/presentation/providers/vehicle_provider.dart';
import 'package:xloop_invoice/screens/all_vehicles_maintenance_history_screen.dart';
import 'package:xloop_invoice/screens/vehicle_maintenance_history_screen.dart';

class _Auth extends ChangeNotifier implements AuthProvider {
  @override
  UserEntity? get user => const UserEntity(id: 'u1', roleId: 'super_admin');

  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Employees extends ChangeNotifier implements EmployeeProvider {
  @override
  List<EmployeeEntity> get employees => const [];

  @override
  Future<void> fetchAllEmployees() async {}

  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Vehicles extends ChangeNotifier implements VehicleProvider {
  @override
  List<VehicleEntity> get vehicles => [_vehicle];

  @override
  List<MaintenanceTypeEntity> get maintenanceTypes => const [];

  @override
  bool get isLoading => false;

  @override
  Future<void> fetchAllVehicles() async {}

  @override
  dynamic noSuchMethod(Invocation i) => null;
}

MaintenanceRecord _record(String type, {bool? isExtended}) => MaintenanceRecord(
  serviceType: type,
  date: DateTime(2026, 4, 4),
  mileage: 298470,
  isExtended: isExtended,
);

final _vehicle = VehicleEntity(
  id: 'v1',
  make: 'Toyota',
  model: 'Hiace',
  year: 2024,
  color: 'White',
  plateNumber: 'ABC 123',
  type: 'Van',
  maintenanceHistory: [
    _record('Gear Oil'),
    _record('Brake Pads', isExtended: true),
    // From before isExtended was stored.
    _record('Extension: Battery'),
  ],
);

void main() {
  for (final (name, screen) in [
    ('one vehicle', VehicleMaintenanceHistoryScreen(vehicle: _vehicle)),
    ('all vehicles', const AllVehiclesMaintenanceHistoryScreen()),
  ]) {
    testWidgets('extensions have a purple title: $name', (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      tester.view.physicalSize = const Size(1400, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 0.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>(create: (_) => _Auth()),
            ChangeNotifierProvider<EmployeeProvider>(
              create: (_) => _Employees(),
            ),
            ChangeNotifierProvider<VehicleProvider>(create: (_) => _Vehicles()),
          ],
          child: ScreenUtilInit(
            designSize: const Size(1400, 2400),
            child: MaterialApp(home: screen),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Color? colour(String title) =>
          tester.widget<Text>(find.text(title)).style!.color;
      expect(colour('BRAKE PADS'), Colors.purple.shade700);
      expect(colour('EXTENSION: BATTERY'), Colors.purple.shade700);
      expect(colour('GEAR OIL'), isNot(Colors.purple.shade700));
    });
  }
}
