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
}
