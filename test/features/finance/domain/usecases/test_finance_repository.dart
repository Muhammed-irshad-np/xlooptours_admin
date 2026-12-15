// ignore_for_file: avoid_returning_null_for_void
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:xloop_invoice/features/finance/domain/entities/cash_advance_entity.dart';
import 'package:xloop_invoice/features/finance/domain/entities/expense_entity.dart';
import 'package:xloop_invoice/features/finance/domain/entities/expense_category_entity.dart';
import 'package:xloop_invoice/features/finance/domain/entities/finance_policy_entity.dart';
import 'package:xloop_invoice/features/finance/domain/entities/fund_account_entity.dart';
import 'package:xloop_invoice/features/finance/domain/entities/fund_account_type_entity.dart';
import 'package:xloop_invoice/features/finance/domain/entities/fund_transaction_entity.dart';
import 'package:xloop_invoice/features/finance/domain/entities/ledger_day_totals.dart';
import 'package:xloop_invoice/features/finance/domain/entities/petty_cash_session_entity.dart';
import 'package:xloop_invoice/features/finance/domain/entities/petty_cash_close_request.dart';
import 'package:xloop_invoice/features/finance/domain/entities/post_fund_request.dart';
import 'package:xloop_invoice/features/finance/domain/entities/salary_entity.dart';
import 'package:xloop_invoice/features/finance/domain/entities/session_expense_item.dart';
import 'package:xloop_invoice/features/finance/domain/repositories/finance_repository.dart';

/// Configurable fake repository for unit tests. Set the result/error
/// fields before calling the use case under test.
class FakeFinanceRepository implements FinanceRepository {
  // --- Expense approval ---
  ExpenseEntity? approveResult;
  Object? approveError;

  // --- Void expense ---
  ExpenseEntity? voidResult;
  Object? voidError;

  // --- Open petty cash session ---
  Object? openSessionError;

  // --- Close petty cash session ---
  PettyCashSessionEntity? closeResult;
  Object? closeSessionError;
  PettyCashCloseRequest? lastCloseRequest;

  // --- Verify petty cash session ---
  Object? verifySessionError;
  PettyCashResolution? lastResolution;

  // --- Fund movement ---
  FundTransactionEntity? fundMovementResult;
  Object? fundMovementError;

  // --- Transfer ---
  Object? transferError;

  // --- Session Expenses ---
  List<SessionExpenseItem> sessionExpensesResult = [];
  Object? sessionExpensesError;

  @override
  Future<ExpenseEntity> approveAndPostExpense({
    required String expenseId,
    required String actorName,
    required String actorUserId,
    required String actorRole,
    bool allowSelfApprove = false,
  }) async {
    if (approveError != null) throw approveError!;
    return approveResult!;
  }

  @override
  Future<ExpenseEntity> voidPaidExpense({
    required String expenseId,
    required String actorName,
    required String actorUserId,
    required String reason,
  }) async {
    if (voidError != null) throw voidError!;
    return voidResult!;
  }

  @override
  Future<void> openPettyCashSession(PettyCashSessionEntity session) async {
    if (openSessionError != null) throw openSessionError!;
  }

  @override
  Future<PettyCashSessionEntity> closePettyCashSession(
    PettyCashCloseRequest request,
  ) async {
    lastCloseRequest = request;
    if (closeSessionError != null) throw closeSessionError!;
    return closeResult!;
  }

  @override
  Future<FundAccountEntity> getFundAccountById(String accountId) async =>
      throw UnimplementedError();

  @override
  Future<PettyCashSessionEntity?> verifyPettyCashSession({
    required String sessionId,
    required String verifiedBy,
    required String? verifiedByUserId,
    String? resolutionNotes,
    PettyCashResolution? resolution,
  }) async {
    lastResolution = resolution;
    if (verifySessionError != null) throw verifySessionError!;
    return null;
  }

  @override
  Future<FundTransactionEntity> postFundMovement(
    PostFundRequest request,
  ) async {
    if (fundMovementError != null) throw fundMovementError!;
    return fundMovementResult!;
  }

