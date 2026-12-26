import 'core/utils/connection_check.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'package:firebase_storage/firebase_storage.dart';
import 'package:get_it/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'services/dev_database_sync_service.dart';

import 'features/auth/data/datasources/auth_remote_data_source.dart';
import 'features/auth/data/repositories/auth_repository_impl.dart';
import 'features/auth/domain/repositories/auth_repository.dart';
import 'features/auth/domain/usecases/auth_getters.dart';
import 'features/auth/domain/usecases/sign_in_with_email.dart';
import 'features/auth/domain/usecases/sign_out.dart';
import 'features/auth/presentation/providers/auth_provider.dart';

import 'features/notifications/data/datasources/notification_remote_data_source.dart';
import 'features/notifications/data/repositories/notification_repository_impl.dart';
import 'features/notifications/domain/repositories/notification_repository.dart';
import 'features/notifications/domain/usecases/notification_usecases.dart';
import 'features/notifications/domain/usecases/mark_all_notifications_as_read.dart';
import 'features/notifications/presentation/providers/notification_provider.dart';

import 'features/employee/domain/usecases/get_employee_expiry_alerts_usecase.dart';
import 'features/employee/domain/usecases/get_employee_settings_usecase.dart';
import 'features/employee/domain/usecases/update_employee_settings_usecase.dart';
import 'features/employee/domain/usecases/get_employee_roles_usecase.dart';
import 'features/employee/domain/usecases/save_employee_role_usecase.dart';
import 'features/employee/domain/usecases/delete_employee_role_usecase.dart';
import 'features/employee/domain/usecases/get_document_renewals_usecase.dart';

import 'features/employee/data/datasources/employee_remote_data_source.dart';
import 'features/employee/data/repositories/employee_repository_impl.dart';
import 'features/employee/domain/repositories/employee_repository.dart';
import 'features/employee/domain/usecases/delete_employee_usecase.dart';
import 'features/employee/domain/usecases/get_all_employees_usecase.dart';
import 'features/employee/domain/usecases/insert_employee_usecase.dart';
import 'features/employee/domain/usecases/ensure_employee_codes_usecase.dart';
import 'features/employee/domain/usecases/update_employee_usecase.dart';
import 'features/employee/domain/usecases/upload_document_attachment_usecase.dart';
import 'features/employee/domain/usecases/upload_employee_image_usecase.dart';
import 'features/employee/presentation/providers/employee_provider.dart';

import 'features/vehicle/data/datasources/odometer_remote_data_source.dart';
import 'features/vehicle/data/repositories/odometer_repository_impl.dart';
import 'features/vehicle/domain/entities/odometer_policy.dart';
import 'features/vehicle/domain/repositories/odometer_repository.dart';
import 'features/vehicle/domain/usecases/get_odometer_readings_usecase.dart';
import 'features/vehicle/domain/usecases/get_odometer_review_queue_usecase.dart';
import 'features/vehicle/domain/usecases/record_odometer_reading_usecase.dart';
import 'features/vehicle/domain/usecases/review_odometer_reading_usecase.dart';
import 'features/vehicle/domain/usecases/validate_odometer_reading_usecase.dart';
import 'features/vehicle/presentation/providers/odometer_provider.dart';
import 'features/vehicle/data/datasources/vehicle_remote_data_source.dart';
import 'features/vehicle/data/repositories/vehicle_repository_impl.dart';
import 'features/vehicle/domain/repositories/vehicle_repository.dart';
import 'features/vehicle/domain/usecases/delete_vehicle_make_usecase.dart';
import 'features/vehicle/domain/usecases/delete_vehicle_usecase.dart';
import 'features/vehicle/domain/usecases/get_all_vehicle_makes_usecase.dart';
import 'features/vehicle/domain/usecases/get_all_vehicles_usecase.dart';
import 'features/vehicle/domain/usecases/insert_vehicle_make_usecase.dart';
import 'features/vehicle/domain/usecases/insert_vehicle_usecase.dart';
import 'features/vehicle/domain/usecases/update_vehicle_make_usecase.dart';
import 'features/vehicle/domain/usecases/update_vehicle_usecase.dart';
import 'features/vehicle/domain/usecases/modify_vehicle_usecase.dart';
import 'features/vehicle/domain/usecases/upload_vehicle_document_usecase.dart';
import 'features/vehicle/domain/usecases/upload_vehicle_image_usecase.dart';
import 'features/vehicle/domain/usecases/get_vehicles_needing_odo_update_usecase.dart';
import 'features/vehicle/domain/usecases/get_vehicle_maintenance_alerts_usecase.dart';
import 'features/vehicle/domain/usecases/get_all_maintenance_types_usecase.dart';
import 'features/vehicle/domain/usecases/insert_maintenance_type_usecase.dart';
import 'features/vehicle/domain/usecases/update_maintenance_type_usecase.dart';
import 'features/vehicle/domain/usecases/delete_maintenance_type_usecase.dart';
import 'features/vehicle/domain/usecases/get_vehicle_expiry_alerts_usecase.dart';
import 'features/vehicle/domain/usecases/get_vehicle_settings_usecase.dart';
import 'features/vehicle/domain/usecases/update_vehicle_settings_usecase.dart';
import 'features/vehicle/domain/usecases/get_vehicle_followup_alerts_usecase.dart';
import 'features/vehicle/domain/usecases/extend_vehicle_maintenance_usecase.dart';
import 'features/vehicle/domain/usecases/get_all_shops_usecase.dart';
import 'features/vehicle/domain/usecases/insert_shop_usecase.dart';
import 'features/vehicle/domain/usecases/update_shop_usecase.dart';
import 'features/vehicle/domain/usecases/delete_shop_usecase.dart';
import 'features/vehicle/presentation/providers/vehicle_provider.dart';

