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

final _acme = CompanyEntity(
  id: 'c1',
  companyName: 'Acme Travel',
  createdAt: DateTime(2026),
);

class _Repository implements CompanyRepository {
  @override
  Future<Either<Failure, List<CompanyEntity>>> getCompanies() async =>
      Right([_acme]);

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

Future<void> _saveWithName(
  WidgetTester tester,
  String name, {
  CompanyEntity? company,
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
          child: MaterialApp(home: CompanyFormScreen(company: company)),
        ),
      ),
    ),
  );
  await tester.enterText(find.byType(TextFormField).first, name);
  await tester.ensureVisible(find.text('Save Company'));
  await tester.tap(find.text('Save Company'));
  await tester.pumpAndSettle();
}

void main() {
  final warning = find.textContaining(
    'A company with this name already exists',
  );
  final confirmSave = find.text('Confirm & Save');

  testWidgets('a name in use warns, and Go Back stops the save', (t) async {
    await _saveWithName(t, ' acme  travel ');
    expect(warning, findsOneWidget);
    await t.tap(find.text('Go Back'));
    await t.pumpAndSettle();
    expect(confirmSave, findsNothing);
  });

  testWidgets('Continue goes on to the normal confirmation', (t) async {
    await _saveWithName(t, 'Acme Travel');
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    expect(confirmSave, findsOneWidget);
  });

  testWidgets('a new name does not warn', (t) async {
    await _saveWithName(t, 'Beta Tours');
    expect(warning, findsNothing);
    expect(confirmSave, findsOneWidget);
  });

  testWidgets('editing a company with its own name does not warn', (t) async {
    await _saveWithName(t, 'Acme Travel', company: _acme);
    expect(warning, findsNothing);
    expect(confirmSave, findsOneWidget);
  });
}
