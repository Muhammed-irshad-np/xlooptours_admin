import 'entities/vehicle_documents.dart';

/// The first record in [history] that looks like the same job as the one being
/// added: same type, workshop, odometer and day. The log entry for an extended
/// alert has its own "Extension: …" type, so it never matches a service.
MaintenanceRecord? findSimilarMaintenance(
  Iterable<MaintenanceRecord> history, {
  required String type,
  required String workshop,
  required int odometer,
  required DateTime date,
}) {
  String plain(String? text) =>
      (text ?? '').trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  for (final record in history) {
    if (record.mileage == odometer &&
        record.date.year == date.year &&
        record.date.month == date.month &&
        record.date.day == date.day &&
        plain(record.serviceType) == plain(type) &&
        plain(record.serviceProvider) == plain(workshop)) {
      return record;
    }
  }
  return null;
}
