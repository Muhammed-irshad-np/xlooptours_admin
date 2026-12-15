import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import '../entities/cash_advance_entity.dart';
import '../entities/expense_entity.dart';
import '../entities/expense_category_entity.dart';
import '../entities/finance_policy_entity.dart';
import '../entities/fund_account_entity.dart';
import '../entities/fund_account_type_entity.dart';
import '../entities/fund_transaction_entity.dart';
import '../entities/ledger_day_totals.dart';
import '../entities/petty_cash_session_entity.dart';
import '../entities/petty_cash_close_request.dart';
import '../entities/post_fund_request.dart';
import '../entities/salary_entity.dart';
import '../entities/session_expense_item.dart';

abstract class FinanceRepository {
  Future<List<ExpenseEntity>> getAllExpenses();

  /// Paginated fetch. Returns a tuple of [expenses, lastDocCursor].
  /// Pass the cursor from the previous call to get the next page.
  /// Returns an empty list when no more pages are available.
  Future<(List<ExpenseEntity>, DocumentSnapshot?)> getExpensesPage({
    DocumentSnapshot? cursor,
    int pageSize = 150,
  });

  /// Expenses committed but not yet posted to a wallet (pending / approved).
  /// Drives the projected ("if everything is approved") balance.
  Future<List<ExpenseEntity>> getOutstandingExpenses();

  Future<List<ExpenseEntity>> getExpensesByDateRange(
    DateTime start,
    DateTime end,
  );
  Future<List<ExpenseEntity>> getExpensesByAccount(String fundAccountId);
  Future<void> insertExpense(ExpenseEntity expense);
  Future<void> updateExpense(ExpenseEntity expense);
  Future<void> deleteExpense(String id);
  Future<String> generateReferenceNumber();
  Future<String> uploadReceipt(XFile file, String expenseId);

  Future<ExpenseEntity> approveAndPostExpense({
    required String expenseId,
    required String actorName,
    required String actorUserId,
    required String actorRole,
    bool allowSelfApprove = false,
  });

  Future<ExpenseEntity> rejectExpense({
    required String expenseId,
    required String actorName,
    required String actorUserId,
    required String reason,
  });

  Future<ExpenseEntity> voidPaidExpense({
    required String expenseId,
    required String actorName,
    required String actorUserId,
    required String reason,
  });

  Future<List<FundAccountEntity>> getAllFundAccounts();
  Future<void> insertFundAccount(FundAccountEntity account);
  Future<void> updateFundAccount(FundAccountEntity account);
  Future<void> updateFundAccountOrder(List<String> orderedIds);
  Future<void> deleteFundAccount(String id);

  Future<FundTransactionEntity?> getTransactionById(String id);
  Future<List<FundTransactionEntity>> getTransactionsForAccount(
    String accountId,
  );
  /// Every ledger row across all fund accounts, newest first.
  Future<List<FundTransactionEntity>> getAllTransactions();
  Future<FundTransactionEntity> postFundMovement(PostFundRequest request);
  Future<void> transferBetweenAccounts({
    required String fromAccountId,
    required String toAccountId,
    required double amountMajor,
    required String currency,
    required String description,
    required String performedBy,
    required String performedByUserId,
    FundBucket fromBucket = FundBucket.total,
    FundBucket toBucket = FundBucket.total,
  });

  /// Rebalances money between Cash and STC Pay buckets within the same
  /// fund account. The total account balance remains unchanged.
  Future<void> transferBucket({
    required String fundAccountId,
    required double amountMajor,
    required FundBucket fromBucket,
    required FundBucket toBucket,
    required String performedBy,
    required String? performedByUserId,
  });

  Future<List<PettyCashSessionEntity>> getPettyCashSessions(String accountId);
  Future<PettyCashSessionEntity?> getOpenSession(String accountId);
  Future<void> openPettyCashSession(PettyCashSessionEntity session);
  Future<PettyCashSessionEntity> closePettyCashSession(
      PettyCashCloseRequest request);
  /// Returns today's register when verifying opened it (see
  /// FinanceRemoteDataSource.verifyPettyCashSession), otherwise null.
  Future<PettyCashSessionEntity?> verifyPettyCashSession({
    required String sessionId,
    required String verifiedBy,
    required String? verifiedByUserId,
    String? resolutionNotes,
    PettyCashResolution? resolution,
  });
  Future<FundAccountEntity> getFundAccountById(String accountId);
  Future<String> uploadClosingSheet(XFile file, String sessionId);
  Future<List<SessionExpenseItem>> getSessionMovements(PettyCashSessionEntity session);
  Future<LedgerDayTotals> getLedgerDayTotals(String accountId, DateTime day, {DateTime? sessionOpenedAt});
  Future<bool> isDayLocked(String fundAccountId, DateTime day);

