import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart'; // Import for kReleaseMode
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:go_router/go_router.dart';
import 'package:url_strategy/url_strategy.dart'; // Import url_strategy
import 'package:provider/provider.dart';
import 'screens/login_screen.dart';
import 'firebase_options.dart' as prod_options;
import 'firebase_options_dev.dart' as dev_options;
import 'injection_container.dart' as di;
import 'core/utils/return_location.dart';
import 'features/auth/presentation/providers/auth_provider.dart';
import 'features/notifications/presentation/providers/notification_provider.dart';
import 'features/company/presentation/providers/company_provider.dart';
import 'features/customer/presentation/providers/customer_provider.dart';
import 'features/employee/presentation/providers/employee_provider.dart';
import 'features/vehicle/presentation/providers/odometer_provider.dart';
import 'features/vehicle/presentation/providers/vehicle_provider.dart';
import 'features/invoice/presentation/providers/invoice_provider.dart';
import 'features/analytics/presentation/providers/analytics_provider.dart';
import 'features/xloop_vault/presentation/providers/vault_provider.dart';
import 'features/feedback/presentation/providers/feedback_provider.dart';
import 'features/driver_evaluation/presentation/providers/admin_evaluation_provider.dart';
import 'features/driver_evaluation/presentation/providers/driver_form_provider.dart';
import 'features/user_management/presentation/providers/user_management_provider.dart';
import 'features/driver_evaluation/presentation/pages/driver_web_form_screen.dart';
import 'features/finance/presentation/pages/finance_dashboard_page.dart';
import 'features/finance/presentation/pages/driver_expense_form_page.dart';
import 'features/finance/presentation/providers/finance_provider.dart';
import 'features/finance/presentation/providers/fund_account_provider.dart';
import 'features/finance/presentation/providers/petty_cash_provider.dart';
import 'features/finance/presentation/providers/cash_advance_provider.dart';
import 'features/finance/presentation/providers/salary_provider.dart';
import 'features/finance/presentation/providers/finance_report_provider.dart';
import 'features/finance/domain/services/finance_change_feed.dart';

import 'screens/invoice_form_screen.dart';
import 'screens/pdf_preview_screen.dart';
import 'features/invoice/domain/entities/invoice_entity.dart';
import 'screens/admin_layout.dart';
import 'core/widgets/app_scaffold_messenger.dart';
import 'core/widgets/app_selection_area.dart';
import 'core/widgets/upload_progress_overlay.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'features/company/domain/entities/company_entity.dart';
import 'screens/public/registration_screen.dart';
import 'screens/companies_screen.dart';
import 'screens/company_form_screen.dart';

