import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/widgets/add_maintenance_record_dialog.dart';
import 'package:xloop_invoice/widgets/complete_follow_up_dialog.dart';

import 'revisit_tracker_test_app.dart';

void main() {
  testWidgets('Complete Revisit completes that follow-up', (tester) async {
    final record = followUp('Check for leaks', km: 49000);
    await pumpRevisits(tester, [record]);
    await tester.tap(find.text('Complete Revisit'));
    await tester.pumpAndSettle();

    // It used to open an empty new record, which left the follow-up open.
    expect(find.byType(AddMaintenanceRecordDialog), findsNothing);
    final dialog = tester.widget<CompleteFollowUpDialog>(
      find.byType(CompleteFollowUpDialog),
    );
    expect(dialog.record, record);
  });
}
