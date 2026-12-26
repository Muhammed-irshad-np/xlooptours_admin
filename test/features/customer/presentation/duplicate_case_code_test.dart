import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:xloop_invoice/features/company/domain/entities/company_entity.dart';
import 'package:xloop_invoice/features/company/presentation/providers/company_provider.dart';
import 'package:xloop_invoice/features/customer/domain/entities/customer_entity.dart';
import 'package:xloop_invoice/screens/customer_form_screen.dart';

class _Companies extends ChangeNotifier implements CompanyProvider {
  @override
  List<CompanyEntity> get companies => [
    CompanyEntity(
      id: 'c1',
      companyName: 'Acme',
      usesCaseCode: true,
      caseCodes: const ['AB-1', 'AB-2'],
      createdAt: DateTime(2026),
    ),
  ];

  @override
  Future<void> loadCompanies() async {}

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

/// Opens a customer who already has AB-1 and tries to add [code].
Future<void> _add(WidgetTester tester, String code) async {
  tester.view.physicalSize = const Size(1400, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider<CompanyProvider>(
      create: (_) => _Companies(),
      child: ScreenUtilInit(
        designSize: const Size(1400, 2400),
        child: MaterialApp(
          home: CustomerFormScreen(
            customer: CustomerEntity(
              id: 't1',
              name: 'Sara Ali',
              phone: '+966 500000000',
              companyId: 'c1',
              assignedCaseCodes: const ['AB-1'],
              createdAt: DateTime(2026),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  final field = find.widgetWithText(TextFormField, 'Add New Case Code');
  await tester.ensureVisible(field);
  await tester.enterText(field, code);
  await tester.tap(find.byIcon(Icons.add_circle));
  await tester.pump();
}

String _typed(WidgetTester tester) => tester
    .widget<TextFormField>(
      find.widgetWithText(TextFormField, 'Add New Case Code'),
    )
    .controller!
    .text;

List<String> _ticked(WidgetTester tester) => tester
    .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
    .where((tile) => tile.value == true)
    .map((tile) => (tile.title! as Text).data!)
    .toList();

void main() {
  testWidgets('a code the customer has warns and stays typed', (t) async {
    await _add(t, 'AB-1');
    expect(find.textContaining('already assigned'), findsOneWidget);
    expect(_typed(t), 'AB-1');
    expect(_ticked(t), ['AB-1']);
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('a code the company has warns and is ticked', (t) async {
    await _add(t, 'AB-2');
    expect(find.textContaining('already exists'), findsOneWidget);
    expect(_typed(t), isEmpty);
    expect(_ticked(t), ['AB-1', 'AB-2']);
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('a new code is added without a warning', (t) async {
    await _add(t, 'AB-3');
    expect(find.textContaining('already'), findsNothing);
    expect(_ticked(t), ['AB-1', 'AB-3']);
  });
}
