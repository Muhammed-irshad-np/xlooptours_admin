import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_entity.dart';
import 'package:xloop_invoice/features/employee/presentation/providers/employee_provider.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/maintenance_type_entity.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_documents.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_entity.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_expiry_alert.dart';
import 'package:xloop_invoice/features/vehicle/domain/usecases/get_vehicle_expiry_alerts_usecase.dart';
import 'package:xloop_invoice/features/vehicle/domain/usecases/get_vehicle_followup_alerts_usecase.dart';
import 'package:xloop_invoice/features/vehicle/domain/usecases/get_vehicle_maintenance_alerts_usecase.dart';
import 'package:xloop_invoice/features/vehicle/presentation/providers/vehicle_provider.dart';
import 'package:xloop_invoice/injection_container.dart';
import 'package:xloop_invoice/screens/vehicle_expiry_tracker_screen.dart';

class _NoExpiries implements GetVehicleExpiryAlertsUseCase {
  @override
  dynamic noSuchMethod(Invocation i) =>
      Future<List<VehicleExpiryAlert>>.value(const []);
}

class _Vehicles extends ChangeNotifier implements VehicleProvider {
  _Vehicles(this.vehicles);

  @override
  final List<VehicleEntity> vehicles;

  @override
  List<MaintenanceTypeEntity> get maintenanceTypes => const [];

  @override
  Future<void> ensureMaintenanceTypesLoaded() async {}

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

class _Employees extends ChangeNotifier implements EmployeeProvider {
  @override
  List<EmployeeEntity> get employees => const [];

  @override
  Future<void> fetchAllEmployees() async {}

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

/// Opens the Revisit filter of the tracker for one vehicle at 50,000 km with
/// the given follow-ups.
Future<void> pumpRevisits(
  WidgetTester tester,
  List<MaintenanceRecord> followUps,
) async {
  GoogleFonts.config.allowRuntimeFetching = false;
  tester.view.physicalSize = const Size(1400, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // The test font is far wider than the real one and overflows small fields.
  tester.platformDispatcher.textScaleFactorTestValue = 0.5;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  sl
    ..registerSingleton<GetVehicleExpiryAlertsUseCase>(_NoExpiries())
    ..registerSingleton(GetVehicleMaintenanceAlertsUseCase())
    ..registerSingleton(GetVehicleFollowUpAlertsUseCase());
  addTearDown(sl.reset);

  final vehicle = VehicleEntity(
    id: 'v1',
    make: 'Toyota',
    model: 'Camry',
    year: 2024,
    color: 'White',
    plateNumber: 'ABC 1234',
    type: 'Sedan',
    isActive: true,
    currentOdometer: 50000,
    maintenanceHistory: followUps,
  );
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<VehicleProvider>(
          create: (_) => _Vehicles([vehicle]),
        ),
        ChangeNotifierProvider<EmployeeProvider>(create: (_) => _Employees()),
      ],
      child: ScreenUtilInit(
        designSize: const Size(1400, 2400),
        child: const MaterialApp(home: VehicleExpiryTrackerScreen()),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Revisit').first);
  await tester.pumpAndSettle();
}

MaintenanceRecord followUp(String reason, {DateTime? date, int? km}) =>
    MaintenanceRecord(
      date: DateTime(2026),
      mileage: 45000,
      serviceType: 'Engine Oil',
      isFollowUpRequired: true,
      isFollowUpCompleted: false,
      followUpReason: reason,
      nextServiceDate: date,
      nextServiceMileage: km,
    );
