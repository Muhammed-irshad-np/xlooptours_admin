import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_entity.dart';
import 'package:xloop_invoice/features/employee/presentation/providers/employee_provider.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_entity.dart';
import 'package:xloop_invoice/features/vehicle/presentation/providers/vehicle_provider.dart';
import 'package:xloop_invoice/screens/employee_details_screen.dart';

class _Vehicles extends ChangeNotifier implements VehicleProvider {
  @override
  List<VehicleEntity> get vehicles => const [];

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

/// Development also shows a renewal history on this page. There is none here,
/// so its load finishes and everything else is null.
class _Employees extends ChangeNotifier implements EmployeeProvider {
  @override
  dynamic noSuchMethod(Invocation i) =>
      i.memberName == #fetchDocumentRenewals ? Future<void>.value() : null;
}

void main() {
  testWidgets('every personal info row shows, even when empty', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    tester.view.physicalSize = const Size(1400, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<VehicleProvider>(create: (_) => _Vehicles()),
          ChangeNotifierProvider<EmployeeProvider>(create: (_) => _Employees()),
        ],
        child: ScreenUtilInit(
          designSize: const Size(1400, 4000),
          child: MaterialApp(
            home: EmployeeDetailsScreen(
              employee: EmployeeEntity.empty().copyWith(
                id: 'e1',
                fullName: 'Omar Said',
                position: 'Driver',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    for (final label in [
      'Email',
      'Phone',
      'Nationality',
      'Gender',
      'ID Type',
      'ID Number',
      'Join Date',
      'Birth Date',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
  });
}
