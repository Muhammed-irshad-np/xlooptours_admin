import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:xloop_invoice/features/employee/domain/entities/document_renewal_entity.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_entity.dart';
import 'package:xloop_invoice/features/employee/presentation/providers/employee_provider.dart';
import 'package:xloop_invoice/screens/document_renewal_history_screen.dart';
import 'package:xloop_invoice/widgets/document_renewal_history_section.dart';

/// Loads the renewals without telling its listeners.
class _Employees extends ChangeNotifier implements EmployeeProvider {
  List<DocumentRenewalEntity>? _loaded;

  @override
  List<DocumentRenewalEntity>? renewalsFor(String employeeId) => _loaded;

  @override
  Future<void> fetchDocumentRenewals(String employeeId) async {
    await Future<void>.delayed(const Duration(seconds: 1));
    _loaded = const [];
  }

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

void main() {
  final employee = EmployeeEntity.empty().copyWith(id: 'e1');
  for (final (name, page) in [
    ('details', Scaffold(body: DocumentRenewalHistorySection(employee: employee))),
    ('all renewals', DocumentRenewalHistoryScreen(employee: employee)),
  ]) {
    testWidgets('the spinner ends when loading does: $name', (tester) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<EmployeeProvider>(
          create: (_) => _Employees(),
          child: ScreenUtilInit(
            designSize: const Size(800, 600),
            child: MaterialApp(home: page),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });
  }
}
