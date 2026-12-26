import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:xloop_invoice/features/auth/domain/entities/user_entity.dart';
import 'package:xloop_invoice/features/auth/presentation/providers/auth_provider.dart';
import 'package:xloop_invoice/features/vehicle/presentation/widgets/expiry_date_check.dart';

class _Auth extends ChangeNotifier implements AuthProvider {
  _Auth(this.user);

  @override
  final UserEntity? user;

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

void main() {
  test('a tafweed must expire after the day it is issued', () {
    final issued = DateTime(2026, 12, 10, 15);
    expect(tafweedDatesError(issued, DateTime(2026, 11, 10)), isNotNull);
    expect(tafweedDatesError(issued, DateTime(2026, 12, 10, 23)), isNotNull);
    expect(tafweedDatesError(issued, DateTime(2026, 12, 11)), isNull);
  });

  Future<bool?> check(
    WidgetTester tester, {
    required String role,
    required DateTime? current,
    required DateTime expiry,
    String? press,
  }) async {
    bool? result;
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>(
        create: (_) => _Auth(UserEntity(id: 'u1', roleId: role)),
        child: ScreenUtilInit(
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async =>
                      result = await checkNotEarlierThanCurrent(
                        context,
                        document: 'Fahas',
                        current: current,
                        expiry: expiry,
                      ),
                  child: const Text('check'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('check'));
    await tester.pump();
    if (press != null) {
      await tester.pumpAndSettle();
      await tester.tap(find.text(press));
      await tester.pumpAndSettle();
    }
    return result;
  }

  // The example on the card: 04 December moved back to 21 November.
  final current = DateTime(2026, 12, 4);
  final earlier = DateTime(2026, 11, 21);

  testWidgets('an earlier date is refused, naming both dates', (t) async {
    expect(
      await check(t, role: 'office_staff', current: current, expiry: earlier),
      isFalse,
    );
    expect(find.textContaining('21 Nov 2026'), findsOneWidget);
    expect(find.textContaining('04 Dec 2026'), findsOneWidget);
    await t.pump(const Duration(seconds: 10));
  });

  for (final (press, allowed) in [
    ('Go Back', false),
    ('Save as Correction', true),
  ]) {
    testWidgets('an admin is asked; $press gives $allowed', (t) async {
      expect(
        await check(
          t,
          role: 'admin',
          current: current,
          expiry: earlier,
          press: press,
        ),
        allowed,
      );
    });
  }

  testWidgets('the same day, a later day or a first date is fine', (t) async {
    for (final (from, to) in [
      (current, DateTime(2026, 12, 4, 9)),
      (current, DateTime(2027, 12, 4)),
      (null, earlier),
    ]) {
      expect(
        await check(t, role: 'office_staff', current: from, expiry: to),
        isTrue,
      );
    }
  });
}
