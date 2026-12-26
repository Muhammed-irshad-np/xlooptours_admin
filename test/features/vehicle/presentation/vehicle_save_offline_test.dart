import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:xloop_invoice/core/error/exceptions.dart';
import 'package:xloop_invoice/core/utils/connection_check.dart';
import 'package:xloop_invoice/features/auth/domain/entities/user_entity.dart';
import 'package:xloop_invoice/features/auth/presentation/providers/auth_provider.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_entity.dart';
import 'package:xloop_invoice/features/employee/presentation/providers/employee_provider.dart';
import 'package:xloop_invoice/features/notifications/domain/entities/notification_entity.dart';
import 'package:xloop_invoice/features/notifications/presentation/providers/notification_provider.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_documents.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_entity.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_make_entity.dart';
import 'package:xloop_invoice/features/vehicle/presentation/providers/vehicle_provider.dart';
import 'package:xloop_invoice/injection_container.dart';
import 'package:xloop_invoice/screens/vehicle_form_screen.dart';

class _Connection implements ConnectionCheck {
  _Connection({required this.online});

  final bool online;

  @override
  Future<void> call() async {
    if (!online) throw NetworkException();
  }
}

class _Files extends FilePicker {
  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    @Deprecated(
      'allowCompression is deprecated and has no effect. Use compressionQuality instead.',
    )
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async => FilePickerResult([
    PlatformFile(name: 'scan.pdf', size: 1, path: '/tmp/scan.pdf'),
  ]);
}

class _Auth extends ChangeNotifier implements AuthProvider {
  @override
  UserEntity? get user => const UserEntity(id: 'u1', email: 'user@example.com');

  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Notifications extends ChangeNotifier implements NotificationProvider {
  @override
  Future<bool> insertNotification(NotificationEntity notification) async =>
      true;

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
  VehicleEntity? saved;
  int uploads = 0;

  @override
  List<VehicleEntity> get vehicles => const [];

  @override
  List<VehicleMakeEntity> get vehicleMakes => const [];

  @override
  Future<void> fetchAllVehicleMakes() async {}

  @override
  Future<String> uploadVehicleDocument(
    XFile file,
    String vehicleId,
    String docType,
  ) async {
    uploads++;
    throw NetworkException();
  }

  @override
  Future<void> updateVehicle(VehicleEntity vehicle) async => saved = vehicle;

  @override
  dynamic noSuchMethod(Invocation i) => null;
}

void main() {
  final expiry = DateTime(2030);
  final vehicle = VehicleEntity(
    id: 'v1',
    make: 'Toyota',
    model: 'Camry',
    year: 2024,
    color: 'White',
    plateNumber: 'ABC 1234',
    type: 'Sedan',
    isActive: true,
    registration: VehicleDocument(expiryDate: expiry),
    insurance: VehicleDocument(expiryDate: expiry),
  );

  /// Picks an Isthimara and an Insurance file, changes the department and
  /// saves.
  Future<_Vehicles> save(WidgetTester tester, {required bool online}) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    FilePicker.platform = _Files();
    tester.view.physicalSize = const Size(1400, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // The test font is far wider than the real one and overflows small fields.
    tester.platformDispatcher.textScaleFactorTestValue = 0.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    sl.registerSingleton<ConnectionCheck>(_Connection(online: online));
    addTearDown(sl.reset);

    final vehicles = _Vehicles();
    final router = GoRouter(
      initialLocation: '/list/form',
      routes: [
        GoRoute(
          path: '/list',
          builder: (_, _) => const Scaffold(body: Text('Vehicle list')),
          routes: [
            GoRoute(
              path: 'form',
              builder: (_, _) => VehicleFormScreen(vehicle: vehicle),
            ),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>(create: (_) => _Auth()),
          ChangeNotifierProvider<NotificationProvider>(
            create: (_) => _Notifications(),
          ),
          ChangeNotifierProvider<EmployeeProvider>(create: (_) => _Employees()),
          ChangeNotifierProvider<VehicleProvider>.value(value: vehicles),
        ],
        child: ScreenUtilInit(
          designSize: const Size(1400, 6000),
          child: MaterialApp.router(routerConfig: router),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byIcon(Icons.upload_file_rounded).at(i));
      await tester.pumpAndSettle();
    }
    final saveButton = find.text('Save Vehicle');
    await tester.ensureVisible(saveButton);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm & Save'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    return vehicles;
  }

  Future<void> clearMessage(WidgetTester tester) =>
      tester.pumpAndSettle(const Duration(seconds: 10));

  testWidgets('offline, nothing is saved and the form stays open', (
    tester,
  ) async {
    final vehicles = await save(tester, online: false);

    expect(
      find.text('No internet connection. The vehicle was not saved.'),
      findsOneWidget,
    );
    expect(vehicles.saved, isNull);
    expect(vehicles.uploads, 0);
    expect(find.byType(VehicleFormScreen), findsOneWidget);
    await clearMessage(tester);
  });

  testWidgets('when only the uploads fail, the vehicle is still saved', (
    tester,
  ) async {
    final vehicles = await save(tester, online: true);

    expect(vehicles.saved?.id, 'v1');
    // The second file is not tried once the connection is known to be gone.
    expect(vehicles.uploads, 1);
    expect(
      find.text(
        'No internet connection. Upload failed: Isthimara, Insurance. '
        'The vehicle was saved without the new files.',
      ),
      findsOneWidget,
    );
    await clearMessage(tester);
    expect(find.text('Vehicle list'), findsOneWidget);
  });
}
