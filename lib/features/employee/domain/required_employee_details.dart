/// Citizens of these countries live and work in Saudi Arabia on their national
/// ID, so they have no Iqama. Names as in `kNationalities`.
const Set<String> _gccNationalities = {
  'Saudi',
  'Bahraini',
  'Emirati',
  'Kuwaiti',
  'Omani',
  'Qatari',
};

/// What still has to be filled in before a new employee can be added, as field
/// names to show the user. Empty when nothing is missing.
///
/// External staff only have contact and personal details on file, so the join
/// date and documents are not asked for.
List<String> missingEmployeeDetails({
  required bool isExternal,
  required String position,
  required String gender,
  required String nationality,
  required DateTime? joinDate,
  required String idType,
  required String idNumber,
  required String iqamaNumber,
  required DateTime? iqamaExpiry,
  required String bahrainResidenceNumber,
  required DateTime? bahrainResidenceExpiry,
  required String passportNumber,
  required DateTime? passportExpiry,
}) {
  bool blank(String text) => text.trim().isEmpty;

  final missing = [
    if (blank(position)) 'Position',
    if (blank(gender)) 'Gender',
    if (blank(nationality)) 'Nationality',
  ];
  if (isExternal) return missing;

  if (joinDate == null) missing.add('Join Date');

  // Which ID is needed is only known once the nationality is.
  if (_gccNationalities.contains(nationality.trim())) {
    if (idType != 'National ID' || blank(idNumber)) missing.add('National ID');
  } else if (!blank(nationality)) {
    // Staff based in Bahrain hold a residence ID there instead of an Iqama.
    final hasBahrainResidence =
        !blank(bahrainResidenceNumber) && bahrainResidenceExpiry != null;
    if (!hasBahrainResidence) {
      if (blank(iqamaNumber)) missing.add('Iqama Number');
      if (iqamaExpiry == null) missing.add('Iqama Expiry');
    }
  }

  if (blank(passportNumber)) missing.add('Passport No.');
  if (passportExpiry == null) missing.add('Passport Expiry');
  return missing;
}
