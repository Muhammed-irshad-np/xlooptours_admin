import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:xloop_invoice/features/company/domain/entities/company_entity.dart';
import 'package:xloop_invoice/features/company/presentation/providers/company_provider.dart';
import 'package:xloop_invoice/screens/public/registration_screen.dart';

class _Companies extends ChangeNotifier implements CompanyProvider {
  @override
  Future<CompanyEntity?> getCompanyById(String id) async => CompanyEntity(
    id: id,
    companyName: 'Acme',
    usesCaseCode: true,
    createdAt: DateTime(2026),
  );

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

void main() {
  testWidgets('added case codes can be read, removed and not repeated', (
    tester,
  ) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    tester.view.physicalSize = const Size(1600, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // The test font is far wider than the real one and overflows small fields.
    tester.platformDispatcher.textScaleFactorTestValue = 0.4;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      ChangeNotifierProvider<CompanyProvider>(
        create: (_) => _Companies(),
        child: ScreenUtilInit(
          designSize: const Size(1600, 2400),
          child: const MaterialApp(home: RegistrationScreen(companyId: 'c1')),
        ),
      ),
    );
    // The page has an endless animation, so it never settles.
    Future<void> pump() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }

    Future<void> add(String code) async {
      final field = find.ancestor(
        of: find.byIcon(Icons.add_circle),
        matching: find.byType(TextFormField),
      );
      await tester.enterText(field, code);
      await tester.tap(find.byIcon(Icons.add_circle));
      await pump();
    }

    await pump();
    await add('AB-12');
    final chip = tester.widget<Text>(find.text('AB-12'));
    expect(chip.style!.color!.computeLuminance(), lessThan(0.3));

    await add('AB-12');
    expect(find.text('AB-12'), findsOneWidget);
    expect(find.text('This case code has already been added.'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close).first);
    await pump();
    expect(find.text('AB-12'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });
}
