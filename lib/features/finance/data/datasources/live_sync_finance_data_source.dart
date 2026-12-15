import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';

import '../../domain/entities/expense_entity.dart';
import '../../domain/entities/finance_policy_entity.dart';
import '../../domain/entities/fund_transaction_entity.dart';
import '../../domain/entities/ledger_day_totals.dart';
import '../../domain/entities/petty_cash_close_request.dart';
import '../../domain/entities/petty_cash_session_entity.dart';
import '../../domain/entities/post_fund_request.dart';
import '../../domain/entities/session_expense_item.dart';
import '../../domain/services/finance_change_feed.dart';
import '../models/cash_advance_model.dart';
import '../models/expense_category_model.dart';
import '../models/expense_model.dart';
import '../models/fund_account_model.dart';
import '../models/fund_account_type_model.dart';
import '../models/fund_transaction_model.dart';
import '../models/petty_cash_session_model.dart';
import '../models/salary_models.dart';
import 'finance_remote_data_source.dart';

/// Wraps the finance data source so every successful write is announced on
/// the [FinanceChangeFeed]: screens open on other devices then reload the
/// areas it touched. Reads pass straight through.
///
/// Calls the wrapped source makes to itself (a salary payment posting to the
/// ledger, say) do not come back through here, so one action is announced
/// once, with every area it touches listed below.
class LiveSyncFinanceDataSource implements FinanceRemoteDataSource {
  LiveSyncFinanceDataSource({required this.inner, required this.feed});

  final FinanceRemoteDataSource inner;
  final FinanceChangeFeed feed;

  static const _expenses = {FinanceArea.expenses};
  static const _expensesAndMoney = {FinanceArea.expenses, FinanceArea.accounts};
  static const _accounts = {FinanceArea.accounts};
  static const _advances = {FinanceArea.advances};
  static const _advancesAndMoney = {
    FinanceArea.advances,
    FinanceArea.accounts,
    FinanceArea.expenses,
  };
  static const _salaries = {FinanceArea.salaries};
  static const _salariesAndMoney = {
    FinanceArea.salaries,
    FinanceArea.accounts,
    FinanceArea.expenses,
    FinanceArea.advances,
  };
  static const _settings = {FinanceArea.settings};

  /// Runs [write] and, once it succeeded, announces [areas] without waiting
  /// for the announcement.
  Future<T> _announce<T>(
    Set<FinanceArea> areas,
    Future<T> Function() write,
  ) async {
    final result = await write();
    unawaited(feed.markChanged(areas));
    return result;
  }

  // ─── Expenses ───────────────────────────────────────────────

  @override
  Future<List<ExpenseModel>> getAllExpenses() => inner.getAllExpenses();

  @override
  Future<(List<ExpenseModel>, DocumentSnapshot?)> getExpensesPage({
    DocumentSnapshot? cursor,
    int pageSize = 150,
  }) =>
      inner.getExpensesPage(cursor: cursor, pageSize: pageSize);

  @override
  Future<List<ExpenseModel>> getOutstandingExpenses() =>
      inner.getOutstandingExpenses();

  @override
  Future<List<ExpenseModel>> getExpensesByDateRange(
    DateTime start,
    DateTime end,
  ) =>
      inner.getExpensesByDateRange(start, end);

  @override
  Future<List<ExpenseModel>> getExpensesByAccount(String fundAccountId) =>
      inner.getExpensesByAccount(fundAccountId);

  @override
  Future<ExpenseModel?> getExpenseById(String id) => inner.getExpenseById(id);

  @override
  Future<void> insertExpense(ExpenseModel expense) =>
      _announce(_expenses, () => inner.insertExpense(expense));

  @override
  Future<void> updateExpense(ExpenseModel expense) =>
      _announce(_expenses, () => inner.updateExpense(expense));

  @override
  Future<void> deleteExpense(String id) =>
      _announce(_expenses, () => inner.deleteExpense(id));

