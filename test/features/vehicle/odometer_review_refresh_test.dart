import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_entity.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/odometer_review_item.dart';
import 'package:xloop_invoice/features/vehicle/presentation/pages/odometer_review_screen.dart';
import 'package:xloop_invoice/features/vehicle/presentation/providers/odometer_provider.dart';
import 'package:xloop_invoice/features/vehicle/presentation/providers/vehicle_provider.dart';

const _car = VehicleEntity(
  id: 'v1',
  make: 'Toyota',
  model: 'Camry',
  year: 2024,
  color: 'White',
  plateNumber: '1234 ABC',
  type: 'Sedan',
);

class _Vehicles extends ChangeNotifier implements VehicleProvider {
  _Vehicles(this.vehicles);

  @override
  List<VehicleEntity> vehicles;

  /// Completed by the test with what the server returns.
  final server = Completer<List<VehicleEntity>>();

  @override
  Future<void> fetchAllVehicles() async => vehicles = await server.future;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

class _Odometer extends ChangeNotifier implements OdometerProvider {
  List<VehicleEntity>? askedFor;

  @override
  bool get isLoading => false;

  @override
  String? get queueError => null;

  @override
  List<OdometerReviewItem> get reviewQueue => const [];

  @override
  Future<void> loadReviewQueue(List<VehicleEntity> vehicles) async =>
      askedFor = vehicles;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

void main() {
  late _Odometer odometer;

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    odometer = _Odometer();
  });

  Future<void> open(WidgetTester tester, _Vehicles vehicles) => tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<VehicleProvider>.value(value: vehicles),
            ChangeNotifierProvider<OdometerProvider>.value(value: odometer),
          ],
          child: ScreenUtilInit(
            designSize: const Size(1440, 900),
            builder: (_, _) =>
                const MaterialApp(home: OdometerReviewScreen()),
          ),
        ),
      );

  testWidgets('after a page refresh it loads the vehicles first',
      (tester) async {
    final vehicles = _Vehicles([]);
    await open(tester, vehicles);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(odometer.askedFor, isNull);

    vehicles.server.complete([_car]);
    await tester.pumpAndSettle();
    expect(odometer.askedFor, [_car]);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('says so when the vehicles cannot be loaded', (tester) async {
    final vehicles = _Vehicles([])..server.complete([]);
    await open(tester, vehicles);
    await tester.pumpAndSettle();
    expect(find.text('Could not load the readings'), findsOneWidget);
    expect(odometer.askedFor, isNull);
  });

  testWidgets('uses the vehicles that are already loaded', (tester) async {
    await open(tester, _Vehicles([_car]));
    await tester.pumpAndSettle();
    expect(odometer.askedFor, [_car]);
  });
}
