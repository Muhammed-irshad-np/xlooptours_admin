import 'dart:math';

import 'maintenance_type_entity.dart';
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
    return _derivedOf(vehicleId, record);
  }

  static String _derivedOf(String vehicleId, MaintenanceRecord record) {
    final type = (record.serviceType ?? '').toLowerCase().trim();
    return _derive('$vehicleId|$type|${_dateKey(record.date)}|${record.mileage}');
  }

  static const _extensionPrefix = 'Extension:';

  /// Grouping key for a maintenance type name; the engine-oil variants are
  /// one type, as in the alert checker.
  static String typeKey(String type) {
    final t = type.toLowerCase().trim();
    if (t == 'engine oil' ||
        t == 'engine oil change' ||
        t == 'oil filter' ||
        t == 'engine oil & filter') {
      return 'engine oil & filter';
    }
    return t;
  }

  static bool isExtension(MaintenanceRecord r) =>
      (r.serviceType ?? '').startsWith(_extensionPrefix);

  static String? _keyOf(MaintenanceRecord r) {
    final type = r.serviceType;
    if (type == null) return null;
    return typeKey(
      isExtension(r) ? type.substring(_extensionPrefix.length) : type,
    );
  }

  static bool _raisesAlerts(String key, Iterable<MaintenanceTypeEntity> types) =>
      types.any((t) => !t.isNoAlert && typeKey(t.name) == key);

  /// Latest service (not extension) of [key] on [vehicle] that passes [test].
  static MaintenanceRecord? _latestService(
    VehicleEntity vehicle,
    String key,
    bool Function(MaintenanceRecord) test,
  ) {
    MaintenanceRecord? best;
    for (final r in vehicle.maintenanceHistory ?? const <MaintenanceRecord>[]) {
      if (isExtension(r) || _keyOf(r) != key || !test(r)) continue;
      if (best == null ||
          r.date.isAfter(best.date) ||
          (r.date.isAtSameMomentAs(best.date) && r.mileage > best.mileage)) {
        best = r;
      }
    }
    return best;
  }

  /// The alert ID to show on [record]: the stored one, else for an older
  /// record of a type that raises alerts, its derived ID; an older extension
  /// takes the ID of the latest service of its type on or before it.
  static String? forRecord(
    VehicleEntity vehicle,
    MaintenanceRecord record,
    Iterable<MaintenanceTypeEntity> types,
  ) {
    final stored = record.alertId;
    if (stored != null && stored.isNotEmpty) return stored;
    final key = _keyOf(record);
    if (key == null || !_raisesAlerts(key, types)) return null;
    if (!isExtension(record)) return of(vehicle.id, record);
    final service = _latestService(
      vehicle,
      key,
      (s) => !s.date.isAfter(record.date),
    );
    return service == null ? null : forRecord(vehicle, service, types);
  }

  /// The alert a service closed: the stored link, else for an older service,
  /// the latest service of the same type on an earlier day.
  static String? closedBy(
    VehicleEntity vehicle,
    MaintenanceRecord record,
    Iterable<MaintenanceTypeEntity> types,
  ) {
    final stored = record.closesAlertId;
    if (stored != null && stored.isNotEmpty) return stored;
    if (isExtension(record)) return null;
    // A record saved with a new ID was linked at save time, so no link means
    // it closed nothing. An older record whose derived ID was stored when it
    // was extended still needs working out.
    final id = record.alertId;
    if (id != null && id.isNotEmpty && id != _derivedOf(vehicle.id, record)) {
      return null;
    }
    final key = _keyOf(record);
    if (key == null || !_raisesAlerts(key, types)) return null;
    // From an earlier day: lines logged the same day (Engine Oil + Oil
    // filter) are one visit, so they close the same earlier alert.
    DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);
    final day = dayOf(record.date);
    final previous = _latestService(
      vehicle,
      key,
      (s) => dayOf(s.date).isBefore(day),
    );
    return previous == null ? null : forRecord(vehicle, previous, types);
  }

  /// The date as stored (wall-clock fields to the millisecond), not as an
  /// instant: a stored date without a zone parses to a different instant in
  /// each timezone, and this must read the same on every device. Must match
  /// scripts/backfill_maintenance_alert_ids.mjs.
  static String _dateKey(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final ms = d.millisecond.toString().padLeft(3, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}T'
        '${two(d.hour)}:${two(d.minute)}:${two(d.second)}.$ms'
        '${d.isUtc ? 'Z' : ''}';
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