  @override
  Future<String> generateReferenceNumber() => inner.generateReferenceNumber();

  @override
  Future<String> uploadReceipt(XFile file, String expenseId) =>
      inner.uploadReceipt(file, expenseId);

  @override
  Future<ExpenseModel> approveAndPostExpense({
    required String expenseId,
    required String actorName,
    required String actorUserId,
    required String actorRole,
    bool allowSelfApprove = false,
  }) =>
      _announce(
        _expensesAndMoney,
        () => inner.approveAndPostExpense(
          expenseId: expenseId,
          actorName: actorName,
          actorUserId: actorUserId,
          actorRole: actorRole,
          allowSelfApprove: allowSelfApprove,
        ),
      );

  @override
  Future<ExpenseModel> rejectExpense({
    required String expenseId,
    required String actorName,
    required String actorUserId,
    required String reason,
  }) =>
      _announce(
        _expenses,
        () => inner.rejectExpense(
          expenseId: expenseId,
          actorName: actorName,
          actorUserId: actorUserId,
          reason: reason,
        ),
      );

  @override
  Future<ExpenseModel> voidPaidExpense({
    required String expenseId,
    required String actorName,
    required String actorUserId,
    required String reason,
  }) =>
      _announce(
        _expensesAndMoney,
        () => inner.voidPaidExpense(
          expenseId: expenseId,
          actorName: actorName,
          actorUserId: actorUserId,
          reason: reason,
        ),
      );

  // ─── Fund accounts and ledger ───────────────────────────────

  @override
  Future<List<FundAccountModel>> getAllFundAccounts() =>
      inner.getAllFundAccounts();

  @override
  Future<void> insertFundAccount(FundAccountModel account) =>
      _announce(_accounts, () => inner.insertFundAccount(account));

  @override
  Future<void> updateFundAccount(FundAccountModel account) =>
      _announce(_accounts, () => inner.updateFundAccount(account));

  @override
  Future<void> updateFundAccountOrder(List<String> orderedIds) =>
      _announce(_accounts, () => inner.updateFundAccountOrder(orderedIds));

  @override
  Future<void> deactivateFundAccount(String id) =>
      _announce(_accounts, () => inner.deactivateFundAccount(id));

  @override
  Future<void> deleteFundAccount(String id) =>
      _announce(_accounts, () => inner.deleteFundAccount(id));

  @override
  Future<FundTransactionModel?> getTransactionById(String id) =>
      inner.getTransactionById(id);

  @override
  Future<List<FundTransactionModel>> getTransactionsForAccount(
    String accountId,
  ) =>
      inner.getTransactionsForAccount(accountId);

  @override
  Future<List<FundTransactionModel>> getAllTransactions() =>
      inner.getAllTransactions();

