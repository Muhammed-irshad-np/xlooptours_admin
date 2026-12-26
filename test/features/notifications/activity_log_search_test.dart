import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_entity.dart';
import 'package:xloop_invoice/features/employee/presentation/providers/employee_provider.dart';
import 'package:xloop_invoice/features/notifications/domain/entities/notification_entity.dart';
import 'package:xloop_invoice/features/notifications/presentation/activity_log_search.dart';
import 'package:xloop_invoice/features/notifications/presentation/providers/notification_provider.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_entity.dart';
import 'package:xloop_invoice/features/vehicle/presentation/providers/vehicle_provider.dart';
import 'package:xloop_invoice/screens/notifications_screen.dart';

final _deleted = NotificationEntity(
  id: '1',
  title: 'Vehicle Deleted',
  message: 'Vehicle Toyota Hiace (ABC 123) has been deleted.',
  timestamp: DateTime(2026, 11, 5, 14, 30),
  type: NotificationType.activity,
  userName: 'Omar Ali',
);
final _added = NotificationEntity(
  id: '2',
  title: 'Employee Added',
  message: 'Employee Sara has been added.',
  timestamp: DateTime(2026, 12, 20, 9),
  type: NotificationType.activity,
  userName: 'Huda',
);

class _Notifications extends ChangeNotifier implements NotificationProvider {
  @override
  List<NotificationEntity> get notifications => [_added, _deleted];

  @override
  bool get isLoading => false;

  @override
  String? get errorMessage => null;

  @override
  dynamic noSuchMethod(Invocation i) => Future<void>.value();
}

class _Vehicles extends ChangeNotifier implements VehicleProvider {
  @override
  List<VehicleEntity> get vehicles => const [];

  @override
  dynamic noSuchMethod(Invocation i) => Future<void>.value();
}

class _Employees extends ChangeNotifier implements EmployeeProvider {
  @override
  List<EmployeeEntity> get employees => const [];

  @override
  dynamic noSuchMethod(Invocation i) => Future<void>.value();
}

void main() {
  test('finds an entry by user, action, name or date', () {
    for (final query in [
      '',
      'omar',
      'DELETED',
      'abc 123',
      'november 2026',
      '05/11/2026',
      '  omar  deleted november ',
    ]) {
      expect(activityMatchesSearch(_deleted, query), isTrue, reason: query);
    }
    expect(activityMatchesSearch(_deleted, 'omar december'), isFalse);
    expect(activityMatchesSearch(_deleted, 'huda'), isFalse);
  });

  testWidgets('the search icon narrows the list and closing it resets', (
    tester,
  ) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<NotificationProvider>(
            create: (_) => _Notifications(),
          ),
          ChangeNotifierProvider<VehicleProvider>(create: (_) => _Vehicles()),
          ChangeNotifierProvider<EmployeeProvider>(create: (_) => _Employees()),
        ],
        child: ScreenUtilInit(
          designSize: const Size(1440, 900),
          builder: (_, __) => const MaterialApp(home: NotificationsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Vehicle Deleted'), findsOneWidget);
    expect(find.text('Employee Added'), findsOneWidget);

    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'omar');
    await tester.pumpAndSettle();
    expect(find.text('Vehicle Deleted'), findsOneWidget);
    expect(find.text('Employee Added'), findsNothing);

    await tester.enterText(find.byType(TextField), 'nobody');
    await tester.pumpAndSettle();
    expect(find.text('No activity matches "nobody"'), findsOneWidget);

    await tester.tap(find.byTooltip('Close search'));
    await tester.pumpAndSettle();
    expect(find.text('Employee Added'), findsOneWidget);
  });
}
