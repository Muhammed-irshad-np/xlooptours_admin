import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_entity.dart';

import 'employee_form_test_app.dart';

void main() {
  final employee = EmployeeEntity.empty().copyWith(
    id: 'e1',
    fullName: 'Omar Said',
    countryCode: '+966',
    phoneNumber: '501234567',
    idType: 'Iqama',
    idNumber: '2000000001',
  );
  final iqamaField = find.widgetWithText(TextFormField, 'Iqama Number');

  Future<void> open(WidgetTester tester) async {
    await pumpEmployeeForm(tester, employee: employee);
    await tester.tap(find.text('Iqama Details'));
    await tester.pumpAndSettle();
  }

  testWidgets('an Iqama number saved as the ID Number shows on reopening', (
    tester,
  ) async {
    await open(tester);
    expect(
      tester.widget<TextFormField>(iqamaField).controller!.text,
      '2000000001',
    );
    await tapSave(tester);
    expect(find.text('Confirm & Save'), findsOneWidget);
  });

  testWidgets('another Iqama number needs its expiry date', (tester) async {
    await open(tester);
    await tester.enterText(iqamaField, '2000000002');
    await tapSave(tester);

    expect(
      find.text(
        'Add the Iqama expiry date. The number cannot be saved without it.',
      ),
      findsOneWidget,
    );
    expect(find.text('Confirm & Save'), findsNothing);
    await clearMessage(tester);
  });
}
