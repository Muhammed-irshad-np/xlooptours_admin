import 'vehicle_documents.dart';

/// Order of the Follow-ups list: the ones still to be done first, completed
/// ones after them, each part newest first.
int comparePendingFollowUpsFirst(MaintenanceRecord a, MaintenanceRecord b) {
  final aDone = a.isFollowUpCompleted == true;
  final bDone = b.isFollowUpCompleted == true;
  if (aDone != bDone) return aDone ? 1 : -1;
  return b.date.compareTo(a.date);
}
