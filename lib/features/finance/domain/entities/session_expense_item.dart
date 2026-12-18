import 'package:equatable/equatable.dart';
import 'expense_entity.dart';
import 'fund_transaction_entity.dart';

/// Which way a register movement moved money.
enum SessionMoneyDirection {
  moneyIn,
  moneyOut,

  /// Moved between Cash and STC Pay; the account total did not change.
  internal,
}

/// Represents a single money movement (an expense or ledger outflow, a
/// deposit or other money in, or a Cash↔STC rebalance) that occurred
/// during a specific daily petty cash session.
class SessionExpenseItem extends Equatable {
  final String id;
  final String? transactionId;
  final String? expenseId;
  final String referenceNumber;
  final String title;
  final String category;
  final String expenseType;
  final double amount;
  final FundBucket bucket;
  final DateTime date;
  final String performedBy;
  final String? notes;
  final List<String> receiptUrls;
  final String status;
  final String? vehicleName;
  final String? employeeName;
  final ExpenseEntity? originalExpense;
  final FundTransactionEntity? originalTransaction;
  final SessionMoneyDirection direction;

  /// For a Cash↔STC rebalance: where the money went.
  final FundBucket? toBucket;

  /// The receipt date of an expense dated on an earlier day than the day its
  /// money left (an old receipt paid from this register), else null.
  DateTime? get earlierReceiptDate {
    final d = originalExpense?.date;
    if (d == null) return null;
    final receiptDay = DateTime(d.year, d.month, d.day);
    final paidDay = DateTime(date.year, date.month, date.day);
    return receiptDay.isBefore(paidDay) ? receiptDay : null;
  }

  bool get isMoneyIn => direction == SessionMoneyDirection.moneyIn;
  bool get isMoneyOut => direction == SessionMoneyDirection.moneyOut;

  const SessionExpenseItem({
    required this.id,
    this.transactionId,
    this.expenseId,
    required this.referenceNumber,
    required this.title,
    required this.category,
    required this.expenseType,
    required this.amount,
    required this.bucket,
    required this.date,
    required this.performedBy,
    this.notes,
    this.receiptUrls = const [],
    this.status = 'Paid',
    this.vehicleName,
    this.employeeName,
    this.originalExpense,
    this.originalTransaction,
    this.direction = SessionMoneyDirection.moneyOut,
    this.toBucket,
  });

  @override
  List<Object?> get props => [
        id,
        transactionId,
        expenseId,
        referenceNumber,
        title,
        category,
        expenseType,
        amount,
        bucket,
        date,
        performedBy,
        notes,
        receiptUrls,
        status,
        vehicleName,
        employeeName,
        direction,
        toBucket,
      ];
}
