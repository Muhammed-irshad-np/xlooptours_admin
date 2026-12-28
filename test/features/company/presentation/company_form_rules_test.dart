import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:xloop_invoice/core/error/failures.dart';
import 'package:xloop_invoice/features/company/domain/entities/company_entity.dart';
import 'package:xloop_invoice/features/company/domain/repositories/company_repository.dart';
import 'package:xloop_invoice/features/company/domain/usecases/company_usecases.dart';
import 'package:xloop_invoice/features/company/presentation/providers/company_provider.dart';
import 'package:xloop_invoice/screens/companies_screen.dart';
import 'package:xloop_invoice/screens/company_form_screen.dart';

import 'activity_log_fakes.dart';

class _Repository implements CompanyRepository {
  _Repository(this.answer);
  final Either<Failure, List<CompanyEntity>> answer;
  CompanyEntity? saved;

  @override
  Future<Either<Failure, void>> updateCompany(CompanyEntity company) async {
    saved = company;
    return const Right(null);
  }

  @override
  Future<Either<Failure, List<CompanyEntity>>> getCompanies() async => answer;

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

final _acme = CompanyEntity(
  id: 'c1',
  companyName: 'Acme',
  country: 'Saudi Arabia',
  buildingNumber: '7001',
  district: 'Olaya',
  addressAdditionalNumber: '2002',
  postalCode: '12211',
  usesCaseCode: true,
  caseCodeLabel: 'Project Code',
  caseCodes: const ['aw-1'],
  createdAt: DateTime(2026),
);

Future<_Repository> _open(
  WidgetTester tester,
  Widget screen, {
  Either<Failure, List<CompanyEntity>>? answer,
}) async {
  tester.view.physicalSize = const Size(1400, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = _Repository(answer ?? Right([_acme]));
  await tester.pumpWidget(
    MultiProvider(
      providers: activityLogProviders(),
      child: ChangeNotifierProvider(
        create: (_) => CompanyProvider(
          getCompaniesUseCase: GetCompanies(repo),
          getCompanyByIdUseCase: GetCompanyById(repo),
          insertCompanyUseCase: InsertCompany(repo),
          updateCompanyUseCase: UpdateCompany(repo),
          deleteCompanyUseCase: DeleteCompany(repo),
        ),
        child: ScreenUtilInit(
          designSize: const Size(1400, 2400),
          child: MaterialApp(home: screen),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

Future<void> _type(WidgetTester tester, String label, String text) =>
    tester.enterText(find.widgetWithText(TextFormField, label), text);

Future<void> _press(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

void main() {
  const codeLabel = 'Case Code Label (e.g. "Project Code")';

  testWidgets('a number is not a name, and a wrong email is refused', (
    t,
  ) async {
    await _open(t, CompanyFormScreen(company: _acme));
    await _type(t, 'Company Name *', '12345');
    await _type(t, 'Email', 'ops@acme');
    await _press(t, 'Save Company');
    expect(
      find.text('Company name must contain at least one letter'),
      findsOneWidget,
    );
    expect(find.text('Please enter a valid email address.'), findsOneWidget);
    expect(find.text('Confirm & Save'), findsNothing);
  });

  testWidgets('address numbers drop letters; an empty label gets the default', (
    t,
  ) async {
    final repo = await _open(t, CompanyFormScreen(company: _acme));
    await _type(t, 'Building number', 'AB12-3');
    await _type(t, 'Postal code', 'ABCD');
    await _type(t, codeLabel, ' ');
    await _press(t, 'Save Company');
    await _press(t, 'Confirm & Save');
    expect(repo.saved?.buildingNumber, '123');
    expect(repo.saved?.postalCode, isNull);
    expect(repo.saved?.caseCodeLabel, 'Case Code');
  });

  testWidgets('an older letter in an address number is pointed out', (t) async {
    await _open(
      t,
      CompanyFormScreen(company: _acme.copyWith(postalCode: 'ABCD')),
    );
    await _press(t, 'Save Company');
    expect(find.text('Postal code can only contain numbers'), findsOneWidget);
  });

  testWidgets('aw1 is the saved aw-1; bx2 is added as BX-2', (t) async {
    await _open(t, CompanyFormScreen(company: _acme));
    await _type(t, 'Add Case Code', 'aw1');
    await t.tap(find.byIcon(Icons.add));
    await t.pump();
    expect(find.text('Case code already exists'), findsOneWidget);
    expect(find.byType(Chip), findsOneWidget);
    await _type(t, 'Add Case Code', 'bx2');
    await t.tap(find.byIcon(Icons.add));
    await t.pumpAndSettle(const Duration(seconds: 6));
    expect(find.widgetWithText(Chip, 'BX-2'), findsOneWidget);
  });

  testWidgets('View Details shows the whole form', (t) async {
    await _open(t, const CompaniesScreen());
    await t.tap(find.byTooltip('View Details'));
    await t.pumpAndSettle();
    for (final text in [
      'Saudi Arabia',
      '7001',
      'Olaya',
      '2002',
      '12211',
      'Project Code',
      'Not VAT registered in KSA',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
  });

  testWidgets('searching narrows the list and the X brings it back', (t) async {
    await _open(t, const CompaniesScreen());
    await t.enterText(find.byType(TextField), 'zzz');
    await t.pump();
    expect(find.text('Acme'), findsNothing);
    expect(find.text('No companies match your search'), findsOneWidget);
    await t.tap(find.byTooltip('Clear search'));
    await t.pump();
    expect(find.text('Acme'), findsOneWidget);
  });

  testWidgets('a failed load offers Try again, not Add First Company', (
    t,
  ) async {
    await _open(
      t,
      const CompaniesScreen(),
      answer: const Left(ServerFailure('No internet connection.')),
    );
    expect(find.text('Error: No internet connection.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Add First Company'), findsNothing);
  });
}
