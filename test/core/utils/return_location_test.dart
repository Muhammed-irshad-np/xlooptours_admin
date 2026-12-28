import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/core/utils/return_location.dart';

void main() {
  group('safeReturnLocation', () {
    test('returns the in-app location the user came from', () {
      expect(safeReturnLocation('/home?tab=employees'), '/home?tab=employees');
      expect(safeReturnLocation('/invoices'), '/invoices');
    });

    test('falls back to /home for missing or unsafe values', () {
      expect(safeReturnLocation(null), '/home');
      expect(safeReturnLocation('/'), '/home');
      expect(safeReturnLocation('/login?from=/home'), '/home');
      expect(safeReturnLocation('https://evil.example'), '/home');
      expect(safeReturnLocation('//evil.example'), '/home');
    });
  });

  group('loginLocation', () {
    final employees = Uri.parse('/home?tab=employees');
    String? afterLogin(String login) =>
        safeReturnLocation(Uri.parse(login).queryParameters['from']);

    test('returns to the page after a session that ended by itself', () {
      final login = loginLocation(employees, loggedOut: false);
      expect(Uri.parse(login).path, '/login');
      expect(afterLogin(login), '/home?tab=employees');
    });

    test('starts on the dashboard after a logout', () {
      final login = loginLocation(employees, loggedOut: true);
      expect(login, '/login');
      expect(afterLogin(login), '/home');
    });
  });
}
