import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_entity.dart';

import 'employee_form_test_app.dart';

void main() {
  for (final (type, shown) in [('External', false), ('Internal', true)]) {
    testWidgets('$type staff: ID Type in the confirmation is $shown', (
      tester,
    ) async {
      await pumpEmployeeForm(
        tester,
        employee: EmployeeEntity.empty().copyWith(
          id: 'e1',
          fullName: 'Omar Said',
          position: 'Mechanic',
          countryCode: '+966',
          phoneNumber: '501234567',
          employmentType: type.toLowerCase() == 'external'
              ? EmploymentType.external
              : EmploymentType.internal,
          idType: 'Iqama',
        ),
      );
      await tapSave(tester);

      final dialog = find.ancestor(
        of: find.text('Confirm & Save'),
        matching: find.byType(Dialog),
      );
      expect(dialog, findsOneWidget);
      expect(
        find.descendant(of: dialog, matching: find.textContaining('ID Type')),
        shown ? findsOneWidget : findsNothing,
      );
    });
  }
}
