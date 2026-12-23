import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../employee/presentation/providers/employee_provider.dart';
import '../../domain/entities/maintenance_alert_id.dart';
import '../../domain/entities/vehicle_entity.dart';

/// The driver who had [vehicle] on [date], for stamping onto a maintenance
/// record when it is saved. Loads employees first if nothing has yet.
/// Both fields are null when no driver was assigned on that date.
Future<({String? id, String? name})> lookupDriverAt(
  BuildContext context,
  VehicleEntity vehicle,
  DateTime date,
) async {
  final driverId = vehicle.driverIdAt(date);
  if (driverId == null) return (id: null, name: null);

  final employees = context.read<EmployeeProvider>();
  if (employees.employees.isEmpty) {
    await employees.fetchAllEmployees();
  }
  final match = employees.employees.where((e) => e.id == driverId);
  final name = match.isNotEmpty ? match.first.fullName.trim() : null;
  return (id: driverId, name: (name == null || name.isEmpty) ? null : name);
}

/// Name of the driver currently on [vehicle], from already-loaded employees.
String? currentDriverName(BuildContext context, VehicleEntity vehicle) {
  final driverId = vehicle.currentDriverId;
  if (driverId == null) return null;
  final match = context
      .read<EmployeeProvider>()
      .employees
      .where((e) => e.id == driverId);
  if (match.isEmpty) return null;
  final name = match.first.fullName.trim();
  return name.isEmpty ? null : name;
}

/// Driver to show against a maintenance entry: the name stored when it was
/// saved, or for entries saved before drivers were recorded, the tafweed
/// holder on [date] from already-loaded employees.
String? driverNameForEntry(
  BuildContext context,
  VehicleEntity vehicle, {
  required String? stored,
  required DateTime date,
}) {
  if (stored != null && stored.isNotEmpty) return stored;
  final driverId = vehicle.driverIdAt(date);
  if (driverId == null) return null;
  final match = context
      .read<EmployeeProvider>()
      .employees
      .where((e) => e.id == driverId);
  if (match.isEmpty) return null;
  final name = match.first.fullName.trim();
  return name.isEmpty ? null : name;
}
