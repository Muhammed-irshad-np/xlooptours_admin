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
import 'package:xloop_invoice/screens/company_form_screen.dart';

import 'activity_log_fakes.dart';

class _Repository implements CompanyRepository {
  CompanyEntity? saved;

  @override
  Future<Either<Failure, void>> updateCompany(CompanyEntity company) async {
    saved = company;
    return const Right(null);
  }

  @override
  Future<Either<Failure, List<CompanyEntity>>> getCompanies() async =>
      const Right([]);

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

Future<_Repository> _open(
  WidgetTester tester, {
  required bool registered,
  String? number,
}) async {
  tester.view.physicalSize = const Size(1400, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = _Repository();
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
          child: MaterialApp(
            home: CompanyFormScreen(
              company: CompanyEntity(
                id: 'c1',
                companyName: 'Acme',
                vatRegisteredInKSA: registered,
                taxRegistrationNumber: number,
                createdAt: DateTime(2026),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  return repo;
}

Future<void> _save(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Save Company'));
  await tester.tap(find.text('Save Company'));
  await tester.pumpAndSettle();
}

Future<void> _confirm(WidgetTester tester) async {
  await tester.tap(find.text('Confirm & Save'));
  await tester.pumpAndSettle();
}

void main() {
  const number = '300000000000003';

  testWidgets('switching to not registered clears the VAT number', (t) async {
    final repo = await _open(t, registered: true, number: number);
    await t.tap(find.text('Not VAT registered in KSA'));
    await t.pump();
    await _save(t);
    expect(find.text(number), findsNothing);
    await _confirm(t);
    expect(repo.saved?.vatRegisteredInKSA, isFalse);
    expect(repo.saved?.taxRegistrationNumber, isNull);
  });

  testWidgets('the number comes back if the choice is undone', (t) async {
    final repo = await _open(t, registered: true, number: number);
    await t.tap(find.text('Not VAT registered in KSA'));
    await t.pump();
    await t.tap(find.text('VAT registered in KSA'));
    await t.pump();
    await _save(t);
    await _confirm(t);
    expect(repo.saved?.taxRegistrationNumber, number);
  });

  testWidgets('an unrelated edit keeps a number on an older record', (t) async {
    final repo = await _open(t, registered: false, number: number);
    await _save(t);
    await _confirm(t);
    expect(repo.saved?.taxRegistrationNumber, number);
  });

  testWidgets('a registered company needs a VAT number', (t) async {
    final repo = await _open(t, registered: true);
    await _save(t);
    expect(find.textContaining('Enter the VAT number'), findsOneWidget);
    expect(find.text('Confirm & Save'), findsNothing);
    expect(repo.saved, isNull);
  });

  testWidgets('a VAT number of the wrong length is refused', (t) async {
    final repo = await _open(t, registered: true, number: '12');
    await _save(t);
    expect(find.text('VAT number must be exactly 15 digits'), findsOneWidget);
    expect(find.text('Confirm & Save'), findsNothing);
    expect(repo.saved, isNull);
  });

  testWidgets('letters and a 16th digit cannot be typed', (t) async {
    final repo = await _open(t, registered: true, number: '12');
    await t.enterText(
      find.widgetWithText(TextFormField, 'Tax Registration Number *'),
      'AB${number}9',
    );
    await _save(t);
    await _confirm(t);
    expect(repo.saved?.taxRegistrationNumber, number);
  });
}
