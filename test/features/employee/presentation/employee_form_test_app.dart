import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_entity.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_role_entity.dart';
import 'package:xloop_invoice/features/employee/presentation/providers/employee_provider.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_make_entity.dart';
import 'package:xloop_invoice/features/vehicle/presentation/providers/vehicle_provider.dart';
import 'package:xloop_invoice/screens/employee_form_screen.dart';

class _Vehicles extends ChangeNotifier implements VehicleProvider {
  @override
  List<VehicleMakeEntity> get vehicleMakes => const [];

  @override
  Future<void> fetchAllVehicleMakes() async {}

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

class _Employees extends ChangeNotifier implements EmployeeProvider {
  _Employees(this.employees);

  @override
  final List<EmployeeEntity> employees;

  @override
  List<EmployeeRoleEntity> get roles => const [];

  @override
  Future<void> fetchEmployeeRoles() async {}

  @override
  Future<void> fetchAllEmployees() async {}

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

/// Opens the employee form, for a new employee unless [employee] is given.
Future<void> pumpEmployeeForm(
  WidgetTester tester, {
  EmployeeEntity? employee,
  List<EmployeeEntity> existing = const [],
}) async {
  GoogleFonts.config.allowRuntimeFetching = false;
  tester.view.physicalSize = const Size(1400, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // The test font is far wider than the real one and overflows small fields.
  tester.platformDispatcher.textScaleFactorTestValue = 0.5;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<VehicleProvider>(create: (_) => _Vehicles()),
        ChangeNotifierProvider<EmployeeProvider>(
          create: (_) => _Employees(existing),
        ),
      ],
      child: ScreenUtilInit(
        designSize: const Size(1400, 6000),
        child: MaterialApp(home: EmployeeFormScreen(employee: employee)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> tapSave(WidgetTester tester) async {
  final save = find.text('Save Employee');
  await tester.ensureVisible(save);
  await tester.tap(save);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

/// Lets a shown message run out, as its timer may not outlive the test.
Future<void> clearMessage(WidgetTester tester) =>
    tester.pumpAndSettle(const Duration(seconds: 10));