import 'features/company/data/datasources/company_remote_data_source.dart';
import 'features/company/data/repositories/company_repository_impl.dart';
import 'features/company/domain/repositories/company_repository.dart';
import 'features/company/domain/usecases/company_usecases.dart';
import 'features/company/presentation/providers/company_provider.dart';

import 'features/customer/data/datasources/customer_remote_data_source.dart';
import 'features/customer/data/repositories/customer_repository_impl.dart';
import 'features/customer/domain/repositories/customer_repository.dart';
import 'features/customer/domain/usecases/get_all_customers_usecase.dart';
import 'features/customer/domain/usecases/get_customers_for_company_usecase.dart';
import 'features/customer/domain/usecases/insert_customer_usecase.dart';
import 'features/customer/domain/usecases/update_customer_usecase.dart';
import 'features/customer/domain/usecases/delete_customer_usecase.dart';
import 'features/customer/presentation/providers/customer_provider.dart';

import 'features/invoice/data/datasources/invoice_remote_data_source.dart';
import 'features/invoice/data/repositories/invoice_repository_impl.dart';
import 'features/invoice/domain/repositories/invoice_repository.dart';
import 'features/invoice/domain/usecases/delete_invoice_usecase.dart';
import 'features/invoice/domain/usecases/generate_invoice_number_usecase.dart';
import 'features/invoice/domain/usecases/get_all_invoices_usecase.dart';
import 'features/invoice/domain/usecases/insert_invoice_usecase.dart';
import 'features/invoice/domain/usecases/update_invoice_usecase.dart';
import 'features/invoice/presentation/providers/invoice_provider.dart';

import 'features/analytics/domain/usecases/get_analytics_usecase.dart';
import 'features/analytics/presentation/providers/analytics_provider.dart';

import 'features/xloop_vault/data/datasources/vault_remote_data_source.dart';
import 'features/xloop_vault/data/repositories/vault_repository_impl.dart';
import 'features/xloop_vault/domain/repositories/vault_repository.dart';
import 'features/xloop_vault/domain/usecases/vault_usecases.dart';
import 'features/xloop_vault/domain/usecases/get_vault_expiry_alerts_usecase.dart';
import 'features/xloop_vault/presentation/providers/vault_provider.dart';

import 'features/feedback/data/datasources/feedback_remote_data_source.dart';
import 'features/feedback/data/repositories/feedback_repository_impl.dart';
import 'features/feedback/domain/repositories/feedback_repository.dart';
import 'features/feedback/domain/usecases/submit_feedback_usecase.dart';
import 'features/feedback/domain/usecases/get_latest_feedbacks_usecase.dart';
import 'features/feedback/presentation/providers/feedback_provider.dart';

import 'features/driver_evaluation/data/datasources/evaluation_remote_data_source.dart';
import 'features/driver_evaluation/data/repositories/evaluation_repository_impl.dart';
import 'features/driver_evaluation/domain/repositories/evaluation_repository.dart';
import 'features/driver_evaluation/domain/usecases/generate_evaluation_link_usecase.dart';
import 'features/driver_evaluation/domain/usecases/get_pending_evaluations_usecase.dart';
import 'features/driver_evaluation/domain/usecases/submit_admin_score_usecase.dart';
import 'features/driver_evaluation/domain/usecases/submit_driver_form_usecase.dart';
import 'features/driver_evaluation/domain/usecases/get_evaluation_by_id_usecase.dart';
import 'features/driver_evaluation/domain/usecases/delete_evaluation_usecase.dart';
import 'features/driver_evaluation/presentation/providers/admin_evaluation_provider.dart';
import 'features/driver_evaluation/presentation/providers/driver_form_provider.dart';

