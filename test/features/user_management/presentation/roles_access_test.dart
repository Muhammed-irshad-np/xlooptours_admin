import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:xloop_invoice/core/rbac/permission.dart';
import 'package:xloop_invoice/features/auth/domain/entities/user_entity.dart';
import 'package:xloop_invoice/features/auth/presentation/providers/auth_provider.dart';
import 'package:xloop_invoice/features/notifications/domain/entities/notification_entity.dart';
import 'package:xloop_invoice/features/notifications/presentation/providers/notification_provider.dart';
import 'package:xloop_invoice/features/user_management/domain/entities/managed_user_entity.dart';
import 'package:xloop_invoice/features/user_management/domain/entities/role_entity.dart';
import 'package:xloop_invoice/features/user_management/presentation/pages/user_management_screen.dart';
import 'package:xloop_invoice/features/user_management/presentation/providers/user_management_provider.dart';
import 'package:xloop_invoice/features/user_management/presentation/widgets/role_form_dialog.dart';

class _Auth extends ChangeNotifier implements AuthProvider {
  _Auth(this.user);

  @override
  final UserEntity? user;

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

class _Notifications extends ChangeNotifier implements NotificationProvider {
  @override
  List<NotificationEntity> get notifications => const [];

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

const _officeStaff = RoleEntity(
  id: 'office_staff',
  name: 'Office Staff',
  isSystem: true,
  permissions: [AppPermission.viewDashboard],
);

class _Users extends ChangeNotifier implements UserManagementProvider {
  int roleEdits = 0;

  @override
  List<ManagedUserEntity> get users => const [];
  @override
  List<RoleEntity> get roles => const [_officeStaff];
  @override
  bool get isLoading => false;
  @override
  String? get errorMessage => null;
  @override
  Future<void> loadInitialData() async {}
  @override
  Future<bool> editRole(RoleEntity role) async {
    roleEdits++;
    return false;
  }

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

Future<_Users> _open(WidgetTester tester, String roleId, Widget home) async {
  GoogleFonts.config.allowRuntimeFetching = false;
  tester.view.physicalSize = const Size(1920, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final users = _Users();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => _Auth(UserEntity(id: 'u1', roleId: roleId)),
        ),
        ChangeNotifierProvider<NotificationProvider>(
          create: (_) => _Notifications(),
        ),
        ChangeNotifierProvider<UserManagementProvider>.value(value: users),
      ],
      child: ScreenUtilInit(
        designSize: const Size(1920, 1400),
        child: MaterialApp(home: home),
      ),
    ),
  );
  await tester.pump();
  return users;
}

void main() {
  testWidgets('an admin does not get the Roles & Permissions tab', (t) async {
    await _open(t, 'admin', const UserManagementScreen());
    expect(find.text('User Accounts'), findsOneWidget);
    expect(find.text('Roles & Permissions'), findsNothing);
  });

  testWidgets('a super admin does', (t) async {
    await _open(t, 'super_admin', const UserManagementScreen());
    expect(find.text('Roles & Permissions'), findsOneWidget);
  });

  for (final (role, edits) in [('admin', 0), ('super_admin', 1)]) {
    testWidgets('saving a role as $role makes $edits change(s)', (t) async {
      final users = await _open(
        t,
        role,
        const Scaffold(body: RoleFormDialog(roleToEdit: _officeStaff)),
      );
      await t.tap(find.byType(ElevatedButton).last);
      await t.pump();
      expect(users.roleEdits, edits);
      await t.pump(const Duration(seconds: 10));
    });
  }
}
