import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_entity.dart';

import 'employee_form_test_app.dart';

void main() {
  testWidgets('a new employee is not saved without the main details', (
    tester,
  ) async {
    await pumpEmployeeForm(tester);
    for (final label in ['Full Name *', 'First Name *', 'Last Name']) {
      final field = find.widgetWithText(TextFormField, label);
      // Development has the name in two fields.
      if (field.evaluate().isNotEmpty) await tester.enterText(field, 'Omar');
    }
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Primary Contact *'),
      '501234567',
    );
    await tapSave(tester);

    expect(
      find.text(
        'Please add: Position, Gender, Nationality, Join Date, '
        'Passport No., Passport Expiry',
      ),
      findsOneWidget,
    );
    expect(find.text('Confirm & Save'), findsNothing);
    await clearMessage(tester);
  });

  testWidgets('an older record with details missing can be edited', (
    tester,
  ) async {
    await pumpEmployeeForm(
      tester,
      employee: EmployeeEntity.empty().copyWith(
        id: 'e1',
        fullName: 'Omar Said',
        countryCode: '+966',
        phoneNumber: '501234567',
      ),
    );
    await tapSave(tester);

    expect(find.textContaining('Please add'), findsNothing);
    expect(find.text('Confirm & Save'), findsOneWidget);
  });
}
