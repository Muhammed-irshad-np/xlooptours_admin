import '../entities/customer_entity.dart';

final RegExp _phoneCharacters = RegExp(r'^[0-9+()\s\-]+$');

String _digits(String text) => text.replaceAll(RegExp(r'[^0-9]'), '');

/// True when [query] is part of the customer's name, phone, email, company or
/// case codes. Letter case is ignored, and an empty query matches everyone.
///
/// A query of digits only is a phone number. It ignores spaces and a leading
/// 0, and is not looked up in the case codes: 77 should not find AW-77.
bool customerMatchesSearch(CustomerEntity customer, String query) {
  final text = query.trim().toLowerCase();
  if (text.isEmpty) return true;
  bool contains(String? value) => value?.toLowerCase().contains(text) ?? false;

  if (contains(customer.name) ||
      contains(customer.phone) ||
      contains(customer.email) ||
      contains(customer.companyName)) {
    return true;
  }

  if (_phoneCharacters.hasMatch(text)) {
    final number = _digits(text).replaceFirst(RegExp(r'^0+'), '');
    return number.isNotEmpty && _digits(customer.phone).contains(number);
  }
  return customer.assignedCaseCodes.any(contains);
}
