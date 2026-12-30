import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_entity.dart';

import 'employee_form_test_app.dart';

void main() {
  // Saved before the length was checked.
  final employee = EmployeeEntity.empty().copyWith(
    id: 'e1',
    fullName: 'Omar Said',
    countryCode: '+966',
    phoneNumber: '5012',
  );

  testWidgets('a new number of the wrong length stops the save', (
    tester,
  ) async {
    await pumpEmployeeForm(tester, employee: employee);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Primary Contact *'),
      '50123',
    );
    await tapSave(tester);

    expect(
      find.text('Number is too short: enter 9 digits for Saudi Arabia'),
      findsOneWidget,
    );
    expect(find.text('Confirm & Save'), findsNothing);
    await clearMessage(tester);
  });

  testWidgets('an old number of the wrong length does not', (tester) async {
    await pumpEmployeeForm(tester, employee: employee);
    await tapSave(tester);

    expect(find.text('Confirm & Save'), findsOneWidget);
  });

  group('while typing, without pressing Save,', () {
    final phone = find.widgetWithText(TextFormField, 'Primary Contact *');
    const tooShort = 'Number is too short: enter 9 digits for Saudi Arabia';
    const tooLong = 'Number is too long: enter 9 digits for Saudi Arabia';

    Future<void> type(WidgetTester tester, Finder field, String digits) async {
      var text = '';
      for (final digit in digits.split('')) {
        text += digit;
        await tester.enterText(field, text);
        await tester.pump();
        text = tester.widget<TextFormField>(field).controller!.text;
      }
    }

    String textOf(WidgetTester tester, Finder field) =>
        tester.widget<TextFormField>(field).controller!.text;

    testWidgets('a short number shows the message until it is complete', (
      tester,
    ) async {
      await pumpEmployeeForm(tester);
      expect(find.text(tooShort), findsNothing);
      await type(tester, phone, '50123');
      expect(find.text(tooShort), findsOneWidget);
      await type(tester, phone, '501234567');
      expect(find.text(tooShort), findsNothing);
    });

    testWidgets('extra digits are not accepted', (tester) async {
      await pumpEmployeeForm(tester);
      await type(tester, phone, '50123456789');
      expect(textOf(tester, phone), '501234567');
      await tester.enterText(phone, '');
      await type(tester, phone, '050123456789');
      expect(textOf(tester, phone), '0501234567');
    });

    testWidgets('a long pasted number is kept and reported', (tester) async {
      await pumpEmployeeForm(tester);
      await tester.enterText(phone, '966501234567');
      await tester.pump();
      expect(textOf(tester, phone), '966501234567');
      expect(find.text(tooLong), findsOneWidget);
    });

    testWidgets('changing the country code checks the number again', (
      tester,
    ) async {
      await pumpEmployeeForm(tester);
      await type(tester, phone, '501234567');
      tester
          .widget<DropdownButtonFormField<String>>(
            find.widgetWithText(DropdownButtonFormField<String>, 'Code').first,
          )
          .onChanged!('+973');
      await tester.pumpAndSettle();
      expect(
        find.text('Number is too long: enter 8 digits for Bahrain'),
        findsOneWidget,
      );
    });

    testWidgets('a secondary SIM is checked too and can be removed', (
      tester,
    ) async {
      await pumpEmployeeForm(tester);
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      final sim = find.widgetWithText(TextFormField, 'Phone Number');
      await type(tester, sim, '501');
      expect(find.text(tooShort), findsOneWidget);

      await tester.tap(find.byTooltip('Remove Contact'));
      await tester.pumpAndSettle();
      expect(sim, findsNothing);
      expect(find.text(tooShort), findsNothing);
    });
  });
}
