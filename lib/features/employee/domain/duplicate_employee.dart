import 'entities/employee_entity.dart';

/// The employee in [employees] with the same phone number and email address,
/// or null. Names are not compared, since two people can share one, unless
/// neither record has an email; then the name has to match as well.
EmployeeEntity? findDuplicateEmployee(
  Iterable<EmployeeEntity> employees, {
  required String? excludeId,
  required String name,
  required String countryCode,
  required String phone,
  required String email,
}) {
  final wantedPhone = _digits(countryCode, phone);
  if (wantedPhone.isEmpty) return null;

  for (final e in employees) {
    if (e.id == excludeId) continue;
    if (_digits(e.countryCode ?? '+966', e.phoneNumber) != wantedPhone) {
      continue;
    }
    if (_plain(e.email) != _plain(email)) continue;
    if (_plain(email).isEmpty && _plain(e.fullName) != _plain(name)) continue;
    return e;
  }
  return null;
}

String _plain(String text) =>
    text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// The full international number in digits. Numbers saved with their country
/// code or a leading 0 come out the same as those without.
String _digits(String countryCode, String phone) {
  final code = countryCode.replaceAll(RegExp(r'\D'), '');
  var number = phone
      .replaceAll(RegExp(r'\D'), '')
      .replaceFirst(RegExp(r'^0+'), '');
  if (number.isEmpty) return '';
  if (number.length > 10 && number.startsWith(code)) {
    number = number.substring(code.length);
  }
  return '$code$number';
}