import 'features/finance/data/datasources/finance_remote_data_source.dart';
import 'features/finance/data/datasources/firestore_finance_change_feed.dart';
import 'features/finance/data/datasources/live_sync_finance_data_source.dart';
import 'features/finance/domain/services/finance_change_feed.dart';
import 'features/finance/data/repositories/finance_repository_impl.dart';
import 'features/finance/domain/repositories/finance_repository.dart';
import 'features/finance/domain/usecases/get_all_expenses_usecase.dart';
import 'features/finance/domain/usecases/get_expenses_by_date_range_usecase.dart';
import 'features/finance/domain/usecases/get_expenses_by_account_usecase.dart';
import 'features/finance/domain/usecases/insert_expense_usecase.dart';
import 'features/finance/domain/usecases/update_expense_usecase.dart';
import 'features/finance/domain/usecases/delete_expense_usecase.dart';
import 'features/finance/domain/usecases/approve_expense_usecase.dart';
import 'features/finance/domain/usecases/reject_expense_usecase.dart';
import 'features/finance/domain/usecases/void_expense_usecase.dart';
import 'features/finance/domain/usecases/generate_reference_number_usecase.dart';
import 'features/finance/domain/usecases/upload_receipt_usecase.dart';
import 'features/finance/domain/usecases/generate_account_code_usecase.dart';
import 'features/finance/domain/usecases/get_all_fund_accounts_usecase.dart';
import 'features/finance/domain/usecases/insert_fund_account_usecase.dart';
import 'features/finance/domain/usecases/update_fund_account_usecase.dart';
import 'features/finance/domain/usecases/reorder_fund_accounts_usecase.dart';
import 'features/finance/domain/usecases/delete_fund_account_usecase.dart';
import 'features/finance/domain/usecases/get_transactions_usecase.dart';
import 'features/finance/domain/usecases/get_all_transactions_usecase.dart';
import 'features/finance/domain/usecases/get_transaction_by_id_usecase.dart';
import 'features/finance/domain/usecases/insert_transaction_usecase.dart';
import 'features/finance/domain/usecases/post_fund_movement_usecase.dart';
import 'features/finance/domain/usecases/transfer_funds_usecase.dart';
import 'features/finance/domain/usecases/cash_advance_usecases.dart';
import 'features/finance/domain/usecases/salary_usecases.dart';
import 'features/finance/domain/usecases/finance_policy_usecases.dart';
import 'features/finance/domain/usecases/get_petty_cash_sessions_usecase.dart';
import 'features/finance/domain/usecases/get_open_session_usecase.dart';
import 'features/finance/domain/usecases/open_petty_cash_session_usecase.dart';
import 'features/finance/domain/usecases/close_petty_cash_session_usecase.dart';
import 'features/finance/domain/usecases/verify_petty_cash_session_usecase.dart';
import 'features/finance/domain/usecases/upload_closing_sheet_usecase.dart';
import 'features/finance/domain/usecases/get_session_expenses_usecase.dart';
import 'features/finance/domain/usecases/transfer_bucket_usecase.dart';
import 'features/finance/domain/usecases/get_expense_categories_usecase.dart';
import 'features/finance/domain/usecases/insert_expense_category_usecase.dart';
import 'features/finance/domain/usecases/update_expense_category_usecase.dart';
import 'features/finance/domain/usecases/delete_expense_category_usecase.dart';
import 'features/finance/domain/usecases/get_fund_account_types_usecase.dart';
import 'features/finance/domain/usecases/insert_fund_account_type_usecase.dart';
import 'features/finance/domain/usecases/update_fund_account_type_usecase.dart';
import 'features/finance/domain/usecases/delete_fund_account_type_usecase.dart';
import 'features/finance/presentation/providers/finance_provider.dart';
import 'features/finance/presentation/providers/fund_account_provider.dart';
import 'features/finance/presentation/providers/petty_cash_provider.dart';
import 'features/finance/presentation/providers/cash_advance_provider.dart';
import 'features/finance/presentation/providers/salary_provider.dart';
import 'features/finance/presentation/providers/finance_report_provider.dart';

import 'features/user_management/data/datasources/user_management_remote_data_source.dart';
import 'features/user_management/data/repositories/user_management_repository_impl.dart';
import 'features/user_management/domain/repositories/user_management_repository.dart';
import 'features/user_management/domain/usecases/change_user_login_email.dart';
import 'features/user_management/domain/usecases/change_user_password.dart';
import 'features/user_management/domain/usecases/create_role.dart';
import 'features/user_management/domain/usecases/create_user.dart';
import 'features/user_management/domain/usecases/delete_role.dart';
import 'features/user_management/domain/usecases/get_all_roles.dart';
import 'features/user_management/domain/usecases/get_all_users.dart';
import 'features/user_management/domain/usecases/seed_default_roles.dart';
import 'features/user_management/domain/usecases/toggle_user_status.dart';
import 'features/user_management/domain/usecases/update_role.dart';
import 'features/user_management/domain/usecases/update_user.dart';
import 'features/user_management/presentation/providers/user_management_provider.dart';

final sl = GetIt.instance; // sl stands for Service Locator

