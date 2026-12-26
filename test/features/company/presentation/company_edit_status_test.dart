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

void main() {
  for (final status in ['INACTIVE', 'ACTIVE']) {
    testWidgets('editing an $status company keeps it $status', (tester) async {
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
                    status: status,
                    createdAt: DateTime(2026),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Acme'),
        'Acme Travel',
      );
      final save = find.text('Save Company');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm & Save'));
      await tester.pumpAndSettle();

      expect(repo.saved?.companyName, 'Acme Travel');
      expect(repo.saved?.status, status);
    });
  }
}
