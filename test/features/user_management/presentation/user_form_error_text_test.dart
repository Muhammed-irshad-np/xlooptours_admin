import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
  List<EmployeeEntity> get employees => const [];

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

void main() {
  testWidgets('a long name error is shown in full', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    tester.view.physicalSize = const Size(1400, 1400);
    tester.view.devicePixelRatio = 1;
    // The test font is far wider than the real one, so shrink it to about the
    // real width; the message still needs more than one line.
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
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Display name'),
      'Sara123',
    );
    await tester.tap(find.text('Create User').last);
    await tester.pumpAndSettle();

    final error = find.textContaining('Display name can only contain');
    expect(error, findsOneWidget);
    final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(of: error, matching: find.byType(RichText)),
    );
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(paragraph.size.height, greaterThan(12));
  });
}
