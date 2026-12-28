import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/features/vehicle/presentation/widgets/expiry_date_check.dart';

void main() {
  test('a tafweed must expire after the day it is issued', () {
    final issued = DateTime(2026, 12, 10, 15);
    expect(tafweedDatesError(issued, DateTime(2026, 11, 10)), isNotNull);
    expect(tafweedDatesError(issued, DateTime(2026, 12, 10, 23)), isNotNull);
    expect(tafweedDatesError(issued, DateTime(2026, 12, 11)), isNull);
  });
}
