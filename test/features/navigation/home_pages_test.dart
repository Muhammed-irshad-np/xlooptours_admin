import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:xloop_invoice/core/rbac/permission.dart';
import 'package:xloop_invoice/features/auth/domain/entities/user_entity.dart';
import 'package:xloop_invoice/screens/home_pages.dart';

UserEntity _user({String role = 'office_staff', List<AppPermission>? can}) =>
    UserEntity(
      id: 'u1',
      email: 'someone@example.com',
      roleId: role,
      permissions: [
        for (final permission in can ?? const <AppPermission>[])
          permission.toPermissionString(),
      ],
    );

void main() {
  late GoRouter router;

  /// The app as it starts on [location], e.g. after a page refresh there.
  Future<void> open(
    WidgetTester tester,
    String location, {
    UserEntity? user,
  }) async {
    router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(
          path: '/home',
          builder: (context, state) => Scaffold(
            body: Column(
              children: [
                Text('module ${state.uri.queryParameters['tab']}'),
                TextButton(
                  onPressed: () =>
                      openHomePage(context, HomePage.vehicleMakes),
                  child: const Text('open makes'),
                ),
              ],
            ),
          ),
          routes: homePageRoutes(
            currentUser: () => user,
            build: (page) => Scaffold(
              appBar: AppBar(title: Text('page ${page.slug}')),
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
  }

  String address() =>
      router.routerDelegate.currentConfiguration.uri.toString();

  testWidgets('opening a page changes the address, back returns to the module',
      (tester) async {
    await open(tester, '/home?tab=vehicles', user: _user(role: 'admin'));
    await tester.tap(find.text('open makes'));
    await tester.pumpAndSettle();
    expect(find.text('page vehicle-makes'), findsOneWidget);
    expect(address(), '/home/vehicle-makes?tab=vehicles');

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('module vehicles'), findsOneWidget);
    expect(address(), '/home?tab=vehicles');
  });

  testWidgets('every page survives a refresh and can still go back',
      (tester) async {
    for (final page in HomePage.values) {
      await open(
        tester,
        homeLocation(page: page, tab: 'vehicles'),
        user: _user(role: 'super_admin'),
      );
      expect(find.text('page ${page.slug}'), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('module vehicles'), findsOneWidget);
    }
  });

  testWidgets('typing the address of a page without access opens the module',
      (tester) async {
    await open(
      tester,
      '/home/vehicle-makes?tab=vehicles',
      user: _user(can: [AppPermission.manageVehicles]),
    );
    expect(find.text('page vehicle-makes'), findsNothing);
    expect(address(), '/home?tab=vehicles');
  });

  test('access follows the menus that offer the page', () {
    final vehicles = _user(can: [AppPermission.manageVehicles]);
    expect(HomePage.vehicleExpiries.canOpen(vehicles), isTrue);
    expect(HomePage.employeeExpiries.canOpen(vehicles), isFalse);
    expect(HomePage.maintenanceTypes.canOpen(vehicles), isFalse);

    final invoices = _user(can: [AppPermission.manageInvoices]);
    expect(HomePage.savedInvoices.canOpen(invoices), isTrue);
    expect(HomePage.analytics.canOpen(invoices), isTrue);
    expect(HomePage.activityLogs.canOpen(invoices), isFalse);

    for (final page in HomePage.values) {
      expect(page.canOpen(_user(role: 'admin')), isTrue);
      expect(page.canOpen(null), isFalse);
    }
  });
}
