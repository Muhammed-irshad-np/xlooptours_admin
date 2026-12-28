import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../employee/domain/entities/employee_entity.dart';
import '../../../employee/presentation/providers/employee_provider.dart';
import '../../../notifications/domain/entities/notification_entity.dart';
import '../../domain/entities/maintenance_alert_id.dart';
import '../../domain/entities/maintenance_type_entity.dart';
import '../../domain/entities/vehicle_documents.dart';
import '../../domain/entities/vehicle_entity.dart';
import '../providers/vehicle_provider.dart';

/// Driver and alert IDs behind a maintenance activity-log entry.
class MaintenanceLogTracking {
  final String? driverName;
  final List<String> alertIds;

  /// True when read from the message itself (entries logged after the
  /// message started carrying them), false when worked out from records.
  final bool fromMessage;

  const MaintenanceLogTracking({
    required this.driverName,
    required this.alertIds,
    required this.fromMessage,
  });

  String get label {
    final parts = <String>['Driver: ${driverName ?? 'No driver assigned'}'];
    if (alertIds.isNotEmpty) {
      parts.add(
        '${alertIds.length == 1 ? 'Alert ID' : 'Alert IDs'}: ${alertIds.join(', ')}',
      );
    }
    return parts.join(' • ');
  }

  static const _titles = {
    'maintenance added',
    'maintenance updated',
    'maintenance deleted',
    'alert extended',
    'follow-up completed',
  };

  static bool appliesTo(NotificationEntity n) =>
      n.type == NotificationType.activity &&
      n.relatedId != null &&
      _titles.contains(n.title.toLowerCase().trim());

  static final _driverInMessage = RegExp(
    r'Driver: (.+?)(?=, Alert ID|, Closes alert|\.$| •|$)',
  );
  static final _alertIdInMessage = RegExp(r'Alert ID: (MA-[A-Z0-9]{6})');
  static final _alertInExtendMessage = RegExp(r'Maintenance alert (MA-[A-Z0-9]{6})');
  static final _odometer = RegExp(r'Service Odometer: ([\d,]+) km');

  /// How long apart an extension's record and its log entry can be: both are
  /// stamped with "now" in the same save.
  static const _extensionWindow = Duration(minutes: 5);

  /// [driverNameOf] maps a driver (employee) ID to a name.
  static MaintenanceLogTracking? resolve({
    required String title,
    required String message,
    required DateTime timestamp,
    required VehicleEntity vehicle,
    required Iterable<MaintenanceTypeEntity> types,
    required String? Function(String driverId) driverNameOf,
  }) {
    final t = title.toLowerCase().trim();
    if (!_titles.contains(t)) return null;

    // Newer entries carry both in the text already.
    final driverMatch = _driverInMessage.firstMatch(message);
    if (driverMatch != null) {
      final driver = driverMatch.group(1)!.trim();
      return MaintenanceLogTracking(
        driverName: driver == 'No driver assigned' ? null : driver,
        alertIds: {
          ..._alertIdInMessage.allMatches(message).map((m) => m.group(1)!),
          ..._alertInExtendMessage.allMatches(message).map((m) => m.group(1)!),
        }.toList(),
        fromMessage: true,
      );
    }

    String? driverOn(DateTime date, {String? stored}) {
      if (stored != null && stored.isNotEmpty) return stored;
      final id = vehicle.driverIdAt(date);
      return id == null ? null : driverNameOf(id);
    }

    final history = vehicle.maintenanceHistory ?? const <MaintenanceRecord>[];
    final matched = <MaintenanceRecord>[];

    if (t == 'alert extended') {
      MaintenanceRecord? closest;
      Duration? gap;
      for (final r in history.where(MaintenanceAlertId.isExtension)) {
        final d = r.date.difference(timestamp).abs();
        if (d > _extensionWindow) continue;
        if (gap == null || d < gap) {
          closest = r;
          gap = d;
        }
      }
      if (closest != null) matched.add(closest);
    } else if (t == 'maintenance added' || t == 'maintenance updated') {
      for (final service in _servicesIn(t, message)) {
        final key = MaintenanceAlertId.typeKey(service.type);
        final candidates = history.where(
          (r) =>
              !MaintenanceAlertId.isExtension(r) &&
              r.serviceType != null &&
              MaintenanceAlertId.typeKey(r.serviceType!) == key &&
              // Type and km pick out the record; the service date is typed
              // by hand and can even be after the log. Without km, only
              // services dated up to the log are candidates.
              (service.km != null
                  ? r.mileage == service.km
                  : !r.date.isAfter(timestamp)),
        );
        // Only an unambiguous match: a wrong ID is worse than none.
        if (candidates.length == 1) matched.add(candidates.single);
      }
    }

    final ids = <String>{
      for (final r in matched)
        ?MaintenanceAlertId.forRecord(vehicle, r, types),
    }.toList();

    final driver = matched.isNotEmpty
        ? driverOn(matched.first.date, stored: matched.first.driverName)
        : driverOn(timestamp);

    return MaintenanceLogTracking(
      driverName: driver,
      alertIds: ids,
      fromMessage: false,
    );
  }

