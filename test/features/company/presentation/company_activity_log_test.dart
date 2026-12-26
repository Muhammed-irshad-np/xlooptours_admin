import 'package:dartz/dartz.dart' hide State;
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:xloop_invoice/core/error/failures.dart';
import 'package:xloop_invoice/features/company/domain/entities/company_entity.dart';
import 'package:xloop_invoice/features/company/domain/repositories/company_repository.dart';
import 'package:xloop_invoice/features/company/domain/usecases/company_usecases.dart';
import 'package:xloop_invoice/features/company/presentation/providers/company_provider.dart';
import 'package:xloop_invoice/features/notifications/domain/entities/notification_entity.dart';
import 'package:xloop_invoice/screens/companies_screen.dart';
import 'package:xloop_invoice/screens/company_form_screen.dart';

import 'activity_log_fakes.dart';

class _Repository implements CompanyRepository {
  _Repository({required this.works});

  final bool works;

  @override
  Future<Either<Failure, List<CompanyEntity>>> getCompanies() async =>
      Right([_acme]);

  @override
  dynamic noSuchMethod(Invocation i) => Future<Either<Failure, void>>.value(
    works ? const Right(null) : const Left(ServerFailure('refused')),
  );
}

final _acme = CompanyEntity(
  id: 'c1',
  companyName: 'Acme',
  createdAt: DateTime(2026),
);

Future<List<NotificationEntity>> _pump(
  WidgetTester tester,
  Widget screen, {
  bool works = true,
}) async {
  tester.view.physicalSize = const Size(1400, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final log = <NotificationEntity>[];
  final repository = _Repository(works: works);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ...activityLogProviders(log),
        ChangeNotifierProvider(
          create: (_) => CompanyProvider(
            getCompaniesUseCase: GetCompanies(repository),
            getCompanyByIdUseCase: GetCompanyById(repository),
            insertCompanyUseCase: InsertCompany(repository),
            updateCompanyUseCase: UpdateCompany(repository),
            deleteCompanyUseCase: DeleteCompany(repository),
          ),
        ),
      ],
      child: ScreenUtilInit(
        designSize: const Size(1400, 2400),
        child: MaterialApp(home: screen),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return log;
}

Future<void> _save(WidgetTester tester, Finder nameField, String name) async {
  await tester.enterText(nameField, name);
  await tester.ensureVisible(find.text('Save Company'));
  await tester.tap(find.text('Save Company'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Confirm & Save'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('adding a company is logged with who did it', (tester) async {
    final log = await _pump(tester, const CompanyFormScreen());
    await _save(tester, find.byType(TextFormField).first, 'Globex');

    expect(log.single.title, 'Company Added');
    expect(log.single.message, 'Company Globex has been added.');
    expect(log.single.userName, 'Test Admin');
  });

  testWidgets('editing a company logs what changed', (tester) async {
    final log = await _pump(tester, CompanyFormScreen(company: _acme));
    await _save(
      tester,
      find.widgetWithText(TextFormField, 'Acme'),
      'Acme Travel',
    );

    expect(log.single.title, 'Company Updated');
    expect(log.single.message, contains("Name: 'Acme' → 'Acme Travel'"));
  });

  testWidgets('a save that failed is not logged', (tester) async {
    final log = await _pump(
      tester,
      CompanyFormScreen(company: _acme),
      works: false,
    );
    await _save(
      tester,
      find.widgetWithText(TextFormField, 'Acme'),
      'Acme Travel',
    );

    expect(log, isEmpty);
    await tester.pumpAndSettle(const Duration(seconds: 10));
  });

  testWidgets('a status change is logged', (tester) async {
    final log = await _pump(tester, const CompaniesScreen());
    // The other switch, in the app bar, shows inactive companies.
    final active = find.byWidgetPredicate((w) => w is Switch && w.value);
    await tester.tap(active);
    await tester.pumpAndSettle();
    expect(log.single.title, 'Company Status Updated');
    expect(log.single.message, 'Company Acme is now INACTIVE.');
  });

  testWidgets('a delete is logged', (tester) async {
    final log = await _pump(tester, const CompaniesScreen());
    await tester.tap(find.byType(PopupMenuButton<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(log.single.title, 'Company Deleted');
    expect(log.single.message, 'Company Acme has been deleted.');
  });
}