import 'features/vehicle/domain/entities/vehicle_entity.dart';
import 'screens/invoice_list_screen.dart';
import 'screens/analytics_screen.dart';
import 'features/customer/domain/entities/customer_entity.dart';
import 'screens/customer_form_screen.dart';
import 'screens/customer_list_screen.dart';
import 'screens/public/under_maintenance_screen.dart';
// Added
// import 'screens/vehicles_screen.dart'; // Removed unused import
import 'screens/vehicle_form_screen.dart'; // Added
import 'screens/expiries_list_screen.dart';
import 'screens/home_pages.dart';
import 'features/feedback/presentation/pages/feedback_form_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  setPathUrlStrategy(); // Remove hash (#) from url

  // Global Error Handling
  FlutterError.onError = (FlutterErrorDetails details) {
    // Log the error (can be sent to Crashlytics/Sentry here)
    debugPrint('Flutter Error: ${details.exception}');
    debugPrint('Stacktrace: ${details.stack}');
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    // Catch asynchronous errors
    debugPrint('Async Error: $error');
    debugPrint('Stacktrace: $stack');
    return true; // Prevent default error handlings
  };

  ErrorWidget.builder = (FlutterErrorDetails details) {
    return Material(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, color: Colors.red, size: 48),
              const SizedBox(height: 16),
              const Text(
                'Something went wrong!',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                kDebugMode
                    ? details.exceptionAsString()
                    : 'An unexpected error occurred.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey),
              ),
            ],
          ),
        ),
      ),
    );
  };

  const environment = String.fromEnvironment('ENV', defaultValue: 'prod');

  try {
    await Firebase.initializeApp(
      options: environment == 'dev'
          ? dev_options.DefaultFirebaseOptions.currentPlatform
          : prod_options.DefaultFirebaseOptions.currentPlatform,
    );
    debugPrint(
      'Firebase initialized successfully for $environment environment',
    );
  } catch (e, stackTrace) {
    final errorMessage = e.toString().toLowerCase();
    if (errorMessage.contains('already initialized') ||
        errorMessage.contains('duplicate app')) {
      debugPrint('Firebase already initialized');
    } else {
      debugPrint('Firebase initialization error: $e');
      debugPrint('Stack trace: $stackTrace');
    }
  }

  await di.init(); // Initialize Dependency Injection

  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();

    _router = GoRouter(
      initialLocation: '/',
      redirect: (context, state) {
        final authProvider = di.sl<AuthProvider>();
        final isLoggedIn = authProvider.user != null;
        final isLoggingIn =
            state.uri.path == '/login' || state.uri.path == '/login/';
        final isRegistering = state.uri.path.startsWith('/register');
        final isFeedback = state.uri.path.startsWith('/feedback');
        final isEvaluate = state.uri.path.startsWith('/evaluate');
        final isDriverExpense = state.uri.path.startsWith('/driver-expense');
        final isRoot = state.uri.path == '/';

        debugPrint(
          'GoRouter Redirect: path=${state.uri.path}, isLoggedIn=$isLoggedIn, isEvaluate=$isEvaluate, isRoot=$isRoot',
        );

        if (isRegistering || isFeedback || isEvaluate || isDriverExpense) {
          return null;
        }

        // Maintenance Screen Logic
        if (isRoot) {
          if (kReleaseMode && kIsWeb) {
            // In Release mode, let it go to '/' which is UnderMaintenanceScreen.
            // Web only: a phone has no address bar to type /admin into.
            return null;
          } else {
            // In Debug/Learner mode, we want to skip maintenance.
            // So we fall through to Auth checks below.
            // Note: If we are logged in, we should redirect to /home.
            // If not logged in, we should redirect to /login.
          }
        }

        // On a page refresh Firebase restores the session asynchronously, so
        // the user is briefly null. Stay on the requested URL until the session
        // resolves (MaterialApp.router shows a loader meanwhile) and re-run.
        if (authProvider.isResolvingSession) {
          return null;
        }

        if (!isLoggedIn && !isLoggingIn) {
          return loginLocation(
            state.uri,
            loggedOut: authProvider.hasLoggedOut,
          );
        }

        if (isLoggedIn && (isLoggingIn || isRoot)) {
          return safeReturnLocation(state.uri.queryParameters['from']);
        }

        return null;
      },
      refreshListenable: di.sl<AuthProvider>(),
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const UnderMaintenanceScreen(),
        ),
        GoRoute(path: '/admin', redirect: (_, __) => '/home'),
        GoRoute(
          path: '/login',
          builder: (context, state) => const LoginScreen(),
        ),
        GoRoute(
          path: '/home',
          builder: (context, state) =>
              AdminLayout(tab: state.uri.queryParameters['tab']),
          routes: homePageRoutes(currentUser: () => di.sl<AuthProvider>().user),
        ),
        GoRoute(
          path: '/invoice',
          builder: (context, state) {
            final invoice = state.extra as InvoiceEntity?;
            return InvoiceFormScreen(invoiceToEdit: invoice);
          },
        ),
        GoRoute(
          path: '/preview',
          builder: (context, state) {
            final invoice = state.extra as InvoiceEntity;
            return PDFPreviewScreen(invoice: invoice);
          },
        ),
        GoRoute(
          path: '/register',
          builder: (context, state) {
            final companyId = state.uri.queryParameters['companyId'];
            return RegistrationScreen(companyId: companyId);
          },
        ),
        GoRoute(
          path: '/feedback',
          builder: (context, state) {
            final clientName = state.uri.queryParameters['clientName'];
            final companyName = state.uri.queryParameters['companyName'];
            final driverName = state.uri.queryParameters['driverName'];
            return FeedbackFormScreen(
              prefilledClientName: clientName,
              prefilledCompanyName: companyName,
              prefilledDriverName: driverName,
            );
          },
        ),
        GoRoute(
          path: '/evaluate',
          builder: (context, state) {
            final evaluationId = state.uri.queryParameters['id'] ?? '';
            return DriverWebFormScreen(evaluationId: evaluationId);
          },
        ),
        GoRoute(
          path: '/companies',
          builder: (context, state) {
            final isSelectionMode =
                state.uri.queryParameters['selection'] == 'true';
            return CompaniesScreen(isSelectionMode: isSelectionMode);
          },
        ),
        GoRoute(
          path: '/companies/form',
          builder: (context, state) {
            final company = state.extra as CompanyEntity?;
            return CompanyFormScreen(company: company);
          },
        ),
        GoRoute(
          path: '/customers',
          builder: (context, state) => const CustomerListScreen(),
        ),
        GoRoute(
          path: '/customers/form',
          builder: (context, state) {
            final customer = state.extra as CustomerEntity?;
            return CustomerFormScreen(customer: customer);
          },
        ),
        GoRoute(
          path: '/analytics',
          builder: (context, state) => const AnalyticsScreen(),
        ),
        GoRoute(
          path: '/invoices',
          builder: (context, state) => const InvoiceListScreen(),
        ),
        GoRoute(
          path: '/vehicles/form',
          builder: (context, state) {
            final vehicle = state.extra as VehicleEntity?;
            return VehicleFormScreen(vehicle: vehicle);
          },
        ),
        GoRoute(
          path: '/expiries',
          builder: (context, state) => const ExpiriesListScreen(),
        ),
        GoRoute(
          path: '/finance',
          builder: (context, state) => const FinanceDashboardPage(),
        ),
        GoRoute(
          path: '/driver-expense',
          builder: (context, state) => const DriverExpenseFormPage(),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => di.sl<AuthProvider>()),
        ChangeNotifierProvider(create: (_) => di.sl<NotificationProvider>()),
        ChangeNotifierProvider(create: (_) => di.sl<CompanyProvider>()),
        ChangeNotifierProvider(create: (_) => di.sl<CustomerProvider>()),
        ChangeNotifierProvider(create: (_) => di.sl<EmployeeProvider>()),
        ChangeNotifierProvider(create: (_) => di.sl<VehicleProvider>()),
        ChangeNotifierProvider(create: (_) => di.sl<OdometerProvider>()),
        ChangeNotifierProvider(create: (_) => di.sl<InvoiceProvider>()),
        ChangeNotifierProvider(create: (_) => di.sl<AnalyticsProvider>()),
        ChangeNotifierProvider(create: (_) => di.sl<VaultProvider>()),
        ChangeNotifierProvider(create: (_) => di.sl<FeedbackProvider>()),
        ChangeNotifierProvider(create: (_) => di.sl<AdminEvaluationProvider>()),
        ChangeNotifierProvider(create: (_) => di.sl<DriverFormProvider>()),
        ChangeNotifierProvider(create: (_) => di.sl<FinanceProvider>()),
        ChangeNotifierProvider(create: (_) => di.sl<FundAccountProvider>()),
        ChangeNotifierProvider(create: (_) => di.sl<PettyCashProvider>()),
        ChangeNotifierProvider(create: (_) => di.sl<CashAdvanceProvider>()),
        ChangeNotifierProvider(create: (_) => di.sl<SalaryProvider>()),
        ChangeNotifierProvider(create: (_) => di.sl<FinanceReportProvider>()),
        Provider<FinanceChangeFeed>(create: (_) => di.sl<FinanceChangeFeed>()),
        ChangeNotifierProvider(create: (_) => di.sl<UserManagementProvider>()),
      ],
      child: ScreenUtilInit(
        designSize: const Size(1440, 900),
        minTextAdapt: true,
        splitScreenMode: true,
        builder: (_, child) {
          return MaterialApp.router(
            routerConfig: _router,
            builder: (context, child) {
              // Don't build any page until the session is known, otherwise
              // protected pages render (and load data) with no user.
              final isResolving = context.select<AuthProvider, bool>(
                (auth) => auth.isResolvingSession,
              );
              if (isResolving) {
                return const Scaffold(
                  body: Center(child: CircularProgressIndicator()),
                );
              }
              return AppScaffoldMessenger(
                child: UploadProgressOverlay(
                  child: AppSelectionArea(child: child!),
                ),
              );
            },
            debugShowCheckedModeBanner: false,
            title: 'Xloop Tours Admin',
            theme: ThemeData(
              colorScheme: ColorScheme.fromSeed(
                seedColor: const Color(0xFF13b1f2),
              ),
              useMaterial3: true,
              textTheme: GoogleFonts.merriweatherTextTheme(),
            ),
          );
        },
      ),
    );
  }
}
