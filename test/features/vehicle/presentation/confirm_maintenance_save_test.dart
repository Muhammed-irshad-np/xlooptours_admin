import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:xloop_invoice/features/auth/domain/entities/user_entity.dart';
import 'package:xloop_invoice/features/auth/presentation/providers/auth_provider.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_entity.dart';
import 'package:xloop_invoice/features/employee/presentation/providers/employee_provider.dart';
import 'package:xloop_invoice/features/finance/domain/entities/expense_category_entity.dart';
import 'package:xloop_invoice/features/finance/domain/entities/finance_policy_entity.dart';
import 'package:xloop_invoice/features/finance/domain/entities/fund_account_entity.dart';
import 'package:xloop_invoice/features/finance/presentation/providers/finance_provider.dart';
import 'package:xloop_invoice/features/finance/presentation/providers/fund_account_provider.dart';
import 'package:xloop_invoice/features/notifications/presentation/providers/notification_provider.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/maintenance_type_entity.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/shop_entity.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_documents.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_entity.dart';
import 'package:xloop_invoice/features/vehicle/presentation/providers/odometer_provider.dart';
import 'package:xloop_invoice/features/vehicle/presentation/providers/vehicle_provider.dart';
import 'package:xloop_invoice/widgets/add_maintenance_record_dialog.dart';
import 'package:xloop_invoice/widgets/complete_follow_up_dialog.dart';

const _vehicle = VehicleEntity(
  id: 'v1',
  make: 'Toyota',
  model: 'Hiace',
  year: 2024,
  color: 'White',
  plateNumber: 'ABC 123',
  type: 'Van',
  isActive: true,
  currentOdometer: 50000,
);

class _Vehicles extends ChangeNotifier implements VehicleProvider {
  int saves = 0;

  @override
  List<VehicleEntity> get vehicles => const [_vehicle];

  @override
  List<MaintenanceTypeEntity> get maintenanceTypes => const [];

  @override
  List<ShopEntity> get shops => const [];

  @override
  Future<VehicleEntity> modifyVehicle(
    String id,
    VehicleEntity Function(VehicleEntity latest) change,
  ) async {
    saves++;
    throw StateError('stop here');
  }

  @override
  dynamic noSuchMethod(Invocation i) => Future<void>.value();
}

class _Auth extends ChangeNotifier implements AuthProvider {
  @override
  UserEntity? get user => const UserEntity(id: 'u1', email: 'user@example.com');

  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Employees extends ChangeNotifier implements EmployeeProvider {
  @override
  List<EmployeeEntity> get employees => const [];

  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Odometer extends ChangeNotifier implements OdometerProvider {
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Notifications extends ChangeNotifier implements NotificationProvider {
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Finance extends ChangeNotifier implements FinanceProvider {
  @override
  List<ExpenseCategoryEntity> get categories => const [];

  @override
  FinancePolicyEntity get policy => const FinancePolicyEntity();

  @override
  dynamic noSuchMethod(Invocation i) =>
      i.memberName == #isPolicyLoaded ? true : Future<void>.value();
}

class _FundAccounts extends ChangeNotifier implements FundAccountProvider {
  @override
  List<FundAccountEntity> get accounts => const [];

  @override
  List<FundAccountEntity> get activeAccounts => const [];

  @override
  dynamic noSuchMethod(Invocation i) => i.memberName == #visibleAccountsFor
      ? const <FundAccountEntity>[]
      : Future<void>.value();
}

Future<_Vehicles> _pump(WidgetTester tester, Widget dialog) async {
  GoogleFonts.config.allowRuntimeFetching = false;
  tester.view.physicalSize = const Size(1440, 1400);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 0.5;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  final vehicles = _Vehicles();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<VehicleProvider>.value(value: vehicles),
        ChangeNotifierProvider<AuthProvider>(create: (_) => _Auth()),
        ChangeNotifierProvider<EmployeeProvider>(create: (_) => _Employees()),
        ChangeNotifierProvider<FinanceProvider>(create: (_) => _Finance()),
        ChangeNotifierProvider<FundAccountProvider>(
          create: (_) => _FundAccounts(),
        ),
        ChangeNotifierProvider<OdometerProvider>(create: (_) => _Odometer()),
        ChangeNotifierProvider<NotificationProvider>(
          create: (_) => _Notifications(),
        ),
      ],
      child: ScreenUtilInit(
        designSize: const Size(1440, 900),
        builder: (_, __) => MaterialApp(home: Scaffold(body: dialog)),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return vehicles;
}

Finder _field(String label) => find.byWidgetPredicate(
  (w) => w is TextField && (w.decoration?.labelText ?? '').startsWith(label),
);

/// Cancel must save nothing and keep the form; confirming must save.
Future<void> _cancelThenConfirm(
  WidgetTester tester,
  _Vehicles vehicles, {
  required String save,
}) async {
  const confirm = 'Confirm & Save';
  await tester.tap(find.text(save));
  await tester.pumpAndSettle();
  expect(find.text('50100 km'), findsOneWidget);
  expect(find.text('SAR 75'), findsOneWidget);
  expect(vehicles.saves, 0);

  await tester.tap(find.text('Cancel').last);
  await tester.pumpAndSettle();
  expect(vehicles.saves, 0);
  expect(find.text(confirm), findsNothing);
  expect(find.text('50100'), findsOneWidget);

  await tester.tap(find.text(save));
  await tester.pumpAndSettle();
  await tester.tap(find.text(confirm));
  await tester.pumpAndSettle(const Duration(seconds: 10));
  expect(vehicles.saves, 1);
}

void main() {
  testWidgets('a new maintenance record is confirmed before saving', (
    tester,
  ) async {
    final vehicles = await _pump(
      tester,
      const AddMaintenanceRecordDialog(
        vehicle: _vehicle,
        initialMaintenanceTypeId: '__car_wash__',
      ),
    );
    await tester.enterText(_field('Current Odometer'), '50100');
    await tester.enterText(_field('Cost'), '75');
    await _cancelThenConfirm(
      tester,
      vehicles,
      save: 'Save Records',
    );
  });

  testWidgets('completing a follow-up is confirmed before saving', (
    tester,
  ) async {
    final vehicles = await _pump(
      tester,
      CompleteFollowUpDialog(
        vehicle: _vehicle,
        record: MaintenanceRecord(
          date: DateTime(2026, 12),
          mileage: 49000,
          serviceType: 'Engine Oil',
          isFollowUpRequired: true,
          isFollowUpCompleted: false,
        ),
      ),
    );
    await tester.enterText(_field('Odometer Reading'), '50100');
    await tester.enterText(_field('Cost'), '75');
    await _cancelThenConfirm(
      tester,
      vehicles,
      save: 'Save Completion',
    );
  });
}
