import 'dart:math';

import 'vehicle_documents.dart';
import 'vehicle_entity.dart';

/// Unique, human-readable IDs for maintenance alerts, e.g. `MA-7K3F9Q`.
///
/// A service record opens an alert and carries its ID in
/// [MaintenanceRecord.alertId]; extensions of that alert carry the same ID,
/// and the next service of the same type stores it in
/// [MaintenanceRecord.closesAlertId]. One ID therefore ties together the
/// alert and every maintenance action taken against it.
class MaintenanceAlertId {
  MaintenanceAlertId._();

  static const prefix = 'MA-';

  // No 0/O, 1/I: the ID is read aloud and typed by hand.
  static const _alphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
  static const _length = 6;
  static final _random = Random.secure();

  /// A fresh ID for a new service record.
  static String generate() {
    final buf = StringBuffer(prefix);
    for (var i = 0; i < _length; i++) {
      buf.write(_alphabet[_random.nextInt(_alphabet.length)]);
    }
    return buf.toString();
  }

  /// The alert ID of [record]: the stored one, or for records saved before
  /// IDs existed, one derived from the record itself so it reads the same on
  /// every screen and every device.
  static String of(String vehicleId, MaintenanceRecord record) {
    final stored = record.alertId;
    if (stored != null && stored.isNotEmpty) return stored;
    final type = (record.serviceType ?? '').toLowerCase().trim();
    return _derive(
      '$vehicleId|$type|${record.date.millisecondsSinceEpoch}|${record.mileage}',
    );
  }

  /// FNV-1a, kept within 32 bits so web and mobile give the same result.
  static String _derive(String seed) {
    var h = 0x811c9dc5;
    for (final unit in seed.codeUnits) {
      h ^= unit;
      // h * 16777619, written as shifts so it never leaves int precision on web.
      h = (h + (h << 1) + (h << 4) + (h << 7) + (h << 8) + (h << 24)) &
          0xFFFFFFFF;
    }
    final buf = StringBuffer(prefix);
    for (var i = 0; i < _length; i++) {
      buf.write(_alphabet[h & 31]);
      h >>= 5;
    }
    return buf.toString();
  }
}

extension VehicleDriverAt on VehicleEntity {
  /// The driver who had this vehicle on [date], from its tafweed records
  /// (current and archived). When none covers the date, a current tafweed
  /// that started on or before it counts (an expired tafweed that was never
  /// renewed still means the same driver has the car). Null when nobody had
  /// it yet, so a backdated record isn't pinned on a later driver.
  String? driverIdAt(DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

    TafweedRecord? latestIssued(
      Iterable<TafweedRecord> records,
      bool Function(TafweedRecord) test,
    ) {
      TafweedRecord? best;
      for (final t in records) {
        if (!test(t)) continue;
        if (best == null || !t.issuedDate.isBefore(best.issuedDate)) best = t;
      }
      return best;
    }

    final covering = latestIssued(
      [...?tafweedHistory, ...?tafweeds],
      (t) =>
          !day.isBefore(dayOf(t.issuedDate)) &&
          !day.isAfter(dayOf(t.expiryDate)),
    );
    if (covering != null) return covering.driverId;

    return latestIssued(
      tafweeds ?? const [],
      (t) => !day.isBefore(dayOf(t.issuedDate)),
    )?.driverId;
  }
}
