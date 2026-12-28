import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:xloop_invoice/features/auth/domain/entities/user_entity.dart';
import 'package:xloop_invoice/features/auth/presentation/providers/auth_provider.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_entity.dart';
import 'package:xloop_invoice/features/employee/presentation/providers/employee_provider.dart';
import 'package:xloop_invoice/features/user_management/domain/entities/managed_user_entity.dart';
import 'package:xloop_invoice/features/user_management/domain/entities/role_entity.dart';
import 'package:xloop_invoice/features/user_management/presentation/providers/user_management_provider.dart';
import 'package:xloop_invoice/features/user_management/presentation/widgets/user_form_dialog.dart';

class _Auth extends ChangeNotifier implements AuthProvider {
  @override
  UserEntity? get user => const UserEntity(id: 'u1', roleId: 'super_admin');

  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Employees extends ChangeNotifier implements EmployeeProvider {
  @override
  List<EmployeeEntity> get employees => [
    for (final (id, email) in [
      ('Omar', 'Omar@xloop.test'),
      ('Sara', 'sara@xloop.test'),
      ('Zaid', ''),
    ])
      EmployeeEntity.empty().copyWith(id: id, fullName: id, email: email),
  ];

  @override
  bool get isLoading => false;

  @override
  dynamic noSuchMethod(Invocation i) => Future<void>.value();
}

class _Users extends ChangeNotifier implements UserManagementProvider {
  @override
  List<ManagedUserEntity> get users => const [];

  @override
  List<RoleEntity> get roles => const [];

  @override
  dynamic noSuchMethod(Invocation i) => null;
}

String _email(WidgetTester tester) => tester
    .widget<TextFormField>(
      find.widgetWithText(TextFormField, 'Login email (username)'),
    )
    .controller!
    .text;

Future<void> _link(WidgetTester tester, String? id) async {
  // The dropdown's own class differs between main and development.
  final dynamic field = tester.widget(
    find
        .ancestor(
          of: find.text('Employee'),
          matching: find.byWidgetPredicate(
            (w) => '${w.runtimeType}'.contains('FormField<String?>'),
          ),
        )
        .last,
  );
  field.onChanged(id);
  await tester.pump();
}

void main() {
  Future<void> pump(WidgetTester tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    tester.view.physicalSize = const Size(1400, 1400);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 0.5;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>(create: (_) => _Auth()),
          ChangeNotifierProvider<EmployeeProvider>(create: (_) => _Employees()),
          ChangeNotifierProvider<UserManagementProvider>(
            create: (_) => _Users(),
          ),
        ],
        child: ScreenUtilInit(
          designSize: const Size(1400, 1400),
          child: const MaterialApp(home: Scaffold(body: UserFormDialog())),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('the login email follows the linked employee', (tester) async {
    await pump(tester);
    await _link(tester, 'Omar');
    expect(_email(tester), 'omar@xloop.test');
    await _link(tester, 'Sara');
    expect(_email(tester), 'sara@xloop.test');
    await _link(tester, 'Zaid');
    expect(_email(tester), isEmpty, reason: 'must not keep Sara\'s email');
    await _link(tester, 'Omar');
    await _link(tester, null);
    expect(_email(tester), isEmpty);
  });

  testWidgets('an email the admin typed is kept', (tester) async {
    await pump(tester);
    await _link(tester, 'Omar');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Login email (username)'),
      'own@xloop.test',
    );
    await _link(tester, 'Sara');
    expect(_email(tester), 'own@xloop.test');
  });
}
