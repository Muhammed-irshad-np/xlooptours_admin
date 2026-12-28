import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:xloop_invoice/features/auth/domain/entities/user_entity.dart';
import 'package:xloop_invoice/features/auth/presentation/providers/auth_provider.dart';
import 'package:xloop_invoice/features/company/domain/entities/company_entity.dart';
import 'package:xloop_invoice/features/company/presentation/providers/company_provider.dart';
import 'package:xloop_invoice/features/customer/domain/entities/customer_entity.dart';
import 'package:xloop_invoice/features/customer/domain/repositories/customer_repository.dart';
import 'package:xloop_invoice/features/customer/domain/usecases/delete_customer_usecase.dart';
import 'package:xloop_invoice/features/customer/domain/usecases/get_all_customers_usecase.dart';
import 'package:xloop_invoice/features/customer/domain/usecases/get_customers_for_company_usecase.dart';
import 'package:xloop_invoice/features/customer/domain/usecases/insert_customer_usecase.dart';
import 'package:xloop_invoice/features/customer/domain/usecases/update_customer_usecase.dart';
import 'package:xloop_invoice/features/customer/presentation/providers/customer_provider.dart';
import 'package:xloop_invoice/features/notifications/domain/entities/notification_entity.dart';
import 'package:xloop_invoice/features/notifications/presentation/providers/notification_provider.dart';
import 'package:xloop_invoice/screens/customer_form_screen.dart';

/// The form asks for the company list as soon as it opens. This customer has
/// no company, so an empty list is enough.
class _Companies extends ChangeNotifier implements CompanyProvider {
  @override
  List<CompanyEntity> get companies => const [];

  @override
  Future<void> loadCompanies() async {}

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

class _Customers implements CustomerRepository {
  CustomerEntity? saved;

  @override
  Future<void> updateCustomer(CustomerEntity customer) async =>
      saved = customer;

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

class _Auth extends ChangeNotifier implements AuthProvider {
  @override
  UserEntity? get user => null;

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

class _Notifications extends ChangeNotifier implements NotificationProvider {
  @override
  Future<bool> insertNotification(NotificationEntity notification) async =>
      true;

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

void main() {
  for (final status in ['INACTIVE', 'ACTIVE']) {
    testWidgets('editing an $status customer keeps it $status', (tester) async {
      tester.view.physicalSize = const Size(1400, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final customers = _Customers();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>(create: (_) => _Auth()),
            ChangeNotifierProvider<NotificationProvider>(
              create: (_) => _Notifications(),
            ),
            ChangeNotifierProvider<CompanyProvider>(
              create: (_) => _Companies(),
            ),
            ChangeNotifierProvider(
              create: (_) => CustomerProvider(
                getAllCustomersUseCase: GetAllCustomersUseCase(customers),
                getCustomersForCompanyUseCase: GetCustomersForCompanyUseCase(
                  customers,
                ),
                insertCustomerUseCase: InsertCustomerUseCase(customers),
                updateCustomerUseCase: UpdateCustomerUseCase(customers),
                deleteCustomerUseCase: DeleteCustomerUseCase(customers),
              ),
            ),
          ],
          child: ScreenUtilInit(
            designSize: const Size(1400, 2400),
            child: MaterialApp(
              home: CustomerFormScreen(
                customer: CustomerEntity(
                  id: 't1',
                  name: 'Sara Ali',
                  phone: '+966 500000000',
                  email: 'sara@example.com',
                  status: status,
                  createdAt: DateTime(2026),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final save = find.text('Save Customer');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm & Save'));
      await tester.pumpAndSettle();

      expect(customers.saved?.status, status);
      expect(customers.saved?.email, 'sara@example.com');
    });
  }
}
