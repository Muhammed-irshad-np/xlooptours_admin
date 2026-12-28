import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/features/customer/domain/entities/customer_entity.dart';
import 'package:xloop_invoice/features/customer/domain/services/customer_search.dart';

void main() {
  final customer = CustomerEntity(
    id: 't1',
    name: 'Sara Ali',
    phone: '+966 501234567',
    companyName: 'Acme Travel',
    assignedCaseCodes: const ['AW-77'],
    createdAt: DateTime(2026),
  );

  test('finds a customer by phone number, however it is typed', () {
    for (final query in ['5012', '0501234567', '+966 50', '050 123', '96650']) {
      expect(customerMatchesSearch(customer, query), isTrue, reason: query);
    }
  });

  test('digits are not looked up in the case codes', () {
    expect(customerMatchesSearch(customer, '77'), isFalse);
    expect(customerMatchesSearch(customer, '-77'), isFalse);
  });

  test('a case code with its letters still finds the customer', () {
    expect(customerMatchesSearch(customer, 'aw-77'), isTrue);
  });

  test('name and company still match', () {
    expect(customerMatchesSearch(customer, 'sara'), isTrue);
    expect(customerMatchesSearch(customer, 'ACME'), isTrue);
    expect(customerMatchesSearch(customer, 'other'), isFalse);
  });
}
