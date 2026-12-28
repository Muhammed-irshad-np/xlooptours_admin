import 'package:flutter_test/flutter_test.dart';

import 'revisit_tracker_test_app.dart';

void main() {
  testWidgets('open follow-ups are listed before they are due, late first', (
    tester,
  ) async {
    await pumpRevisits(tester, [
      followUp('Later', date: DateTime.now().add(const Duration(days: 40))),
      followUp('By mileage', km: 55000),
      followUp('Mileage reached', km: 49000),
      followUp('Late', date: DateTime.now().subtract(const Duration(days: 9))),
      followUp('Done', km: 49000).copyWith(isFollowUpCompleted: true),
    ]);

    for (final reason in ['Later', 'By mileage', 'Mileage reached', 'Late']) {
      expect(find.text(reason), findsOneWidget, reason: reason);
    }
    expect(find.text('Done'), findsNothing);
    expect(find.text('Overdue'), findsNWidgets(2));
    expect(find.text('Follow Up'), findsNWidgets(2));
    expect(
      tester.getTopLeft(find.text('Late')).dy,
      lessThan(tester.getTopLeft(find.text('Later')).dy),
    );
  });
}
