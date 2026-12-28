import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/core/error/exceptions.dart';
import 'package:xloop_invoice/core/utils/connection_check.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_entity.dart';
import 'package:xloop_invoice/injection_container.dart';

import 'employee_form_test_app.dart';

class _Offline implements ConnectionCheck {
  @override
  Future<void> call() async => throw NetworkException();
}

void main() {
  setUp(() => sl.registerSingleton<ConnectionCheck>(_Offline()));
  tearDown(sl.reset);

  // The provider in the test app throws on any upload or save.
  testWidgets('saving offline says so at once and keeps the form open', (
    tester,
  ) async {
    await pumpEmployeeForm(
      tester,
      employee: EmployeeEntity.empty().copyWith(
        id: 'e1',
        fullName: 'Omar Said',
        countryCode: '+966',
        phoneNumber: '501234567',
      ),
    );
    await tapSave(tester);
    await tester.tap(find.text('Confirm & Save'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(
      find.text('No internet connection. The employee was not saved.'),
      findsOneWidget,
    );
    expect(find.text('Save Employee'), findsOneWidget);
    await clearMessage(tester);
  });
}
