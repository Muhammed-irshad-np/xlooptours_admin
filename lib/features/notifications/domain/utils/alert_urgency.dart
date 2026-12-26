import 'dart:math' as math;

import '../../../vehicle/domain/usecases/get_vehicle_followup_alerts_usecase.dart';
import '../../../vehicle/domain/usecases/get_vehicle_maintenance_alerts_usecase.dart';

/// How urgent an alert is, in days until it is due. Below zero is overdue,
/// zero is due today, above zero is upcoming, so sorting ascending puts the
/// most overdue first and the furthest away last.
///
/// Alerts counted in km are turned into days with [kmPerDay], so that a
/// service 900 km late can be ranked against a document 400 days late.
class AlertUrgency {
  AlertUrgency._();

  /// Agreed rule: 100 km counts as one day.
  static const int kmPerDay = 100;

  static double maintenance(VehicleMaintenanceAlert alert) {
    if (alert.isDateTrigger) {
      return ((alert.daysRemaining ?? 0) - (alert.daysOverdue ?? 0)).toDouble();
    }
    return (0 - alert.kmOverdue) / kmPerDay;
  }

  /// A revisit is due on its date or its mileage, whichever comes first. One
  /// with neither counts as due today.
  static double followUp(VehicleFollowUpAlert alert, {DateTime? now}) {
    final due = <double>[];

    final date = alert.nextServiceDate;
    if (date != null) {
      final today = now ?? DateTime.now();
      // In UTC every day has 24 hours, so a clock change can't lose a day.
      due.add(
        DateTime.utc(date.year, date.month, date.day)
            .difference(DateTime.utc(today.year, today.month, today.day))
            .inDays
            .toDouble(),
      );
    }

    final mileage = alert.nextServiceMileage;
    if (mileage != null && mileage > 0) {
      due.add((mileage - (alert.currentMileage ?? 0)) / kmPerDay);
    }

    return due.isEmpty ? 0 : due.reduce(math.min);
  }
}
