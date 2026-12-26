import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/features/employee/domain/duplicate_employee.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_entity.dart';

EmployeeEntity _employee({
  String phone = '500000000',
  String email = 'omar@example.com',
}) => EmployeeEntity.empty().copyWith(
  id: 'e1',
  fullName: 'Omar Said',
  countryCode: '+966',
  phoneNumber: phone,
  email: email,
);

void main() {
  EmployeeEntity? find(
    EmployeeEntity existing, {
    String? excludeId,
    String name = 'Someone Else',
    String code = '+966',
    String phone = '500000000',
    String email = 'omar@example.com',
  }) => findDuplicateEmployee(
    [existing],
    excludeId: excludeId,
    name: name,
    countryCode: code,
    phone: phone,
    email: email,
  );

  test('same phone and email is a duplicate, even with another name', () {
    expect(find(_employee()), isNotNull);
    expect(find(_employee(), email: ' OMAR@example.com '), isNotNull);
  });

  test('only one of the two matching is not', () {
    expect(find(_employee(), phone: '511111111'), isNull);
    expect(find(_employee(), email: 'other@example.com'), isNull);
    expect(find(_employee(), code: '+973'), isNull);
  });

  test('without emails, the name must match too', () {
    final existing = _employee(email: '');
    expect(find(existing, email: ''), isNull);
    expect(find(existing, email: '', name: 'omar  said'), isNotNull);
  });

  test('numbers match however they were saved', () {
    for (final saved in ['0500000000', '966500000000', '+966 50 000 0000']) {
      expect(find(_employee(phone: saved)), isNotNull, reason: saved);
    }
  });

  test('an employee is never a duplicate of themselves', () {
    expect(find(_employee(), excludeId: 'e1'), isNull);
  });
}
