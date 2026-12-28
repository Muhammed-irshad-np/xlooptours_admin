import 'vehicle_entity.dart';

extension VehicleInUse on VehicleEntity {
  /// What this vehicle holds that deleting it would lose. Empty when the
  /// vehicle was never used, which is the only time it may be deleted.
  List<String> get inUseReasons {
    final services = maintenanceHistory?.length ?? 0;
    final tafweedCount = (tafweeds?.length ?? 0) + (tafweedHistory?.length ?? 0);
    final files = [insurance, bahrainInsurance, registration, fahas]
        .where((d) => d?.attachmentUrl?.isNotEmpty ?? false)
        .length;
    String count(int n, String one, String many) => '$n ${n == 1 ? one : many}';
    return [
      if (services > 0)
        count(services, 'maintenance record', 'maintenance records'),
      if (tafweedCount > 0) count(tafweedCount, 'tafweed', 'tafweeds'),
      if (files > 0) count(files, 'uploaded document', 'uploaded documents'),
    ];
  }
}

/// Whether two make names mean the same make.
bool isSameVehicleMake(String a, String b) =>
    a.trim().toLowerCase() == b.trim().toLowerCase();

/// Thrown instead of deleting a vehicle make that is in use.
class VehicleMakeInUseException implements Exception {
  const VehicleMakeInUseException();

  @override
  String toString() =>
      'This vehicle make cannot be deleted because it is already in use.';
}

/// Thrown instead of deleting a vehicle that is in use.
class VehicleInUseException implements Exception {
  final List<String> reasons;

  const VehicleInUseException(this.reasons);

  @override
  String toString() =>
      'This vehicle cannot be deleted because it is already in use. '
      'It has ${reasons.join(', ')}. '
      'To take it off the active list, edit it and set its status to Inactive.';
}
