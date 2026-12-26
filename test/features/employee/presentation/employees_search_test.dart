import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:xloop_invoice/features/auth/domain/entities/user_entity.dart';
import 'package:xloop_invoice/features/auth/presentation/providers/auth_provider.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_entity.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_role_entity.dart';
import 'package:xloop_invoice/features/employee/presentation/providers/employee_provider.dart';
import 'package:xloop_invoice/features/notifications/domain/entities/notification_entity.dart';
import 'package:xloop_invoice/features/notifications/presentation/providers/notification_provider.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_entity.dart';
import 'package:xloop_invoice/features/vehicle/presentation/providers/vehicle_provider.dart';
import 'package:xloop_invoice/features/xloop_vault/presentation/providers/vault_provider.dart';
import 'package:xloop_invoice/screens/employees_screen.dart';

class _Auth extends ChangeNotifier implements AuthProvider {
  @override
  UserEntity? get user => const UserEntity(id: 'u1', email: 'user@example.com');

  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Employees extends ChangeNotifier implements EmployeeProvider {
  @override
  List<EmployeeEntity> get employees => [
    for (final name in ['Omar', 'Sara'])
      EmployeeEntity.empty().copyWith(id: name, fullName: name),
  ];

  @override
  List<EmployeeRoleEntity> get roles => const [];

  @override
  dynamic noSuchMethod(Invocation i) => Future<void>.value();
}

class _Vehicles extends ChangeNotifier implements VehicleProvider {
  @override
  List<VehicleEntity> get vehicles => const [];

  @override
  dynamic noSuchMethod(Invocation i) => Future<void>.value();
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
  dynamic noSuchMethod(Invocation i) => Future<bool>.value(true);
}

void main() {
  testWidgets('X clears the search and shows everyone again', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 0.5;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>(create: (_) => _Auth()),
          ChangeNotifierProvider<EmployeeProvider>(create: (_) => _Employees()),
          ChangeNotifierProvider<VehicleProvider>(create: (_) => _Vehicles()),
          ChangeNotifierProvider<VaultProvider>(create: (_) => _Vault()),
          ChangeNotifierProvider<NotificationProvider>(
            create: (_) => _Notifications(),
          ),
        ],
        child: ScreenUtilInit(
          designSize: const Size(1440, 900),
          child: const MaterialApp(home: EmployeesScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sara'), findsOneWidget);
    expect(find.byTooltip('Clear search'), findsNothing);

    final search = find.byType(TextField).first;
    await tester.enterText(search, 'omar');
    await tester.pumpAndSettle();
    expect(find.text('Sara'), findsNothing);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('Sara'), findsOneWidget);
    expect(tester.widget<TextField>(search).controller!.text, isEmpty);
    expect(find.byTooltip('Clear search'), findsNothing);
  });
}
