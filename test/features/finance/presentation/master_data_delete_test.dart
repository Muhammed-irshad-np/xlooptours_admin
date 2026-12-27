import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:xloop_invoice/features/auth/domain/entities/user_entity.dart';
import 'package:xloop_invoice/features/auth/presentation/providers/auth_provider.dart';
import 'package:xloop_invoice/features/finance/domain/entities/expense_category_entity.dart';
import 'package:xloop_invoice/features/finance/domain/entities/finance_policy_entity.dart';
import 'package:xloop_invoice/features/finance/domain/entities/fund_account_entity.dart';
import 'package:xloop_invoice/features/finance/domain/entities/fund_account_type_entity.dart';
import 'package:xloop_invoice/features/finance/presentation/pages/finance_master_data_page.dart';
import 'package:xloop_invoice/features/finance/presentation/providers/finance_provider.dart';
import 'package:xloop_invoice/features/finance/presentation/providers/fund_account_provider.dart';

class _Auth extends ChangeNotifier implements AuthProvider {
  _Auth(this.roleId);

  final String roleId;

  @override
  UserEntity? get user =>
      UserEntity(id: 'u1', email: 'user@example.com', roleId: roleId);

  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Finance extends ChangeNotifier implements FinanceProvider {
  @override
  List<ExpenseCategoryEntity> get categories => [
    ExpenseCategoryEntity(
      id: 'c1',
      name: 'Fuel',
      createdAt: DateTime(2026),
      expenseTypes: const [
        ExpenseTypeEntity(
          id: 't1',
          name: 'Diesel',
          defaultDuration: 'MONTHLY',
          submittedByRole: 'ADMIN',
        ),
      ],
    ),
  ];

  @override
  FinancePolicyEntity get policy => const FinancePolicyEntity();

  @override
  bool get isCategoriesLoading => false;

  @override
  dynamic noSuchMethod(Invocation i) => Future<void>.value();
}

class _Accounts extends ChangeNotifier implements FundAccountProvider {
  @override
  List<FundAccountEntity> get accounts => const [];

  @override
  List<FundAccountTypeEntity> get accountTypes => [
    FundAccountTypeEntity(
      id: 'a1',
      name: 'Wallet',
      codePrefix: 'W',
      createdAt: DateTime(2026),
    ),
  ];

  @override
  bool get isLoading => false;

  @override
  dynamic noSuchMethod(Invocation i) => Future<void>.value();
}

Future<void> _open(WidgetTester tester, String roleId, int tab) async {
  GoogleFonts.config.allowRuntimeFetching = false;
  tester.view.physicalSize = const Size(1600, 2000);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 0.5;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>(create: (_) => _Auth(roleId)),
        ChangeNotifierProvider<FinanceProvider>(create: (_) => _Finance()),
        ChangeNotifierProvider<FundAccountProvider>(
          create: (_) => _Accounts(),
        ),
      ],
      child: ScreenUtilInit(
        designSize: const Size(1600, 2000),
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FinanceMasterDataPage(initialSubTab: tab),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final (role, matcher) in [
    ('super_admin', findsOneWidget),
    ('admin', findsNothing),
  ]) {
    testWidgets('$role: deleting expense categories and types', (t) async {
      await _open(t, role, 0);
      expect(find.byTooltip('Delete Category'), matcher);
      expect(find.byTooltip('Delete Type'), matcher);
      expect(find.byTooltip('Add Subcategory Type'), findsOneWidget);
    });

    testWidgets('$role: deleting account types', (t) async {
      await _open(t, role, 1);
      expect(find.byTooltip('Delete Type'), matcher);
      expect(find.byTooltip('Edit Type'), findsOneWidget);
    });
  }
}
