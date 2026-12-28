import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_entity.dart';
import 'package:xloop_invoice/features/employee/presentation/providers/employee_provider.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_documents.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_entity.dart';
import 'package:xloop_invoice/features/vehicle/presentation/providers/vehicle_provider.dart';
import 'package:xloop_invoice/screens/tafweed_history_view_all_screen.dart';

class _Employees extends ChangeNotifier implements EmployeeProvider {
  @override
  List<EmployeeEntity> get employees => const [];

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

class _Vehicles extends ChangeNotifier implements VehicleProvider {
  _Vehicles(this.vehicles);

  @override
  final List<VehicleEntity> vehicles;

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

void main() {
  testWidgets('a past expiry is red only for the authorization in use', (
    tester,
  ) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    TafweedRecord expiring(int year) => TafweedRecord(
      driverId: 'e1',
      issuedDate: DateTime(year - 1),
      expiryDate: DateTime(year),
    );
    final vehicle = VehicleEntity(
      id: 'v1',
      make: 'Toyota',
      model: 'Camry',
      year: 2024,
      color: 'White',
      plateNumber: 'ABC 1234',
      type: 'Sedan',
      isActive: true,
      tafweeds: [expiring(2021)],
      tafweedHistory: [expiring(2020)],
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<EmployeeProvider>(create: (_) => _Employees()),
          ChangeNotifierProvider<VehicleProvider>(
            create: (_) => _Vehicles([vehicle]),
          ),
        ],
        child: ScreenUtilInit(
          designSize: const Size(800, 600),
          child: const MaterialApp(
            home: TafweedHistoryViewAllScreen(
              title: 'History',
              id: 'e1',
              type: TafweedHistoryType.employee,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    Color? colorOf(String text) =>
        tester.widget<Text>(find.text(text)).style?.color;
    expect(colorOf('Expiry: 01 Jan 2021'), Colors.red);
    expect(colorOf('Expiry: 01 Jan 2020'), Colors.grey[700]);
  });
}
