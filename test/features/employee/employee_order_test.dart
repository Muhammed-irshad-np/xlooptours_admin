import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/features/employee/domain/employee_order.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_entity.dart';

void main() {
  test('names sort A to Z whatever their case or stray spaces', () {
    final names = ['Zaid', 'aaron', ' Bilal', 'Ahmed', 'mona', 'Karim'];
    final employees = [
      for (final name in names) EmployeeEntity.empty().copyWith(fullName: name),
    ]..sort(compareEmployeesByName);

    expect(employees.map((e) => e.fullName.trim()), [
      'aaron',
      'Ahmed',
      'Bilal',
      'Karim',
      'mona',
      'Zaid',
    ]);
  });
}
