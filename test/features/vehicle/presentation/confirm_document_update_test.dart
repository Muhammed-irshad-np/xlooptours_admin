import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:xloop_invoice/core/utils/update_dialog_helper.dart';
import 'package:xloop_invoice/features/auth/domain/entities/user_entity.dart';
import 'package:xloop_invoice/features/auth/presentation/providers/auth_provider.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_documents.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_entity.dart';
import 'package:xloop_invoice/features/employee/presentation/providers/employee_provider.dart';
import 'package:xloop_invoice/features/finance/domain/entities/expense_category_entity.dart';
import 'package:xloop_invoice/features/finance/domain/entities/expense_entity.dart';
import 'package:xloop_invoice/features/finance/domain/entities/finance_policy_entity.dart';
import 'package:xloop_invoice/features/finance/domain/entities/fund_account_entity.dart';
import 'package:xloop_invoice/features/finance/presentation/providers/finance_provider.dart';
import 'package:xloop_invoice/features/finance/presentation/providers/fund_account_provider.dart';
import 'package:xloop_invoice/features/notifications/domain/entities/notification_entity.dart';
import 'package:xloop_invoice/features/notifications/presentation/providers/notification_provider.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/odometer_reading_entity.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/odometer_validation.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_documents.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_entity.dart';
import 'package:xloop_invoice/features/vehicle/presentation/providers/odometer_provider.dart';
import 'package:xloop_invoice/features/vehicle/presentation/providers/vehicle_provider.dart';
import 'package:xloop_invoice/features/vehicle/presentation/widgets/authorize_driver_to_vehicle_dialog.dart';
import 'package:xloop_invoice/features/vehicle/presentation/widgets/odometer_entry_dialog.dart';
import 'package:xloop_invoice/features/xloop_vault/domain/entities/vault_data.dart';
import 'package:xloop_invoice/features/xloop_vault/presentation/providers/vault_provider.dart';

final _employee = EmployeeEntity(
  id: 'e1',
  fullName: 'Test Driver',
  position: 'Driver',
  email: 'driver@example.com',
  phoneNumber: '500000000',
  nationality: 'Indian',
  idType: 'Iqama',
  idNumber: '1',
  gender: 'Male',
  iqama: IqamaDocument(number: '2233', expiryDate: DateTime(2026, 12, 4)),
);

final _vehicle = VehicleEntity(
  id: 'v1',
  make: 'Toyota',
  model: 'Hiace',
  year: 2024,
  color: 'White',
  plateNumber: 'ABC 123',
  type: 'Van',
  isActive: true,
  currentOdometer: 50000,
  tafweeds: [
    TafweedRecord(
      driverId: 'e1',
      issuedDate: DateTime(2026, 1, 5),
      expiryDate: DateTime(2026, 12, 6),
    ),
  ],
);

final _vault = VaultData(
  license: CommercialLicense(
    expiryDate: DateTime(2026, 12, 9),
    registrationNo: 'CR-77',
  ),
  vatCertificate: const VatCertificate(),
);

/// Every write the dialogs try. Each one fails, so nothing after it runs.
final _writes = <String>[];

Future<Never> _write(String name) async {
  _writes.add(name);
  throw StateError('stop here');
}

class _Employees extends ChangeNotifier implements EmployeeProvider {
  @override
  List<EmployeeEntity> get employees => [_employee];

  @override
  bool get isLoading => false;

  @override
  dynamic noSuchMethod(Invocation i) => i.memberName == #updateEmployee
      ? _write('employee')
      : Future<void>.value();
}

class _Vehicles extends ChangeNotifier implements VehicleProvider {
  @override
  List<VehicleEntity> get vehicles => [_vehicle];

  @override
  Future<void> updateVehicle(VehicleEntity vehicle) => _write('vehicle');

  @override
  dynamic noSuchMethod(Invocation i) => Future<void>.value();
}

class _Vault extends ChangeNotifier implements VaultProvider {
  @override
  VaultData? get vaultData => _vault;

  @override
  dynamic noSuchMethod(Invocation i) => i.memberName == #updateVaultData
      ? _write('vault')
      : Future<void>.value();
}

class _Odometer extends ChangeNotifier implements OdometerProvider {
  @override
  OdometerReadingEntity? lastAcceptedFor(VehicleEntity vehicle) => null;

  @override
  dynamic noSuchMethod(Invocation i) => switch (i.memberName) {
    #validate => const OdometerValidationResult(
      severity: OdometerSeverity.ok,
      flags: [],
      title: '',
      message: '',
    ),
    #loadReadings => Future.value(<OdometerReadingEntity>[]),
    #record => _write('odometer'),
    _ => Future<void>.value(),
  };
}