  Future<List<CashAdvanceEntity>> getCashAdvances({String? fundAccountId});
  Future<CashAdvanceEntity> issueCashAdvance(CashAdvanceEntity advance);
  /// Closes [settleAmountMajor] of the advance as cash handed back (or
  /// otherwise recovered), plus each of [spentExpenses] as a tracking-only
  /// expense of what the employee spent it on. With [returnToFund], the
  /// returned cash is deposited into [returnToAccountId], or the account the
  /// advance was paid from when that is null. On a petty cash account
  /// [returnPaymentMethod] ('cash' or 'stcPay') says which bucket it goes into.
  Future<CashAdvanceEntity> settleCashAdvance({
    required String advanceId,
    required double settleAmountMajor,
    required String actorName,
    required String actorUserId,
    required bool returnToFund,
    String? returnToAccountId,
    String? returnPaymentMethod,
    List<ExpenseEntity> spentExpenses = const [],
  });

  // Approval workflow: request → approve → issue. Money moves only when an
  // approved advance is issued. Write-offs need an Admin to approve.

  Future<CashAdvanceEntity> requestCashAdvance(CashAdvanceEntity advance);
  Future<CashAdvanceEntity> approveCashAdvance({
    required String advanceId,
    required String actorName,
    required String actorUserId,
    String? actorEmployeeId,
    bool actorIsAdmin = false,
  });
  Future<CashAdvanceEntity> rejectCashAdvance({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  });
  Future<CashAdvanceEntity> cancelCashAdvance({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  });
  Future<CashAdvanceEntity> issueApprovedCashAdvance({
    required String advanceId,
    required String fundAccountId,
    String? paymentMethod,
    required DateTime issuedAt,
    required String actorName,
    required String actorUserId,
    String? actorEmployeeId,
  });
  Future<CashAdvanceEntity> requestAdvanceWriteOff({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  });
  Future<CashAdvanceEntity> approveAdvanceWriteOff({
    required String advanceId,
    required String actorName,
    required String actorUserId,
  });
  Future<CashAdvanceEntity> rejectAdvanceWriteOff({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  });

  Future<List<SalaryStructureEntity>> getSalaryStructures();
  Future<SalaryStructureEntity> saveSalaryStructure(
    SalaryStructureEntity structure,
  );
  Future<void> deleteSalaryStructure(String employeeId);

  Future<List<SalaryPaymentEntity>> getSalaryPayments({String? period});

  /// Creates a pending salary row for every active salary structure that has
  /// no row for [period] yet. Safe to rerun.
  Future<List<SalaryPaymentEntity>> generateSalaryRun({
    required String period,
    required String actorName,
    String? actorUserId,
  });

  Future<SalaryPaymentEntity> saveSalaryPayment(SalaryPaymentEntity payment);

  /// Locks the amounts and fund account of [payment] so it can be paid.
  Future<SalaryPaymentEntity> finalizeSalaryPayment({
    required SalaryPaymentEntity payment,
    required String actorName,
    String? actorUserId,
  });

  /// Sends a finalized, unpaid salary back to pending for changes.
  Future<SalaryPaymentEntity> reopenSalaryPayment({
    required String paymentId,
    required String actorName,
    String? actorUserId,
  });

  /// Pays the net salary, applying the same wallet rules as an expense
  /// payment, recovering [advanceRecoveries] (advanceId → amount) against the
  /// employee's cash advances, and mirroring the payment into `expenses`.
  Future<SalaryPaymentEntity> paySalary({
    required String paymentId,
    required String fundAccountId,
    required String actorName,
    String? actorUserId,
    String paymentMethod = 'cash',
    Map<String, double> advanceRecoveries = const {},
  });

  Future<void> deleteSalaryPayment(String paymentId);

  Future<SalaryPaymentEntity> voidSalaryPayment({
    required String paymentId,
    required String reason,
    required String actorName,
    String? actorUserId,
  });

  Future<FinancePolicyEntity> getFinancePolicy();
  Future<void> saveFinancePolicy(FinancePolicyEntity policy);

  Future<List<ExpenseCategoryEntity>> getExpenseCategories();
  Future<void> insertExpenseCategory(ExpenseCategoryEntity category);
  Future<void> updateExpenseCategory(ExpenseCategoryEntity category);
  Future<void> deleteExpenseCategory(String id);

  /// How many expenses are filed under [category] (and [type] when given).
  Future<int> countExpensesUsing({required String category, String? type});

  Future<List<FundAccountTypeEntity>> getFundAccountTypes();
  Future<void> insertFundAccountType(FundAccountTypeEntity type);
  Future<void> updateFundAccountType(FundAccountTypeEntity type);
  Future<void> deleteFundAccountType(String id);

  /// Development-only tool: wipes test data across all finance collections.
  Future<void> resetFinanceModuleData();
}