Future<void> init() async {
  //! Features - Authentication
  // State Management (Provider) - Must be LazySingleton so GoRouter and MultiProvider share the exact same instance!
  sl.registerLazySingleton(
    () => AuthProvider(
      signInWithEmail: sl(),
      signOut: sl(),
      getCurrentUser: sl(),
      getAuthStateChanges: sl(),
      authRepository: sl(),
    ),
  );

  // UseCases
  sl.registerLazySingleton(() => SignInWithEmail(sl()));
  sl.registerLazySingleton(() => SignOut(sl()));
  sl.registerLazySingleton(() => GetCurrentUser(sl()));
  sl.registerLazySingleton(() => GetAuthStateChanges(sl()));

  // Repositories
  sl.registerLazySingleton<AuthRepository>(
    () => AuthRepositoryImpl(remoteDataSource: sl()),
  );

  // Data sources
  sl.registerLazySingleton<AuthRemoteDataSource>(
    () => AuthRemoteDataSourceImpl(
      auth: sl(),
      firestore: sl(),
    ),
  );

  //! Features - Notifications
  // State Management (Provider)
  sl.registerFactory(
    () => NotificationProvider(
      getNotifications: sl(),
      insertNotification: sl(),
      markNotificationAsRead: sl(),
      markAllNotificationsAsRead: sl(),
      getEmployeeExpiryAlerts: sl(),
      getVehicleMaintenanceAlerts: sl(),
      getVehicleExpiryAlerts: sl(),
      getVehicleFollowUpAlerts: sl(),
      getVaultExpiryAlerts: sl(),
      sharedPreferences: sl(),
    ),
  );

  // UseCases
  sl.registerLazySingleton(() => GetNotifications(sl()));
  sl.registerLazySingleton(() => InsertNotification(sl()));
  sl.registerLazySingleton(() => MarkNotificationAsRead(sl()));
  sl.registerLazySingleton(() => MarkAllNotificationsAsRead(sl()));

  // Repositories
  sl.registerLazySingleton<NotificationRepository>(
    () => NotificationRepositoryImpl(remoteDataSource: sl()),
  );

  // Data sources
  sl.registerLazySingleton<NotificationRemoteDataSource>(
    () => NotificationRemoteDataSourceImpl(firestore: sl()),
  );

  //! Features - Company
  // State Management (Provider)
  sl.registerFactory(
    () => CompanyProvider(
      getCompaniesUseCase: sl(),
      getCompanyByIdUseCase: sl(),
      insertCompanyUseCase: sl(),
      updateCompanyUseCase: sl(),
      deleteCompanyUseCase: sl(),
    ),
  );

  // UseCases
  sl.registerLazySingleton(() => GetCompanies(sl()));
  sl.registerLazySingleton(() => GetCompanyById(sl()));
  sl.registerLazySingleton(() => InsertCompany(sl()));
  sl.registerLazySingleton(() => UpdateCompany(sl()));
  sl.registerLazySingleton(() => DeleteCompany(sl()));

  // Repositories
  sl.registerLazySingleton<CompanyRepository>(
    () => CompanyRepositoryImpl(remoteDataSource: sl()),
  );

  // Data sources
  sl.registerLazySingleton<CompanyRemoteDataSource>(
    () => CompanyRemoteDataSourceImpl(firestore: sl()),
  );

  //! Features - Customer
  // State Management (Provider)
  sl.registerFactory(
    () => CustomerProvider(
      getAllCustomersUseCase: sl(),
      getCustomersForCompanyUseCase: sl(),
      insertCustomerUseCase: sl(),
      updateCustomerUseCase: sl(),
      deleteCustomerUseCase: sl(),
    ),
  );

  // UseCases
  sl.registerLazySingleton(() => GetAllCustomersUseCase(sl()));
  sl.registerLazySingleton(() => GetCustomersForCompanyUseCase(sl()));
  sl.registerLazySingleton(() => InsertCustomerUseCase(sl()));
  sl.registerLazySingleton(() => UpdateCustomerUseCase(sl()));
  sl.registerLazySingleton(() => DeleteCustomerUseCase(sl()));

  // Repositories
  sl.registerLazySingleton<CustomerRepository>(
    () => CustomerRepositoryImpl(remoteDataSource: sl()),
  );

  // Data sources
  sl.registerLazySingleton<CustomerRemoteDataSource>(
    () => CustomerRemoteDataSourceImpl(firestore: sl()),
  );

  //! Features - Employee
  // State Management (Provider)
  sl.registerFactory(
    () => EmployeeProvider(
      getAllEmployeesUseCase: sl(),
      insertEmployeeUseCase: sl(),
      ensureEmployeeCodesUseCase: sl(),
      updateEmployeeUseCase: sl(),
      deleteEmployeeUseCase: sl(),
      uploadEmployeeImageUseCase: sl(),
      uploadDocumentAttachmentUseCase: sl(),
      getEmployeeSettingsUseCase: sl(),
      updateEmployeeSettingsUseCase: sl(),
      getEmployeeRolesUseCase: sl(),
      saveEmployeeRoleUseCase: sl(),
      deleteEmployeeRoleUseCase: sl(),
      getDocumentRenewalsUseCase: sl(),
    ),
  );

  // UseCases
  sl.registerLazySingleton(() => GetAllEmployeesUseCase(sl()));
  sl.registerLazySingleton(() => InsertEmployeeUseCase(sl()));
  sl.registerLazySingleton(() => EnsureEmployeeCodesUseCase(sl()));
  sl.registerLazySingleton(() => UpdateEmployeeUseCase(sl()));
  sl.registerLazySingleton(() => DeleteEmployeeUseCase(sl()));
  sl.registerLazySingleton(() => UploadEmployeeImageUseCase(sl()));
  sl.registerLazySingleton(() => UploadDocumentAttachmentUseCase(sl()));
  sl.registerLazySingleton(() => GetEmployeeExpiryAlertsUseCase(sl()));
  sl.registerLazySingleton(() => GetEmployeeSettingsUseCase(sl()));
  sl.registerLazySingleton(() => UpdateEmployeeSettingsUseCase(sl()));
  sl.registerLazySingleton(() => GetEmployeeRolesUseCase(sl()));
  sl.registerLazySingleton(() => SaveEmployeeRoleUseCase(sl()));
  sl.registerLazySingleton(() => DeleteEmployeeRoleUseCase(sl()));
  sl.registerLazySingleton(() => GetDocumentRenewalsUseCase(sl()));

  // Repositories
  sl.registerLazySingleton<EmployeeRepository>(
    () => EmployeeRepositoryImpl(remoteDataSource: sl()),
  );

  // Data sources
  sl.registerLazySingleton<EmployeeRemoteDataSource>(
    () => EmployeeRemoteDataSourceImpl(firestore: sl(), storage: sl()),
  );

  //! Features - Vehicle
  // State Management (Provider)
  sl.registerFactory(
    () => VehicleProvider(
      getAllVehiclesUseCase: sl(),
      insertVehicleUseCase: sl(),
      updateVehicleUseCase: sl(),
      deleteVehicleUseCase: sl(),
      uploadVehicleImageUseCase: sl(),
      uploadVehicleDocumentUseCase: sl(),
      getAllVehicleMakesUseCase: sl(),
      insertVehicleMakeUseCase: sl(),
      updateVehicleMakeUseCase: sl(),
      deleteVehicleMakeUseCase: sl(),
      getAllMaintenanceTypesUseCase: sl(),
      insertMaintenanceTypeUseCase: sl(),
      updateMaintenanceTypeUseCase: sl(),
      deleteMaintenanceTypeUseCase: sl(),
      getAllShopsUseCase: sl(),
      insertShopUseCase: sl(),
      updateShopUseCase: sl(),
      deleteShopUseCase: sl(),
      getVehicleSettingsUseCase: sl(),
      updateVehicleSettingsUseCase: sl(),
      extendVehicleMaintenanceUseCase: sl(),
      modifyVehicleUseCase: sl(),
    ),
  );

  // UseCases
  sl.registerLazySingleton(() => GetAllVehiclesUseCase(sl()));
  sl.registerLazySingleton(() => InsertVehicleUseCase(sl()));
  sl.registerLazySingleton(() => UpdateVehicleUseCase(sl()));
  sl.registerLazySingleton(() => ModifyVehicleUseCase(sl()));
  sl.registerLazySingleton(() => DeleteVehicleUseCase(sl()));
  sl.registerLazySingleton(() => UploadVehicleImageUseCase(sl()));
  sl.registerLazySingleton(() => UploadVehicleDocumentUseCase(sl()));
  sl.registerLazySingleton(() => ConnectionCheck(sl()));
  sl.registerLazySingleton(() => GetVehiclesNeedingOdometerUpdateUseCase());
  sl.registerLazySingleton(() => GetVehicleMaintenanceAlertsUseCase());
  sl.registerLazySingleton(() => GetVehicleFollowUpAlertsUseCase());
  sl.registerLazySingleton(() => ExtendVehicleMaintenanceUseCase(sl()));
  sl.registerLazySingleton(() => GetVehicleExpiryAlertsUseCase(sl(), sl()));
  sl.registerLazySingleton(() => GetVehicleSettingsUseCase(sl()));
  sl.registerLazySingleton(() => UpdateVehicleSettingsUseCase(sl()));
  sl.registerLazySingleton(() => GetAllVehicleMakesUseCase(sl()));
  sl.registerLazySingleton(() => InsertVehicleMakeUseCase(sl()));
  sl.registerLazySingleton(() => UpdateVehicleMakeUseCase(sl()));
  sl.registerLazySingleton(() => DeleteVehicleMakeUseCase(sl()));

  sl.registerLazySingleton(() => GetAllMaintenanceTypesUseCase(sl()));
  sl.registerLazySingleton(() => InsertMaintenanceTypeUseCase(sl()));
  sl.registerLazySingleton(() => UpdateMaintenanceTypeUseCase(sl()));
  sl.registerLazySingleton(() => DeleteMaintenanceTypeUseCase(sl()));

  sl.registerLazySingleton(() => GetAllShopsUseCase(sl()));
  sl.registerLazySingleton(() => InsertShopUseCase(sl()));
  sl.registerLazySingleton(() => UpdateShopUseCase(sl()));
  sl.registerLazySingleton(() => DeleteShopUseCase(sl()));

  // Repositories
  sl.registerLazySingleton<VehicleRepository>(
    () => VehicleRepositoryImpl(remoteDataSource: sl()),
  );

  // Data sources
  sl.registerLazySingleton<VehicleRemoteDataSource>(
    () => VehicleRemoteDataSourceImpl(firestore: sl(), storage: sl()),
  );

  //! Features - Vehicle / Odometer
  //
  // The odometer reading log. Every odometer value in the app is written
  // through RecordOdometerReadingUseCase so validation, attribution and the
  // audit trail cannot be bypassed.

  // Policy: all plausibility thresholds live in one tunable object.
  sl.registerLazySingleton<OdometerPolicy>(() => const OdometerPolicy());

  // State Management (Provider)
  sl.registerFactory(
    () => OdometerProvider(
      getReadingsUseCase: sl(),
      recordReadingUseCase: sl(),
      reviewReadingUseCase: sl(),
      getReviewQueueUseCase: sl(),
      getFleetDailyMedianUseCase: sl(),
      validator: sl(),
      repository: sl(),
      policy: sl(),
    ),
  );

  // UseCases
  sl.registerLazySingleton(
    () => ValidateOdometerReadingUseCase(policy: sl()),
  );
  sl.registerLazySingleton(
    () => RecordOdometerReadingUseCase(
      odometerRepository: sl(),
      vehicleRepository: sl(),
      validator: sl(),
      policy: sl(),
    ),
  );
  sl.registerLazySingleton(
    () => ReviewOdometerReadingUseCase(
      odometerRepository: sl(),
      vehicleRepository: sl(),
    ),
  );
  sl.registerLazySingleton(() => GetOdometerReviewQueueUseCase(policy: sl()));
  sl.registerLazySingleton(() => GetOdometerReadingsUseCase(sl()));
  sl.registerLazySingleton(() => GetFleetDailyMedianUseCase(sl()));

  // Repository
  sl.registerLazySingleton<OdometerRepository>(
    () => OdometerRepositoryImpl(remoteDataSource: sl()),
  );

  // Data source
  sl.registerLazySingleton<OdometerRemoteDataSource>(
    () => OdometerRemoteDataSourceImpl(firestore: sl(), storage: sl()),
  );

  //! Features - Invoice
  // State Management (Provider)
  sl.registerFactory(
    () => InvoiceProvider(
      insertInvoiceUseCase: sl(),
      getAllInvoicesUseCase: sl(),
      updateInvoiceUseCase: sl(),
      deleteInvoiceUseCase: sl(),
      generateInvoiceNumberUseCase: sl(),
    ),
  );

  // UseCases
  sl.registerLazySingleton(() => InsertInvoiceUseCase(sl()));
  sl.registerLazySingleton(() => GetAllInvoicesUseCase(sl()));
  sl.registerLazySingleton(() => UpdateInvoiceUseCase(sl()));
  sl.registerLazySingleton(() => DeleteInvoiceUseCase(sl()));
  sl.registerLazySingleton(() => GenerateInvoiceNumberUseCase(sl()));

  // Repositories
  sl.registerLazySingleton<InvoiceRepository>(
    () => InvoiceRepositoryImpl(remoteDataSource: sl()),
  );

  // Data sources
  sl.registerLazySingleton<InvoiceRemoteDataSource>(
    () => InvoiceRemoteDataSourceImpl(firestore: sl()),
  );

  //! Features - Analytics
  // State Management (Provider)
  sl.registerFactory(() => AnalyticsProvider(getAnalyticsUseCase: sl()));

  // UseCases
  sl.registerLazySingleton(() => GetAnalyticsUseCase(sl()));

  //! Features - Vault
  // State Management (Provider)
  sl.registerFactory(
    () => VaultProvider(
      getVaultDataUseCase: sl(),
      updateVaultDataUseCase: sl(),
      getVatFilingsUseCase: sl(),
      addVatFilingUseCase: sl(),
      updateVatFilingUseCase: sl(),
      deleteVatFilingUseCase: sl(),
      uploadVaultDocumentUseCase: sl(),
      verifyVaultPasswordUseCase: sl(),
    ),
  );

  // UseCases
  sl.registerLazySingleton(() => GetVaultDataUseCase(sl()));
  sl.registerLazySingleton(() => UpdateVaultDataUseCase(sl()));
  sl.registerLazySingleton(() => GetVatFilingsUseCase(sl()));
  sl.registerLazySingleton(() => AddVatFilingUseCase(sl()));
  sl.registerLazySingleton(() => UpdateVatFilingUseCase(sl()));
  sl.registerLazySingleton(() => DeleteVatFilingUseCase(sl()));
  sl.registerLazySingleton(() => UploadVaultDocumentUseCase(sl()));
  sl.registerLazySingleton(() => VerifyVaultPasswordUseCase(sl()));
  sl.registerLazySingleton(() => GetVaultExpiryAlertsUseCase(sl()));

  // Repositories
  sl.registerLazySingleton<VaultRepository>(
    () => VaultRepositoryImpl(remoteDataSource: sl()),
  );

  // Data sources
  sl.registerLazySingleton<VaultRemoteDataSource>(
    () => VaultRemoteDataSourceImpl(firestore: sl(), storage: sl()),
  );

  //! Features - Feedback
  // State Management (Provider)
  sl.registerFactory(
    () => FeedbackProvider(
      submitFeedbackUseCase: sl(),
      getLatestFeedbacksUseCase: sl(),
    ),
  );

  // UseCases
  sl.registerLazySingleton(() => SubmitFeedbackUseCase(sl()));
  sl.registerLazySingleton(() => GetLatestFeedbacksUseCase(sl()));

  // Repositories
  sl.registerLazySingleton<FeedbackRepository>(
    () => FeedbackRepositoryImpl(remoteDataSource: sl()),
  );

  // Data sources
  sl.registerLazySingleton<FeedbackRemoteDataSource>(
    () => FeedbackRemoteDataSourceImpl(firestore: sl()),
  );

  //! Features - Driver Evaluation
  // State Management (Provider)
  sl.registerFactory(
    () => AdminEvaluationProvider(
      generateLinkUseCase: sl(),
      getPendingEvaluationsUseCase: sl(),
      submitAdminScoreUseCase: sl(),
      deleteEvaluationUseCase: sl(),
    ),
  );
  sl.registerFactory(
    () => DriverFormProvider(
      getEvaluationByIdUseCase: sl(),
      submitDriverFormUseCase: sl(),
    ),
  );

  // UseCases
  sl.registerLazySingleton(() => GenerateEvaluationLinkUseCase(sl()));
  sl.registerLazySingleton(() => GetPendingEvaluationsUseCase(sl()));
  sl.registerLazySingleton(() => SubmitAdminScoreUseCase(sl()));
  sl.registerLazySingleton(() => SubmitDriverFormUseCase(sl()));
  sl.registerLazySingleton(() => GetEvaluationByIdUseCase(sl()));
  sl.registerLazySingleton(() => DeleteEvaluationUseCase(sl()));

  // Repositories
  sl.registerLazySingleton<EvaluationRepository>(
    () => EvaluationRepositoryImpl(remoteDataSource: sl()),
  );

  // Data sources
  sl.registerLazySingleton<EvaluationRemoteDataSource>(
    () => EvaluationRemoteDataSourceImpl(firestore: sl()),
  );

  //! Features - Finance
  // State Management (Provider)
  sl.registerFactory(
    () => FinanceProvider(
      getAllExpensesUseCase: sl(),
      getExpensesByDateRangeUseCase: sl(),
      getExpensesByAccountUseCase: sl(),
      insertExpenseUseCase: sl(),
      updateExpenseUseCase: sl(),
      deleteExpenseUseCase: sl(),
      approveExpenseUseCase: sl(),
      rejectExpenseUseCase: sl(),
      voidExpenseUseCase: sl(),
      generateReferenceNumberUseCase: sl(),
      uploadReceiptUseCase: sl(),
      getExpenseCategoriesUseCase: sl(),
      insertExpenseCategoryUseCase: sl(),
      updateExpenseCategoryUseCase: sl(),
      deleteExpenseCategoryUseCase: sl(),
      financeRepository: sl(),
    ),
  );
  sl.registerFactory(
    () => FundAccountProvider(
      getAllFundAccountsUseCase: sl(),
      insertFundAccountUseCase: sl(),
      updateFundAccountUseCase: sl(),
      reorderFundAccountsUseCase: sl(),
      deleteFundAccountUseCase: sl(),
      getTransactionsUseCase: sl(),
      getTransactionByIdUseCase: sl(),
      insertTransactionUseCase: sl(),
      postFundMovementUseCase: sl(),
      transferFundsUseCase: sl(),
      generateAccountCodeUseCase: sl(),
      getFundAccountTypesUseCase: sl(),
      insertFundAccountTypeUseCase: sl(),
      updateFundAccountTypeUseCase: sl(),
      deleteFundAccountTypeUseCase: sl(),
    ),
  );
  sl.registerFactory(
    () => PettyCashProvider(
      getPettyCashSessionsUseCase: sl(),
      getOpenSessionUseCase: sl(),
      openPettyCashSessionUseCase: sl(),
      closePettyCashSessionUseCase: sl(),
      verifyPettyCashSessionUseCase: sl(),
      uploadClosingSheetUseCase: sl(),
      getSessionExpensesUseCase: sl(),
      transferBucketUseCase: sl(),
      financeRepository: sl(),
    ),
  );
  sl.registerFactory(
    () => FinanceReportProvider(
      getAllTransactionsUseCase: sl(),
      getAllExpensesUseCase: sl(),
    ),
  );
  sl.registerFactory(
    () => CashAdvanceProvider(
      getCashAdvancesUseCase: sl(),
      issueCashAdvanceUseCase: sl(),
      settleCashAdvanceUseCase: sl(),
      workflowUseCase: sl(),
    ),
  );
  sl.registerFactory(
    () => SalaryProvider(
      getSalaryStructuresUseCase: sl(),
      saveSalaryStructureUseCase: sl(),
      deleteSalaryStructureUseCase: sl(),
      getSalaryPaymentsUseCase: sl(),
      generateSalaryRunUseCase: sl(),
      saveSalaryPaymentUseCase: sl(),
      finalizeSalaryPaymentUseCase: sl(),
      reopenSalaryPaymentUseCase: sl(),
      paySalaryUseCase: sl(),
      deleteSalaryPaymentUseCase: sl(),
      voidSalaryPaymentUseCase: sl(),
    ),
  );

  // UseCases - Expenses
  sl.registerLazySingleton(() => GetAllExpensesUseCase(sl()));
  sl.registerLazySingleton(() => GetExpensesByDateRangeUseCase(sl()));
  sl.registerLazySingleton(() => GetExpensesByAccountUseCase(sl()));
  sl.registerLazySingleton(() => InsertExpenseUseCase(sl()));
  sl.registerLazySingleton(() => UpdateExpenseUseCase(sl()));
  sl.registerLazySingleton(() => DeleteExpenseUseCase(sl()));
  sl.registerLazySingleton(() => ApproveExpenseUseCase(sl()));
  sl.registerLazySingleton(() => RejectExpenseUseCase(sl()));
  sl.registerLazySingleton(() => VoidExpenseUseCase(sl()));
  sl.registerLazySingleton(() => GenerateReferenceNumberUseCase(sl()));
  sl.registerLazySingleton(() => UploadReceiptUseCase(sl()));

  // UseCases - Fund Accounts
  sl.registerLazySingleton(() => GenerateAccountCodeUseCase());
  sl.registerLazySingleton(() => GetAllFundAccountsUseCase(sl()));
  sl.registerLazySingleton(() => InsertFundAccountUseCase(sl()));
  sl.registerLazySingleton(() => UpdateFundAccountUseCase(sl()));
  sl.registerLazySingleton(() => ReorderFundAccountsUseCase(sl()));
  sl.registerLazySingleton(() => DeleteFundAccountUseCase(sl()));
  sl.registerLazySingleton(() => GetTransactionsUseCase(sl()));
  sl.registerLazySingleton(() => GetAllTransactionsUseCase(sl()));
  sl.registerLazySingleton(() => GetTransactionByIdUseCase(sl()));
  sl.registerLazySingleton(() => InsertTransactionUseCase(sl()));
  sl.registerLazySingleton(() => PostFundMovementUseCase(sl()));
  sl.registerLazySingleton(() => TransferFundsUseCase(sl()));
  sl.registerLazySingleton(() => GetCashAdvancesUseCase(sl()));
  sl.registerLazySingleton(() => IssueCashAdvanceUseCase(sl()));
  sl.registerLazySingleton(() => SettleCashAdvanceUseCase(sl()));
  sl.registerLazySingleton(() => CashAdvanceWorkflowUseCase(sl()));

  // UseCases - Salaries
  sl.registerLazySingleton(() => GetSalaryStructuresUseCase(sl()));
  sl.registerLazySingleton(() => SaveSalaryStructureUseCase(sl()));
  sl.registerLazySingleton(() => DeleteSalaryStructureUseCase(sl()));
  sl.registerLazySingleton(() => GetSalaryPaymentsUseCase(sl()));
  sl.registerLazySingleton(() => GenerateSalaryRunUseCase(sl()));
  sl.registerLazySingleton(() => SaveSalaryPaymentUseCase(sl()));
  sl.registerLazySingleton(() => FinalizeSalaryPaymentUseCase(sl()));
  sl.registerLazySingleton(() => ReopenSalaryPaymentUseCase(sl()));
  sl.registerLazySingleton(() => PaySalaryUseCase(sl()));
  sl.registerLazySingleton(() => DeleteSalaryPaymentUseCase(sl()));
  sl.registerLazySingleton(() => VoidSalaryPaymentUseCase(sl()));
  sl.registerLazySingleton(() => GetFinancePolicyUseCase(sl()));
  sl.registerLazySingleton(() => SaveFinancePolicyUseCase(sl()));
  sl.registerLazySingleton(() => GetLedgerDayTotalsUseCase(sl()));

  // UseCases - Petty Cash
  sl.registerLazySingleton(() => GetPettyCashSessionsUseCase(sl()));
  sl.registerLazySingleton(() => GetOpenSessionUseCase(sl()));
  sl.registerLazySingleton(() => OpenPettyCashSessionUseCase(sl()));
  sl.registerLazySingleton(() => ClosePettyCashSessionUseCase(sl()));
  sl.registerLazySingleton(() => VerifyPettyCashSessionUseCase(sl()));
  sl.registerLazySingleton(() => UploadClosingSheetUseCase(sl()));
  sl.registerLazySingleton(() => GetSessionExpensesUseCase(sl()));
  sl.registerLazySingleton(() => TransferBucketUseCase(sl()));

  // UseCases - Expense Categories
  sl.registerLazySingleton(() => GetExpenseCategoriesUseCase(sl()));
  sl.registerLazySingleton(() => InsertExpenseCategoryUseCase(sl()));
  sl.registerLazySingleton(() => UpdateExpenseCategoryUseCase(sl()));
  sl.registerLazySingleton(() => DeleteExpenseCategoryUseCase(sl()));

  // UseCases - Fund Account Types
  sl.registerLazySingleton(() => GetFundAccountTypesUseCase(sl()));
  sl.registerLazySingleton(() => InsertFundAccountTypeUseCase(sl()));
  sl.registerLazySingleton(() => UpdateFundAccountTypeUseCase(sl()));
  sl.registerLazySingleton(() => DeleteFundAccountTypeUseCase(sl()));

  // Repositories
  sl.registerLazySingleton<FinanceRepository>(
    () => FinanceRepositoryImpl(remoteDataSource: sl()),
  );

  // Data sources
  // Every finance write is announced on the change feed, so finance screens
  // open on other devices reload what changed.
  sl.registerLazySingleton<FinanceChangeFeed>(
    () => FirestoreFinanceChangeFeed(sl()),
  );
  sl.registerLazySingleton<FinanceRemoteDataSource>(
    () => LiveSyncFinanceDataSource(
      inner: FinanceRemoteDataSourceImpl(firestore: sl(), storage: sl()),
      feed: sl(),
    ),
  );

  //! Features - User Management
  // State Management (Provider)
  sl.registerFactory(
    () => UserManagementProvider(
      getAllUsers: sl(),
      createUser: sl(),
      updateUser: sl(),
      toggleUserStatus: sl(),
      changeUserPassword: sl(),
      changeUserLoginEmail: sl(),
      getAllRoles: sl(),
      createRole: sl(),
      updateRole: sl(),
      deleteRole: sl(),
      seedDefaultRoles: sl(),
    ),
  );

  // UseCases
  sl.registerLazySingleton(() => GetAllUsers(sl()));
  sl.registerLazySingleton(() => CreateUser(sl()));
  sl.registerLazySingleton(() => UpdateUser(sl()));
  sl.registerLazySingleton(() => ToggleUserStatus(sl()));
  sl.registerLazySingleton(() => ChangeUserPassword(sl()));
  sl.registerLazySingleton(() => ChangeUserLoginEmail(sl()));
  sl.registerLazySingleton(() => GetAllRoles(sl()));
  sl.registerLazySingleton(() => CreateRole(sl()));
  sl.registerLazySingleton(() => UpdateRole(sl()));
  sl.registerLazySingleton(() => DeleteRole(sl()));
  sl.registerLazySingleton(() => SeedDefaultRoles(sl()));

  // Repositories
  sl.registerLazySingleton<UserManagementRepository>(
    () => UserManagementRepositoryImpl(remoteDataSource: sl()),
  );

  // Data sources
  sl.registerLazySingleton<UserManagementRemoteDataSource>(
    () => UserManagementRemoteDataSourceImpl(auth: sl(), firestore: sl()),
  );

  //! Core
  // e.g. NetworkInfo

  //! External
  final auth = FirebaseAuth.instance;
  final firestore = FirebaseFirestore.instance;
  final storage = FirebaseStorage.instance;
  final sharedPreferences = await SharedPreferences.getInstance();

  sl.registerLazySingleton(() => auth);
  sl.registerLazySingleton(() => firestore);
  sl.registerLazySingleton(() => storage);
  sl.registerLazySingleton(() => sharedPreferences);
  sl.registerLazySingleton(() => http.Client());
  sl.registerLazySingleton(() => DevDatabaseSyncService(client: sl()));
}