  /// Service types (and km, when logged) named in a "Maintenance Added"
  /// or "Maintenance Updated" message.
  static List<({String type, int? km})> _servicesIn(String title, String message) {
    final parts = <String>[];
    if (title == 'maintenance added') {
      // "Maintenance added for Make Model (PLATE): Type — Cost…; Type2, …."
      final colon = message.indexOf('): ');
      if (colon < 0) return const [];
      var body = message.substring(colon + 3);
      if (body.endsWith('.')) body = body.substring(0, body.length - 1);
      parts.addAll(body.split('; '));
    } else {
      // "Type maintenance completed for PLATE — Cost…"
      parts.add(message);
    }

    final result = <({String type, int? km})>[];
    for (final part in parts) {
      String type;
      if (title == 'maintenance added') {
        type = part.split(' — ').first.split(', ').first.trim();
      } else {
        final i = part.indexOf(' maintenance completed for ');
        if (i < 0) continue;
        type = part.substring(0, i).trim();
      }
      if (type.isEmpty) continue;
      final km = _odometer.firstMatch(part)?.group(1)?.replaceAll(',', '');
      result.add((type: type, km: km == null ? null : int.tryParse(km)));
    }
    return result;
  }
}

/// One line under a maintenance activity-log entry with its driver and alert
/// ID. With [onlyWhenMissing], shows nothing for entries whose message
/// already carries them.
class MaintenanceLogTrackingLine extends StatelessWidget {
  final NotificationEntity entry;
  final TextStyle? style;
  final bool onlyWhenMissing;

  const MaintenanceLogTrackingLine({
    super.key,
    required this.entry,
    this.style,
    this.onlyWhenMissing = false,
  });

  /// The text this line shows, or null when it shows nothing.
  static String? textFor(
    NotificationEntity entry, {
    required VehicleProvider vehicles,
    required List<EmployeeEntity> employees,
    bool onlyWhenMissing = false,
  }) {
    if (!MaintenanceLogTracking.appliesTo(entry)) return null;
    final match = vehicles.vehicles.where((v) => v.id == entry.relatedId);
    if (match.isEmpty) return null;

    final tracking = MaintenanceLogTracking.resolve(
      title: entry.title,
      message: entry.message,
      timestamp: entry.timestamp,
      vehicle: match.first,
      types: vehicles.maintenanceTypes,
      driverNameOf: (id) {
        final e = employees.where((e) => e.id == id);
        final name = e.isEmpty ? null : e.first.fullName.trim();
        return (name == null || name.isEmpty) ? null : name;
      },
    );
    if (tracking == null) return null;
    if (onlyWhenMissing && tracking.fromMessage) return null;
    // Until employees load, an older entry's driver is unknown, not absent.
    if (!tracking.fromMessage &&
        employees.isEmpty &&
        tracking.driverName == null &&
        match.first.driverIdAt(entry.timestamp) != null) {
      return null;
    }
    return tracking.label;
  }

  @override
  Widget build(BuildContext context) {
    if (!MaintenanceLogTracking.appliesTo(entry)) {
      return const SizedBox.shrink();
    }
    final text = textFor(
      entry,
      vehicles: context.watch<VehicleProvider>(),
      employees: context.watch<EmployeeProvider>().employees,
      onlyWhenMissing: onlyWhenMissing,
    );
    if (text == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: SelectableText(text, style: style),
    );
  }
}
