import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/features/company/domain/entities/company_entity.dart';
import 'package:xloop_invoice/features/company/domain/services/company_search.dart';

void main() {
  final company = CompanyEntity(
    id: '1766700000001',
    companyName: 'Acme Travel',
    email: 'ops@acme.com',
    taxRegistrationNumber: '300000000000003',
    caseCodes: const ['OW-77'],
    createdAt: DateTime(2026),
  );

  test('finds a company by part of its details, whatever the case', () {
    for (final query in ['', '  ', 'acme', 'TRAV', '17667', '30000', 'OPS@']) {
      expect(companyMatchesSearch(company, query), isTrue, reason: query);
    }
  });

  test('does not match anything else', () {
    for (final query in ['other', '999', 'OW-77']) {
      expect(companyMatchesSearch(company, query), isFalse, reason: query);
    }
  });
}
