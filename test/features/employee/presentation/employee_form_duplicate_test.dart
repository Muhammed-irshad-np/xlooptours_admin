import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_entity.dart';

import 'employee_form_test_app.dart';

EmployeeEntity _employee(String id, String name, String phone) =>
    EmployeeEntity.empty().copyWith(
      id: id,
      fullName: name,
      countryCode: '+966',
      phoneNumber: phone,
      email: 'shared@example.com',
    );

void main() {
  final omar = _employee('e1', 'Omar Said', '501234567');
  final sara = _employee('e2', 'Sara Ali', '507654321');

  testWidgets('a phone and email in use by someone else stop the save', (
    tester,
  ) async {
    await pumpEmployeeForm(tester, employee: omar, existing: [omar, sara]);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Primary Contact *'),
      sara.phoneNumber,
    );
    await tapSave(tester);

    expect(
      find.textContaining('This employee already exists: Sara Ali'),
      findsOneWidget,
    );
    expect(find.text('Confirm & Save'), findsNothing);
    await clearMessage(tester);
  });

  testWidgets('editing without a clash goes on to the confirmation', (
    tester,
  ) async {
    await pumpEmployeeForm(tester, employee: omar, existing: [omar, sara]);
    await tapSave(tester);

    expect(find.text('Confirm & Save'), findsOneWidget);
  });
}
