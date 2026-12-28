/// How many digits a phone number has after the country code, for the codes
/// the employee form offers.
const Map<String, ({int min, int max, String country})> _lengths = {
  '+966': (min: 9, max: 9, country: 'Saudi Arabia'),
  '+973': (min: 8, max: 8, country: 'Bahrain'),
  // Mobiles have 9 digits, landlines 8.
  '+971': (min: 8, max: 9, country: 'UAE'),
  '+974': (min: 8, max: 8, country: 'Qatar'),
  '+968': (min: 8, max: 8, country: 'Oman'),
  '+965': (min: 8, max: 8, country: 'Kuwait'),
  '+91': (min: 10, max: 10, country: 'India'),
};

/// Why [number] has the wrong length for [countryCode], or null when it fits.
/// A leading 0, as in 0501234567, is not counted. Codes that aren't listed
/// only get the international limits.
String? phoneLengthError(String countryCode, String number) {
  final digits = number
      .replaceAll(RegExp(r'\D'), '')
      .replaceFirst(RegExp(r'^0'), '');
  final rule = _lengths[countryCode] ?? (min: 6, max: 14, country: '');
  if (digits.length >= rule.min && digits.length <= rule.max) return null;

  final problem = digits.length < rule.min ? 'too short' : 'too long';
  final expected = rule.min == rule.max
      ? '${rule.min}'
      : '${rule.min} to ${rule.max}';
  final country = rule.country.isEmpty ? '' : ' for ${rule.country}';
  return 'Number is $problem: enter $expected digits$country';
}

/// [number] without the leading 0 used for calls inside the country, which is
/// wrong after a country code: 0501234567 is +966 501234567. Only for the
/// codes listed above, because in some other countries the 0 stays.
String withoutLeadingZero(String countryCode, String number) =>
    _lengths.containsKey(countryCode)
    ? number.replaceFirst(RegExp(r'^0'), '')
    : number;
