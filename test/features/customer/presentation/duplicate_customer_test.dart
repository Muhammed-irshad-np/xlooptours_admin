import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:xloop_invoice/features/company/domain/entities/company_entity.dart';
import 'package:xloop_invoice/features/company/presentation/providers/company_provider.dart';
import 'package:xloop_invoice/features/customer/domain/entities/customer_entity.dart';
import 'package:xloop_invoice/features/customer/presentation/providers/customer_provider.dart';
import 'package:xloop_invoice/screens/customer_form_screen.dart';

class _Companies extends ChangeNotifier implements CompanyProvider {
  @override
  List<CompanyEntity> get companies => const [];

  @override
  Future<void> loadCompanies() async {}

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

class _Customers extends ChangeNotifier implements CustomerProvider {
  @override
  List<CustomerEntity> customers = [];

  @override
  Future<void> fetchAllCustomers() async {
    customers = [_customer('t1', 'Sara Ali', '+966 500000000')];
  }

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

CustomerEntity _customer(String id, String name, String phone) =>
    CustomerEntity(
      id: id,
      name: name,
      phone: phone,
      createdAt: DateTime(2026),
    );

/// Opens the form filled in with [customer], as an edit. Edits and new
/// customers go through the same check.
Future<void> _open(WidgetTester tester, CustomerEntity customer) async {
  tester.view.physicalSize = const Size(1400, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<CompanyProvider>(create: (_) => _Companies()),
        ChangeNotifierProvider<CustomerProvider>(create: (_) => _Customers()),
      ],
      child: ScreenUtilInit(
        designSize: const Size(1400, 2400),
        child: MaterialApp(home: CustomerFormScreen(customer: customer)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _press(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Save Customer'));
  await tester.tap(find.text('Save Customer'));
  await tester.pumpAndSettle();
}

void main() {
  final warning = find.textContaining('is already a customer');
  final confirmSave = find.text('Confirm & Save');

  Future<void> changePhoneTo(WidgetTester t, String phone) async {
    await t.enterText(find.widgetWithText(TextFormField, '511111111'), phone);
    await _press(t);
  }

  testWidgets('same name and phone warns; Go Back stops the save', (t) async {
    await _open(t, _customer('t2', 'sara ali', '+966 511111111'));
    await changePhoneTo(t, '500000000');
    expect(warning, findsOneWidget);
    await t.tap(find.text('Go Back'));
    await t.pumpAndSettle();
    expect(confirmSave, findsNothing);
  });

  testWidgets('Continue goes on to the normal confirmation', (t) async {
    await _open(t, _customer('t2', 'Sara Ali', '+966 511111111'));
    await changePhoneTo(t, '500000000');
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    expect(confirmSave, findsOneWidget);
  });

  testWidgets('same name with another phone does not warn', (t) async {
    await _open(t, _customer('t2', 'Sara Ali', '+966 511111111'));
    await changePhoneTo(t, '522222222');
    expect(warning, findsNothing);
    expect(confirmSave, findsOneWidget);
  });

  testWidgets('saving a customer unchanged does not warn', (t) async {
    await _open(t, _customer('t1', 'Sara Ali', '+966 500000000'));
    await _press(t);
    expect(warning, findsNothing);
    expect(confirmSave, findsOneWidget);
  });

  testWidgets('a short number and a name of digits are refused', (t) async {
    await _open(t, _customer('t2', 'Sara Ali', '+966 511111111'));
    await t.enterText(find.widgetWithText(TextFormField, 'Sara'), '12345');
    await changePhoneTo(t, '12');
    expect(
      find.text('First name must contain at least one letter'),
      findsOneWidget,
    );
    expect(find.textContaining('too short'), findsOneWidget);
    expect(confirmSave, findsNothing);
  });

  testWidgets('the leading 0 is dropped before saving', (t) async {
    await _open(t, _customer('t2', 'Sara Ali', '+966 511111111'));
    await changePhoneTo(t, '0522222222');
    expect(find.text('+966 522222222'), findsOneWidget);
  });

  testWidgets('an older number of the wrong length can stay', (t) async {
    await _open(t, _customer('t2', 'Sara Ali', '+966 12'));
    await _press(t);
    expect(confirmSave, findsOneWidget);
  });
}