  @override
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
  }) async {
    if (transferError != null) throw transferError!;
  }

  @override
  Future<void> transferBucket({
    required String fundAccountId,
    required double amountMajor,
    required FundBucket fromBucket,
    required FundBucket toBucket,
    required String performedBy,
    required String? performedByUserId,
  }) async {
    if (transferError != null) throw transferError!;
  }

  // ── Stubs for remaining interface methods ──────────────────────────────────

  @override
  Future<List<ExpenseEntity>> getAllExpenses() async => [];

  @override
  Future<(List<ExpenseEntity>, DocumentSnapshot?)> getExpensesPage({
    DocumentSnapshot? cursor,
    int pageSize = 150,
  }) async => (<ExpenseEntity>[], null);

  @override
  Future<List<ExpenseEntity>> getOutstandingExpenses() async => [];

  @override
  Future<List<ExpenseEntity>> getExpensesByDateRange(
    DateTime start,
    DateTime end,
  ) async => [];

  @override
  Future<List<ExpenseEntity>> getExpensesByAccount(
    String fundAccountId,
  ) async => [];

  @override
  Future<void> insertExpense(ExpenseEntity expense) async {}

  @override
  Future<void> updateExpense(ExpenseEntity expense) async {}

  @override
  Future<void> deleteExpense(String id) async {}

  @override
  Future<String> generateReferenceNumber() async => '#10001';

  @override
  Future<String> uploadReceipt(XFile file, String expenseId) async => '';

  @override
  Future<ExpenseEntity> rejectExpense({
    required String expenseId,
    required String actorName,
    required String actorUserId,
    required String reason,
  }) async => throw UnimplementedError();

  @override
  Future<List<FundAccountEntity>> getAllFundAccounts() async => [];

  @override
  Future<void> insertFundAccount(FundAccountEntity account) async {}

  @override
  Future<void> updateFundAccount(FundAccountEntity account) async {}

  @override
  Future<void> updateFundAccountOrder(List<String> orderedIds) async {}

  @override
  Future<void> deleteFundAccount(String id) async {}

  @override
  Future<FundTransactionEntity?> getTransactionById(String id) async => null;

  @override
  Future<List<FundTransactionEntity>> getTransactionsForAccount(
    String accountId,
  ) async => [];

  @override
  Future<List<FundTransactionEntity>> getAllTransactions() async => [];

  @override
  Future<List<PettyCashSessionEntity>> getPettyCashSessions(
    String accountId,
  ) async => [];

  @override
  Future<List<SessionExpenseItem>> getSessionMovements(
    PettyCashSessionEntity session,
  ) async {
    if (sessionExpensesError != null) throw sessionExpensesError!;
    return sessionExpensesResult;
  }

  @override
  Future<PettyCashSessionEntity?> getOpenSession(String accountId) async =>
      null;

  @override
  Future<String> uploadClosingSheet(XFile file, String sessionId) async => '';

  @override
  Future<LedgerDayTotals> getLedgerDayTotals(
    String accountId,
    DateTime day, {
    DateTime? sessionOpenedAt,
  }) async {
    return const LedgerDayTotals(
      cashDeposits: 0,
      stcPayDeposits: 0,
      cashExpenses: 0,
      stcPayExpenses: 0,
    );
  }

  @override
  Future<bool> isDayLocked(String fundAccountId, DateTime day) async => false;

  @override
  Future<List<CashAdvanceEntity>> getCashAdvances({
    String? fundAccountId,
  }) async => [];

  @override
  Future<CashAdvanceEntity> issueCashAdvance(CashAdvanceEntity advance) async =>
      advance;

  @override
  Future<CashAdvanceEntity> settleCashAdvance({
    required String advanceId,
    required double settleAmountMajor,
    required String actorName,
    required String actorUserId,
    required bool returnToFund,
    String? returnToAccountId,
    String? returnPaymentMethod,
    List<ExpenseEntity> spentExpenses = const [],
  }) async => throw UnimplementedError();

  @override
  Future<CashAdvanceEntity> requestCashAdvance(CashAdvanceEntity advance) async =>
      advance;

  @override
  Future<CashAdvanceEntity> approveCashAdvance({
    required String advanceId,
    required String actorName,
    required String actorUserId,
    String? actorEmployeeId,
    bool actorIsAdmin = false,
  }) async => throw UnimplementedError();

  @override
  Future<CashAdvanceEntity> rejectCashAdvance({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  }) async => throw UnimplementedError();

  @override
  Future<CashAdvanceEntity> cancelCashAdvance({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  }) async => throw UnimplementedError();

  @override
  Future<CashAdvanceEntity> issueApprovedCashAdvance({
    required String advanceId,
    required String fundAccountId,
    String? paymentMethod,
    required DateTime issuedAt,
    required String actorName,
    required String actorUserId,
    String? actorEmployeeId,
  }) async => throw UnimplementedError();

  @override
  Future<CashAdvanceEntity> requestAdvanceWriteOff({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  }) async => throw UnimplementedError();

  @override
  Future<CashAdvanceEntity> approveAdvanceWriteOff({
    required String advanceId,
    required String actorName,
    required String actorUserId,
  }) async => throw UnimplementedError();

  @override
  Future<CashAdvanceEntity> rejectAdvanceWriteOff({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  }) async => throw UnimplementedError();

  // --- Salaries ---
  List<SalaryStructureEntity> salaryStructures = [];
  List<SalaryPaymentEntity> salaryPayments = [];
  SalaryPaymentEntity? paySalaryResult;
  Object? salaryError;

  /// Arguments of the last [paySalary] call, for assertions.
  String? lastPaidSalaryId;
  String? lastPaidFromAccountId;
  String? lastPaidMethod;
  Map<String, double> lastAdvanceRecoveries = const {};

  @override
  Future<List<SalaryStructureEntity>> getSalaryStructures() async {
    if (salaryError != null) throw salaryError!;
    return salaryStructures;
  }

  @override
  Future<SalaryStructureEntity> saveSalaryStructure(
    SalaryStructureEntity structure,
  ) async {
    if (salaryError != null) throw salaryError!;
    salaryStructures = [
      ...salaryStructures.where((s) => s.employeeId != structure.employeeId),
      structure,
    ];
    return structure;
  }

  @override
  Future<void> deleteSalaryStructure(String employeeId) async {
    if (salaryError != null) throw salaryError!;
    salaryStructures =
        salaryStructures.where((s) => s.employeeId != employeeId).toList();
  }

  @override
  Future<List<SalaryPaymentEntity>> getSalaryPayments({String? period}) async {
    if (salaryError != null) throw salaryError!;
    if (period == null) return salaryPayments;
    return salaryPayments.where((p) => p.period == period).toList();
  }

  @override
  Future<List<SalaryPaymentEntity>> generateSalaryRun({
    required String period,
    required String actorName,
    String? actorUserId,
  }) async {
    if (salaryError != null) throw salaryError!;
    final existing = salaryPayments
        .where((p) => p.period == period)
        .map((p) => p.employeeId)
        .toSet();
    for (final s in salaryStructures.where((s) => s.isActive)) {
      if (existing.contains(s.employeeId)) continue;
      salaryPayments = [
        ...salaryPayments,
        SalaryPaymentEntity(
          id: SalaryPaymentEntity.buildId(period, s.employeeId),
          period: period,
          employeeId: s.employeeId,
          employeeName: s.employeeName,
          basicSalary: s.basicSalary,
          allowances: s.allowances,
          netAmount: SalaryPaymentEntity.computeNet(
            basicSalary: s.basicSalary,
            allowances: s.allowances,
          ),
          currency: s.currency,
          createdAt: DateTime(2026),
        ),
      ];
    }
    return salaryPayments.where((p) => p.period == period).toList();
  }

  @override
  Future<SalaryPaymentEntity> saveSalaryPayment(
    SalaryPaymentEntity payment,
  ) async {
    if (salaryError != null) throw salaryError!;
    salaryPayments = [
      ...salaryPayments.where((p) => p.id != payment.id),
      payment,
    ];
    return payment;
  }

  @override
  Future<SalaryPaymentEntity> finalizeSalaryPayment({
    required SalaryPaymentEntity payment,
    required String actorName,
    String? actorUserId,
  }) async {
    if (salaryError != null) throw salaryError!;
    final finalized = payment.copyWith(
      status: SalaryPaymentStatus.finalized,
      finalizedBy: actorName,
      finalizedByUserId: actorUserId,
      finalizedAt: DateTime(2026),
    );
    salaryPayments = [
      ...salaryPayments.where((p) => p.id != payment.id),
      finalized,
    ];
    return finalized;
  }

  @override
  Future<SalaryPaymentEntity> reopenSalaryPayment({
    required String paymentId,
    required String actorName,
    String? actorUserId,
  }) async {
    if (salaryError != null) throw salaryError!;
    final payment = salaryPayments.firstWhere((p) => p.id == paymentId);
    // copyWith can't clear fields, so rebuild the finalize stamp away.
    final reopened = SalaryPaymentEntity(
      id: payment.id,
      period: payment.period,
      kind: payment.kind,
      employeeId: payment.employeeId,
      employeeName: payment.employeeName,
      basicSalary: payment.basicSalary,
      allowances: payment.allowances,
      netAmount: payment.netAmount,
      createdAt: payment.createdAt,
    );
    salaryPayments = [
      ...salaryPayments.where((p) => p.id != paymentId),
      reopened,
    ];
    return reopened;
  }

  @override
  Future<SalaryPaymentEntity> paySalary({
    required String paymentId,
    required String fundAccountId,
    required String actorName,
    String? actorUserId,
    String paymentMethod = 'cash',
    Map<String, double> advanceRecoveries = const {},
  }) async {
    if (salaryError != null) throw salaryError!;
    lastPaidSalaryId = paymentId;
    lastPaidFromAccountId = fundAccountId;
    lastPaidMethod = paymentMethod;
    lastAdvanceRecoveries = advanceRecoveries;
    return paySalaryResult!;
  }

  @override
  Future<void> deleteSalaryPayment(String paymentId) async {
    if (salaryError != null) throw salaryError!;
    salaryPayments = salaryPayments.where((p) => p.id != paymentId).toList();
  }

  @override
  Future<SalaryPaymentEntity> voidSalaryPayment({
    required String paymentId,
    required String reason,
    required String actorName,
    String? actorUserId,
  }) async {
    if (salaryError != null) throw salaryError!;
    final payment = salaryPayments.firstWhere((p) => p.id == paymentId);
    final voided = payment.copyWith(
      status: SalaryPaymentStatus.voided,
      voidReason: reason,
      voidedBy: actorName,
      voidedAt: DateTime(2026),
    );
    salaryPayments = [
      ...salaryPayments.where((p) => p.id != paymentId),
      voided,
    ];
    return voided;
  }

  @override
  Future<FinancePolicyEntity> getFinancePolicy() async {
    return const FinancePolicyEntity(
      approvalLimits: {'admin': 999999999, 'manager': 5000, 'finance': 50000},
      blockSelfApprove: true,
    );
  }

  @override
  Future<void> saveFinancePolicy(FinancePolicyEntity policy) async {}

  @override
  Future<List<ExpenseCategoryEntity>> getExpenseCategories() async => [];

  @override
  Future<void> insertExpenseCategory(ExpenseCategoryEntity category) async {}

  @override
  Future<void> updateExpenseCategory(ExpenseCategoryEntity category) async {}

  @override
  Future<void> deleteExpenseCategory(String id) async {}

  @override
  Future<int> countExpensesUsing({
    required String category,
    String? type,
  }) async =>
      0;

  @override
  Future<List<FundAccountTypeEntity>> getFundAccountTypes() async =>
      FundAccountTypeEntity.defaultTypes;

  @override
  Future<void> insertFundAccountType(FundAccountTypeEntity type) async {}

  @override
  Future<void> updateFundAccountType(FundAccountTypeEntity type) async {}

  @override
  Future<void> deleteFundAccountType(String id) async {}

  @override
  Future<void> resetFinanceModuleData() async {}
}
