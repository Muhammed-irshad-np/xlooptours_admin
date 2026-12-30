import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_entity.dart';
import 'package:xloop_invoice/widgets/searchable_dropdown.dart';

import 'employee_form_test_app.dart';

void main() {
  Finder field(String label) => find.widgetWithText(TextFormField, label);

  /// Picks a nationality the way the dropdown reports it to the form.
  Future<void> choose(WidgetTester tester, String nationality) async {
    final dropdown = find.byWidgetPredicate(
      (w) => w is SearchableDropdown && w.labelText.startsWith('Nationality'),
    );
    (tester.widget(dropdown) as dynamic).onChanged(nationality);
    await tester.pumpAndSettle();
  }

  testWidgets('a new employee sees Iqama and passport marked as mandatory', (
    tester,
  ) async {
    await pumpEmployeeForm(tester);
    expect(find.text('Iqama Details *'), findsOneWidget);
    expect(find.text('Passport Details *'), findsOneWidget);

    await tester.tap(find.text('Iqama Details *'));
    await tester.pumpAndSettle();
    expect(field('Iqama Number *'), findsOneWidget);
    expect(find.text('Iqama Expiry *'), findsOneWidget);
  });

  testWidgets('the Iqama mark follows the nationality', (tester) async {
    await pumpEmployeeForm(tester);
    await tester.tap(find.text('Iqama Details *'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Iqama Number *'), '2000000001');

    await choose(tester, 'Saudi');
    expect(find.text('Iqama Details'), findsOneWidget);
    expect(find.text('Iqama Expiry'), findsOneWidget);
    expect(find.text('Passport Details *'), findsOneWidget);
    // The section stays open and keeps what was typed.
    expect(
      tester.widget<TextFormField>(field('Iqama Number')).controller!.text,
      '2000000001',
    );

    await choose(tester, 'Indian');
    expect(find.text('Iqama Details *'), findsOneWidget);
    expect(find.text('Iqama Expiry *'), findsOneWidget);
  });

  testWidgets('an existing employee has no marks on them', (tester) async {
    await pumpEmployeeForm(
      tester,
      employee: EmployeeEntity.empty().copyWith(
        id: 'e1',
        fullName: 'Omar Said',
        countryCode: '+966',
        phoneNumber: '501234567',
      ),
    );
    expect(find.text('Iqama Details'), findsOneWidget);
    expect(find.text('Passport Details'), findsOneWidget);
  });
}
