import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_contact.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_documents.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_entity.dart';

import 'employee_form_test_app.dart';

void main() {
  final base = EmployeeEntity.empty().copyWith(
    id: 'e1',
    fullName: 'Omar Said',
    countryCode: '+966',
    phoneNumber: '501234567',
  );

  testWidgets('the confirmation shows every document that was entered', (
    tester,
  ) async {
    VisaDocument visa(String number, VisaType type) =>
        VisaDocument(number: number, expiryDate: DateTime(2031), type: type);
    await pumpEmployeeForm(
      tester,
      employee: base.copyWith(
        bahrainResidence: BahrainResidenceDocument(
          number: 'BR-1',
          expiryDate: DateTime(2031),
        ),
        healthInsurance: HealthInsuranceDocument(expiryDate: DateTime(2032)),
        saudiVisa: visa('SV-1', VisaType.multipleEntry),
        bahrainVisa: visa('BV-1', VisaType.singleEntry),
        dubaiVisa: visa('DV-1', VisaType.singleEntry),
        qatarVisa: visa('QV-1', VisaType.singleEntry),
        contacts: const [
          EmployeeContact(
            id: 's1',
            phoneNumber: '39123456',
            countryCode: '+973',
            label: 'Bahrain SIM',
          ),
        ],
      ),
    );
    await tapSave(tester);

    expect(find.text('Confirm & Save'), findsOneWidget);
    // Only the confirmation, as the form behind it holds the same numbers.
    Finder shown(String text) => find.descendant(
      of: find.byType(Dialog),
      matching: find.text(text, skipOffstage: false),
    );
    for (final text in [
      'Bahrain Residence No.',
      'BR-1',
      'Health Insurance Expiry',
      'SV-1',
      'Multiple Entry',
      'BV-1',
      'DV-1',
      'QV-1',
      '+973 39123456',
    ]) {
      expect(shown(text), findsOneWidget, reason: text);
    }
  });

  testWidgets('documents that were not entered are left out', (tester) async {
    await pumpEmployeeForm(tester, employee: base);
    await tapSave(tester);

    expect(find.text('Confirm & Save'), findsOneWidget);
    expect(find.text('Visa No.', skipOffstage: false), findsNothing);
    expect(find.text('Single Entry', skipOffstage: false), findsNothing);
    expect(find.text('License Type', skipOffstage: false), findsNothing);
    expect(find.text('Health Insurance Expiry'), findsNothing);
  });
}
