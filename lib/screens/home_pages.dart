import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/rbac/permission.dart';
import '../core/rbac/rbac_manager.dart';
import '../features/auth/domain/entities/user_entity.dart';
import '../features/driver_evaluation/presentation/pages/pending_evaluations_screen.dart';
import '../features/vehicle/presentation/pages/odometer_review_screen.dart';
import 'analytics_screen.dart';
import 'employee_expiry_alert_settings_screen.dart';
import 'employee_expiry_tracker_screen.dart';
import 'expiries_list_screen.dart';
import 'feedback_history_screen.dart';
import 'invoice_list_screen.dart';
import 'maintenance_type_master_screen.dart';
import 'notifications_screen.dart';
import 'shop_master_screen.dart';
import 'vehicle_expiry_alert_settings_screen.dart';
import 'vehicle_expiry_tracker_screen.dart';
import 'vehicle_makes_screen.dart';

/// List and settings screens opened from a sidebar module. Each has its own
/// address below `/home` (e.g. `/home/vehicle-makes?tab=vehicles`), so a page
/// refresh stays on it and the back button still returns to the module.
///
/// Open one with [openHomePage], not `Navigator.push`, which leaves the
/// address of the module in place.
enum HomePage {
  allExpiries(
    'all-expiries',
    anyOf: [AppPermission.viewDashboard, AppPermission.viewActivityLogs],
  ),
  vehicleExpiries(
    'vehicle-expiries',
    anyOf: [
      AppPermission.viewDashboard,
      AppPermission.viewActivityLogs,
      AppPermission.manageVehicles,
    ],
  ),
  employeeExpiries(
    'employee-expiries',
    anyOf: [
      AppPermission.viewDashboard,
      AppPermission.viewActivityLogs,
      AppPermission.manageEmployees,
    ],
  ),
  odometerReview('odometer-review', anyOf: [AppPermission.viewDashboard]),
  analytics(
    'analytics',
    anyOf: [
      AppPermission.manageCompanies,
      AppPermission.manageCustomers,
      AppPermission.manageInvoices,
    ],
  ),
  activityLogs('activity-logs', anyOf: [AppPermission.viewActivityLogs]),
  feedbackHistory(
    'feedback-history',
    anyOf: [
      AppPermission.viewActivityLogs,
      AppPermission.manageCustomers,
      AppPermission.viewFeedback,
      AppPermission.manageEvaluations,
    ],
  ),
  evaluations(
    'evaluations',
    anyOf: [
      AppPermission.viewActivityLogs,
      AppPermission.viewFeedback,
      AppPermission.manageEvaluations,
    ],
  ),
  employeeAlertSettings('employee-alert-settings'),
  vehicleAlertSettings('vehicle-alert-settings'),
  vehicleMakes('vehicle-makes'),
  maintenanceTypes('maintenance-types'),
  maintenanceShops('maintenance-shops'),
  savedInvoices('saved-invoices', anyOf: [AppPermission.manageInvoices]);

  const HomePage(this.slug, {this.anyOf = const []});

  final String slug;

  /// The modules whose menu offers this page. Admins can open every page;
  /// with none listed, only admins can.
  final List<AppPermission> anyOf;

  /// The address can be typed or shared, so the page checks the same access
  /// as the menus that lead to it.
  bool canOpen(UserEntity? user) =>
      RbacManager.isAdmin(user) ||
      anyOf.any((permission) => RbacManager.hasPermission(user, permission));

  Widget _build() => switch (this) {
        allExpiries => const ExpiriesListScreen(),
        vehicleExpiries => const VehicleExpiryTrackerScreen(),
        employeeExpiries => const EmployeeExpiryTrackerScreen(),
        odometerReview => const OdometerReviewScreen(),
        analytics => const AnalyticsScreen(),
        activityLogs => const NotificationsScreen(),
        feedbackHistory => const FeedbackHistoryScreen(),
        evaluations => const PendingEvaluationsScreen(),
        employeeAlertSettings => const EmployeeExpiryAlertSettingsScreen(),
        vehicleAlertSettings => const VehicleExpiryAlertSettingsScreen(),
        vehicleMakes => const VehicleMakesScreen(),
        maintenanceTypes => const MaintenanceTypeMasterScreen(),
        maintenanceShops => const ShopMasterScreen(),
        savedInvoices => const InvoiceListScreen(),
      };
}

/// The routes to nest under `/home`. [build] is replaced in tests.
List<RouteBase> homePageRoutes({
  required UserEntity? Function() currentUser,
  Widget Function(HomePage page)? build,
}) =>
    [
      for (final page in HomePage.values)
        GoRoute(
          path: page.slug,
          redirect: (context, state) {
            final user = currentUser();
            // Null while the session is being restored after a refresh.
            if (user == null || page.canOpen(user)) return null;
            return homeLocation(tab: state.uri.queryParameters['tab']);
          },
          builder: (context, state) => build?.call(page) ?? page._build(),
        ),
    ];

/// The address of [page], or of the module itself, with sidebar module [tab]
/// selected.
String homeLocation({HomePage? page, String? tab}) => Uri(
      path: page == null ? '/home' : '/home/${page.slug}',
      queryParameters: tab == null ? null : {'tab': tab},
    ).toString();

/// Opens [page] on top of the sidebar module the user is in.
void openHomePage(BuildContext context, HomePage page) {
  final router = GoRouter.of(context);
  final tab =
      router.routerDelegate.currentConfiguration.uri.queryParameters['tab'];
  router.go(homeLocation(page: page, tab: tab));
}