class _Auth extends ChangeNotifier implements AuthProvider {
  @override
  UserEntity? get user => const UserEntity(id: 'u1', email: 'user@example.com');

  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Notifications extends ChangeNotifier implements NotificationProvider {
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Finance extends ChangeNotifier implements FinanceProvider {
  @override
  List<ExpenseEntity> get expenses => const [];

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

Future<void> _open(
  WidgetTester tester,
  void Function(BuildContext context) open,
) async {
  _writes.clear();
  GoogleFonts.config.allowRuntimeFetching = false;
  tester.view.physicalSize = const Size(1440, 1400);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 0.5;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<EmployeeProvider>(create: (_) => _Employees()),
        ChangeNotifierProvider<VehicleProvider>(create: (_) => _Vehicles()),
        ChangeNotifierProvider<VaultProvider>(create: (_) => _Vault()),
        ChangeNotifierProvider<OdometerProvider>(create: (_) => _Odometer()),
        ChangeNotifierProvider<AuthProvider>(create: (_) => _Auth()),
        ChangeNotifierProvider<NotificationProvider>(
          create: (_) => _Notifications(),
        ),
        ChangeNotifierProvider<FinanceProvider>(create: (_) => _Finance()),
        ChangeNotifierProvider<FundAccountProvider>(
          create: (_) => _FundAccounts(),
        ),
      ],
      child: ScreenUtilInit(
        designSize: const Size(1440, 900),
        builder: (_, __) => MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => open(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void Function(BuildContext) _alert(String id, String relatedId) =>
    (context) => UpdateDialogHelper.showUpdateDialog(
      context,
      NotificationEntity(
        id: id,
        title: '',
      message: '',
        timestamp: DateTime(2026),
        relatedId: relatedId,
      ),
    );

/// Cancel must save nothing and keep the form; confirming must save once.
Future<void> _cancelThenConfirm(
  WidgetTester tester, {
  required String save,
  required String title,
  required List<String> shows,
  required String write,
}) async {
  final confirm = find.text('Confirm & Save');
  await tester.tap(find.text(save));
  await tester.pumpAndSettle();
  expect(find.text(title), findsOneWidget);
  for (final text in shows) {
    expect(find.text(text), findsWidgets, reason: text);
  }
  expect(_writes, isEmpty);

  await tester.tap(find.text('Cancel').last);
  await tester.pumpAndSettle();
  expect(_writes, isEmpty);
  expect(confirm, findsNothing);
  expect(find.text(save), findsOneWidget);

  await tester.tap(find.text(save));
  await tester.pumpAndSettle();
  await tester.tap(confirm);
  await tester.pumpAndSettle(const Duration(seconds: 10));
  expect(_writes, [write]);
}

void main() {
  testWidgets('an employee document is confirmed before saving', (t) async {
    await _open(t, _alert('expiry_e1_Iqama', 'e1'));
    await _cancelThenConfirm(
      t,
      save: 'Save',
      title: 'Confirm Update Iqama',
      shows: ['Test Driver', '2233', 'Current expiry', '04 Dec 2026'],
      write: 'employee',
    );
  });

  testWidgets('a tafweed update is confirmed before saving', (t) async {
    await _open(t, _alert('v_expiry_v1_Tafweed_e1', 'v1'));
    await _cancelThenConfirm(
      t,
      save: 'Save',
      title: 'Confirm Update Tafweed',
      shows: ['Toyota Hiace (ABC 123)', 'Test Driver', '05 Jan 2026'],
      write: 'vehicle',
    );
  });

  testWidgets('a company document is confirmed before saving', (t) async {
    await _open(t, _alert('vault_Commercial_License', 'vault'));
    await _cancelThenConfirm(
      t,
      save: 'Save',
      title: 'Confirm Update Commercial License',
      shows: ['CR-77', '09 Dec 2026'],
      write: 'vault',
    );
  });

  testWidgets('an odometer reading is confirmed before saving', (t) async {
    await _open(
      t,
      (context) => OdometerEntryDialog.show(context, vehicle: _vehicle),
    );
    await t.enterText(find.byType(TextField).first, '51234');
    await t.pumpAndSettle();
    await _cancelThenConfirm(
      t,
      save: 'Save reading',
      title: 'Confirm Odometer Reading',
      shows: ['51,234 km'],
      write: 'odometer',
    );
  });

  testWidgets('authorizing without a date asks for it, not to confirm', (
    t,
  ) async {
    await _open(
      t,
      (context) => showDialog<void>(
        context: context,
        builder: (_) => AuthorizeDriverToVehicleDialog(vehicle: _vehicle),
      ),
    );
    await t.tap(find.byType(ElevatedButton).last);
    await t.pump();
    expect(find.text('Confirm & Save'), findsNothing);
    expect(_writes, isEmpty);
    await t.pumpAndSettle(const Duration(seconds: 10));
  });

  testWidgets('authorizing a driver is confirmed before saving', (t) async {
    await _open(
      t,
      (context) => showDialog<void>(
        context: context,
        builder: (_) => AuthorizeDriverToVehicleDialog(
          vehicle: _vehicle.copyWith(tafweeds: const []),
        ),
      ),
    );
    await t.tap(find.text('Select Driver'));
    await t.pumpAndSettle();
    await t.tap(find.text('Test Driver').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Tafweed Expiry Date'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Next month'));
    await t.pumpAndSettle();
    await t.tap(find.text('15'));
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    await _cancelThenConfirm(
      t,
      save: 'Authorize',
      title: 'Confirm Tafweed Authorization',
      shows: ['Toyota Hiace (ABC 123)', 'Test Driver', 'New expiry'],
      write: 'vehicle',
    );
  });
}