  @override
  Future<FundTransactionModel> postFundMovement(PostFundRequest request) =>
      _announce(_accounts, () => inner.postFundMovement(request));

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
  }) =>
      _announce(
        _accounts,
        () => inner.transferBetweenAccounts(
          fromAccountId: fromAccountId,
          toAccountId: toAccountId,
          amountMajor: amountMajor,
          currency: currency,
          description: description,
          performedBy: performedBy,
          performedByUserId: performedByUserId,
          fromBucket: fromBucket,
          toBucket: toBucket,
        ),
      );

  @override
  Future<void> transferBucket({
    required String fundAccountId,
    required double amountMajor,
    required FundBucket fromBucket,
    required FundBucket toBucket,
    required String performedBy,
    required String? performedByUserId,
  }) =>
      _announce(
        _accounts,
        () => inner.transferBucket(
          fundAccountId: fundAccountId,
          amountMajor: amountMajor,
          fromBucket: fromBucket,
          toBucket: toBucket,
          performedBy: performedBy,
          performedByUserId: performedByUserId,
        ),
      );

  // ─── Petty cash ─────────────────────────────────────────────

  @override
  Future<List<PettyCashSessionModel>> getPettyCashSessions(String accountId) =>
      inner.getPettyCashSessions(accountId);

  @override
  Future<PettyCashSessionModel?> getOpenSession(String accountId) =>
      inner.getOpenSession(accountId);

  @override
  Future<void> openPettyCashSession(PettyCashSessionModel session) =>
      _announce(
        {FinanceArea.pettyCash},
        () => inner.openPettyCashSession(session),
      );

  @override
  Future<PettyCashSessionModel> closePettyCashSession(
    PettyCashCloseRequest request,
  ) =>
      _announce(
        {FinanceArea.pettyCash, FinanceArea.accounts},
        () => inner.closePettyCashSession(request),
      );

  @override
  Future<PettyCashSessionModel?> verifyPettyCashSession({
    required String sessionId,
    required String verifiedBy,
    required String? verifiedByUserId,
    String? resolutionNotes,
    PettyCashResolution? resolution,
  }) =>
      // A shortage can be charged to an employee (advance) or written off
      // (expense), so verifying can touch every money area.
      _announce(
        {
          FinanceArea.pettyCash,
          FinanceArea.accounts,
          FinanceArea.advances,
          FinanceArea.expenses,
        },
        () => inner.verifyPettyCashSession(
          sessionId: sessionId,
          verifiedBy: verifiedBy,
          verifiedByUserId: verifiedByUserId,
          resolutionNotes: resolutionNotes,
          resolution: resolution,
        ),
      );

  @override
  Future<FundAccountModel> getFundAccountById(String accountId) =>
      inner.getFundAccountById(accountId);

  @override
  Future<String> uploadClosingSheet(XFile file, String sessionId) =>
      inner.uploadClosingSheet(file, sessionId);

  @override
  Future<List<SessionExpenseItem>> getSessionMovements(
    PettyCashSessionEntity session,
  ) =>
      inner.getSessionMovements(session);

  @override
  Future<LedgerDayTotals> getLedgerDayTotals(
    String accountId,
    DateTime day, {
    DateTime? sessionOpenedAt,
  }) =>
      inner.getLedgerDayTotals(
        accountId,
        day,
        sessionOpenedAt: sessionOpenedAt,
      );

  @override
  Future<bool> isDayLocked(String fundAccountId, DateTime day) =>
      inner.isDayLocked(fundAccountId, day);

  // ─── Advances ───────────────────────────────────────────────

  @override
  Future<List<CashAdvanceModel>> getCashAdvances({String? fundAccountId}) =>
      inner.getCashAdvances(fundAccountId: fundAccountId);

  @override
  Future<CashAdvanceModel> issueCashAdvance({
    required CashAdvanceModel advance,
  }) =>
      _announce(
        _advancesAndMoney,
        () => inner.issueCashAdvance(advance: advance),
      );

  @override
  Future<CashAdvanceModel> settleCashAdvance({
    required String advanceId,
    required double settleAmountMajor,
    required String actorName,
    required String actorUserId,
    required bool returnToFund,
    String? returnToAccountId,
    String? returnPaymentMethod,
    List<ExpenseEntity> spentExpenses = const [],
  }) =>
      _announce(
        _advancesAndMoney,
        () => inner.settleCashAdvance(
          advanceId: advanceId,
          settleAmountMajor: settleAmountMajor,
          actorName: actorName,
          actorUserId: actorUserId,
          returnToFund: returnToFund,
          returnToAccountId: returnToAccountId,
          returnPaymentMethod: returnPaymentMethod,
          spentExpenses: spentExpenses,
        ),
      );

  @override
  Future<CashAdvanceModel> writeOffCashAdvance({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  }) =>
      _announce(
        {FinanceArea.advances, FinanceArea.expenses},
        () => inner.writeOffCashAdvance(
          advanceId: advanceId,
          reason: reason,
          actorName: actorName,
          actorUserId: actorUserId,
        ),
      );

  @override
  Future<CashAdvanceModel> requestCashAdvance({
    required CashAdvanceModel advance,
  }) =>
      _announce(_advances, () => inner.requestCashAdvance(advance: advance));

  @override
  Future<CashAdvanceModel> approveCashAdvance({
    required String advanceId,
    required String actorName,
    required String actorUserId,
    String? actorEmployeeId,
    bool actorIsAdmin = false,
  }) =>
      _announce(
        _advances,
        () => inner.approveCashAdvance(
          advanceId: advanceId,
          actorName: actorName,
          actorUserId: actorUserId,
          actorEmployeeId: actorEmployeeId,
          actorIsAdmin: actorIsAdmin,
        ),
      );

  @override
  Future<CashAdvanceModel> rejectCashAdvance({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  }) =>
      _announce(
        _advances,
        () => inner.rejectCashAdvance(
          advanceId: advanceId,
          reason: reason,
          actorName: actorName,
          actorUserId: actorUserId,
        ),
      );

  @override
  Future<CashAdvanceModel> cancelCashAdvance({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  }) =>
      _announce(
        _advances,
        () => inner.cancelCashAdvance(
          advanceId: advanceId,
          reason: reason,
          actorName: actorName,
          actorUserId: actorUserId,
        ),
      );

  @override
  Future<CashAdvanceModel> issueApprovedCashAdvance({
    required String advanceId,
    required String fundAccountId,
    String? paymentMethod,
    required DateTime issuedAt,
    required String actorName,
    required String actorUserId,
    String? actorEmployeeId,
  }) =>
      _announce(
        _advancesAndMoney,
        () => inner.issueApprovedCashAdvance(
          advanceId: advanceId,
          fundAccountId: fundAccountId,
          paymentMethod: paymentMethod,
          issuedAt: issuedAt,
          actorName: actorName,
          actorUserId: actorUserId,
          actorEmployeeId: actorEmployeeId,
        ),
      );

  @override
  Future<CashAdvanceModel> requestAdvanceWriteOff({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  }) =>
      _announce(
        _advances,
        () => inner.requestAdvanceWriteOff(
          advanceId: advanceId,
          reason: reason,
          actorName: actorName,
          actorUserId: actorUserId,
        ),
      );

  @override
  Future<CashAdvanceModel> approveAdvanceWriteOff({
    required String advanceId,
    required String actorName,
    required String actorUserId,
  }) =>
      _announce(
        {FinanceArea.advances, FinanceArea.expenses},
        () => inner.approveAdvanceWriteOff(
          advanceId: advanceId,
          actorName: actorName,
          actorUserId: actorUserId,
        ),
      );

  @override
  Future<CashAdvanceModel> rejectAdvanceWriteOff({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  }) =>
      _announce(
        _advances,
        () => inner.rejectAdvanceWriteOff(
          advanceId: advanceId,
          reason: reason,
          actorName: actorName,
          actorUserId: actorUserId,
        ),
      );

  // ─── Salaries ───────────────────────────────────────────────

  @override
  Future<List<SalaryStructureModel>> getSalaryStructures() =>
      inner.getSalaryStructures();

  @override
  Future<SalaryStructureModel> saveSalaryStructure(
    SalaryStructureModel structure,
  ) =>
      _announce(_salaries, () => inner.saveSalaryStructure(structure));

  @override
  Future<void> deleteSalaryStructure(String employeeId) =>
      _announce(_salaries, () => inner.deleteSalaryStructure(employeeId));

  @override
  Future<List<SalaryPaymentModel>> getSalaryPayments({String? period}) =>
      inner.getSalaryPayments(period: period);

  @override
  Future<List<SalaryPaymentModel>> generateSalaryRun({
    required String period,
    required String actorName,
    String? actorUserId,
  }) =>
      _announce(
        _salaries,
        () => inner.generateSalaryRun(
          period: period,
          actorName: actorName,
          actorUserId: actorUserId,
        ),
      );

  @override
  Future<SalaryPaymentModel> saveSalaryPayment(SalaryPaymentModel payment) =>
      _announce(_salaries, () => inner.saveSalaryPayment(payment));

  @override
  Future<SalaryPaymentModel> finalizeSalaryPayment({
    required SalaryPaymentModel payment,
    required String actorName,
    String? actorUserId,
  }) =>
      _announce(
        _salaries,
        () => inner.finalizeSalaryPayment(
          payment: payment,
          actorName: actorName,
          actorUserId: actorUserId,
        ),
      );

  @override
  Future<SalaryPaymentModel> reopenSalaryPayment({
    required String paymentId,
    required String actorName,
    String? actorUserId,
  }) =>
      _announce(
        _salaries,
        () => inner.reopenSalaryPayment(
          paymentId: paymentId,
          actorName: actorName,
          actorUserId: actorUserId,
        ),
      );

  @override
  Future<SalaryPaymentModel> paySalary({
    required String paymentId,
    required String fundAccountId,
    required String actorName,
    String? actorUserId,
    String paymentMethod = 'cash',
    Map<String, double> advanceRecoveries = const {},
  }) =>
      _announce(
        _salariesAndMoney,
        () => inner.paySalary(
          paymentId: paymentId,
          fundAccountId: fundAccountId,
          actorName: actorName,
          actorUserId: actorUserId,
          paymentMethod: paymentMethod,
          advanceRecoveries: advanceRecoveries,
        ),
      );

  @override
  Future<void> deleteSalaryPayment(String paymentId) =>
      _announce(_salaries, () => inner.deleteSalaryPayment(paymentId));

  @override
  Future<SalaryPaymentModel> voidSalaryPayment({
    required String paymentId,
    required String reason,
    required String actorName,
    String? actorUserId,
  }) =>
      _announce(
        _salariesAndMoney,
        () => inner.voidSalaryPayment(
          paymentId: paymentId,
          reason: reason,
          actorName: actorName,
          actorUserId: actorUserId,
        ),
      );

  // ─── Settings ───────────────────────────────────────────────

  @override
  Future<FinancePolicyEntity> getFinancePolicy() => inner.getFinancePolicy();

  @override
  Future<void> saveFinancePolicy(FinancePolicyEntity policy) =>
      _announce(_settings, () => inner.saveFinancePolicy(policy));

  @override
  Future<List<ExpenseCategoryModel>> getExpenseCategories() =>
      inner.getExpenseCategories();

  @override
  Future<void> insertExpenseCategory(ExpenseCategoryModel category) =>
      _announce(_settings, () => inner.insertExpenseCategory(category));

  @override
  Future<void> updateExpenseCategory(ExpenseCategoryModel category) =>
      _announce(_settings, () => inner.updateExpenseCategory(category));

  @override
  Future<void> deleteExpenseCategory(String id) =>
      _announce(_settings, () => inner.deleteExpenseCategory(id));

  @override
  Future<int> countExpensesUsing({required String category, String? type}) =>
      inner.countExpensesUsing(category: category, type: type);

  @override
  Future<List<FundAccountTypeModel>> getFundAccountTypes() =>
      inner.getFundAccountTypes();

  @override
  Future<void> insertFundAccountType(FundAccountTypeModel type) =>
      _announce(_settings, () => inner.insertFundAccountType(type));

  @override
  Future<void> updateFundAccountType(FundAccountTypeModel type) =>
      _announce(_settings, () => inner.updateFundAccountType(type));

  @override
  Future<void> deleteFundAccountType(String id) =>
      _announce(_settings, () => inner.deleteFundAccountType(id));

  @override
  Future<void> resetFinanceModuleData() => _announce(
        FinanceArea.values.toSet(),
        () => inner.resetFinanceModuleData(),
      );
}
