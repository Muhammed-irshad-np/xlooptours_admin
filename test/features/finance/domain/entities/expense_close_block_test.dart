import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/features/finance/domain/entities/expense_entity.dart';

/// Rule: a petty cash register closes only once every wallet expense on its
/// account is cleared (paid or rejected).
ExpenseEntity _expense(ExpenseStatus status, {bool isNonWallet = false}) {
  return ExpenseEntity(
    id: 'e-1',
    referenceNumber: '#1001',
    date: DateTime(2026, 12, 1),
    createdAt: DateTime(2026, 12, 1),
    submittedBy: 'Coordinator',
    submittedByRole: 'ADMIN',
    expenseCategory: 'OFFICE',
    expenseType: 'Stationery',
    amount: 50,
    currency: 'SAR',
    fundAccountId: 'acc-1',
    status: status,
    isNonWallet: isNonWallet,
  );
}

void main() {
  group('Expense blocks petty cash close', () {
    for (final s in [
      ExpenseStatus.draft,
      ExpenseStatus.pending,
      ExpenseStatus.approved,
    ]) {
      test('${s.name} blocks the close', () {
        expect(_expense(s).blocksPettyCashClose, isTrue);
      });
    }

    for (final s in [
      ExpenseStatus.paid,
      ExpenseStatus.rejected,
      ExpenseStatus.voided,
      ExpenseStatus.closed,
    ]) {
      test('${s.name} does not block the close', () {
        expect(_expense(s).blocksPettyCashClose, isFalse);
      });
    }

    test('a non-wallet expense never blocks, whatever its status', () {
      expect(
        _expense(ExpenseStatus.pending, isNonWallet: true).blocksPettyCashClose,
        isFalse,
      );
    });
  });
}
