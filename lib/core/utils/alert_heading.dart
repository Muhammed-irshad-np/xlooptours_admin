/// "Vehicle Insurance Expired – Toyota Hiace (1234 ABC)": what is wrong, then
/// who or what it is about. [subject] is left out when it is blank.
String alertHeading(String heading, String subject) {
  final s = subject.trim();
  return s.isEmpty ? heading : '$heading – $s';
}

/// "Toyota Hiace (1234 ABC)", without the parts that are blank.
String vehicleHeadingLabel({
  required String make,
  required String model,
  required String plateNumber,
}) {
  final name = [make, model]
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .join(' ');
  final plate = plateNumber.trim();
  if (plate.isEmpty) return name;
  return name.isEmpty ? plate : '$name ($plate)';
}
