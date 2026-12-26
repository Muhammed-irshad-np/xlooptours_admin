import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/follow_up_order.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_documents.dart';

MaintenanceRecord _record(int day, {bool? completed}) => MaintenanceRecord(
  date: DateTime(2026, 12, day),
  mileage: day,
  isFollowUpRequired: true,
  isFollowUpCompleted: completed,
);

void main() {
  test('pending follow-ups come first, each part newest first', () {
    final records = [
      _record(20, completed: true),
      _record(10),
      _record(25, completed: true),
      _record(15, completed: false),
    ]..sort(comparePendingFollowUpsFirst);

    expect(records.map((r) => r.date.day), [15, 10, 25, 20]);
  });
}
