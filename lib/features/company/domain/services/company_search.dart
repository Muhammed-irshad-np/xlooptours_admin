import '../entities/company_entity.dart';

/// True when [query] is part of the company's name, ID, VAT number or email.
/// Letter case is ignored, and an empty query matches every company.
bool companyMatchesSearch(CompanyEntity company, String query) {
  final text = query.trim().toLowerCase();
  if (text.isEmpty) return true;
  return [
    company.companyName,
    company.id,
    company.taxRegistrationNumber,
    company.email,
  ].any((value) => value?.toLowerCase().contains(text) ?? false);
}
