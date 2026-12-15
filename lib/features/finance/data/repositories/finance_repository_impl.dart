import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import '../../domain/entities/cash_advance_entity.dart';
import '../../domain/entities/expense_entity.dart';
import '../../domain/entities/expense_category_entity.dart';
import '../../domain/entities/finance_policy_entity.dart';
import '../../domain/entities/fund_account_entity.dart';
import '../../domain/entities/fund_account_type_entity.dart';
import '../../domain/entities/fund_transaction_entity.dart';
import '../../domain/entities/ledger_day_totals.dart';
import '../../domain/entities/petty_cash_session_entity.dart';
import '../../domain/entities/petty_cash_close_request.dart';
import '../../domain/entities/post_fund_request.dart';
import '../../domain/entities/salary_entity.dart';
import '../../domain/entities/session_expense_item.dart';
import '../../domain/repositories/finance_repository.dart';
import '../datasources/finance_remote_data_source.dart';
import '../models/cash_advance_model.dart';
import '../models/expense_model.dart';
import '../models/fund_account_model.dart';
import '../models/fund_account_type_model.dart';
import '../models/petty_cash_session_model.dart';
import '../models/salary_models.dart';
import '../models/expense_category_model.dart';

class FinanceRepositoryImpl implements FinanceRepository {
  final FinanceRemoteDataSource remoteDataSource;

  FinanceRepositoryImpl({required this.remoteDataSource});

  @override
  Future<List<ExpenseEntity>> getAllExpenses() async {
    return List.from(await remoteDataSource.getAllExpenses());
  }

  @override
  Future<(List<ExpenseEntity>, DocumentSnapshot?)> getExpensesPage({
    DocumentSnapshot? cursor,
    int pageSize = 150,
  }) async {
    final (models, lastDoc) = await remoteDataSource.getExpensesPage(
      cursor: cursor,
      pageSize: pageSize,
    );
    return (List<ExpenseEntity>.from(models), lastDoc);
  }

  @override
  Future<List<ExpenseEntity>> getOutstandingExpenses() async {
    return List.from(await remoteDataSource.getOutstandingExpenses());
  }

  @override
  Future<List<ExpenseEntity>> getExpensesByDateRange(
    DateTime start,
    DateTime end,
  ) async {
    return List.from(await remoteDataSource.getExpensesByDateRange(start, end));
  }

  @override
  Future<List<ExpenseEntity>> getExpensesByAccount(String fundAccountId) async {
    return List.from(
      await remoteDataSource.getExpensesByAccount(fundAccountId),
    );
  }

  @override
  Future<void> insertExpense(ExpenseEntity expense) async {
    await remoteDataSource.insertExpense(ExpenseModel.fromEntity(expense));
  }

  @override
  Future<void> updateExpense(ExpenseEntity expense) async {
    await remoteDataSource.updateExpense(ExpenseModel.fromEntity(expense));
  }

  @override
  Future<void> deleteExpense(String id) => remoteDataSource.deleteExpense(id);

  @override
  Future<String> generateReferenceNumber() =>
      remoteDataSource.generateReferenceNumber();

  @override
  Future<String> uploadReceipt(XFile file, String expenseId) =>
      remoteDataSource.uploadReceipt(file, expenseId);

  @override
  Future<ExpenseEntity> approveAndPostExpense({
    required String expenseId,
    required String actorName,
    required String actorUserId,
    required String actorRole,
    bool allowSelfApprove = false,
  }) {
    return remoteDataSource.approveAndPostExpense(
      expenseId: expenseId,
      actorName: actorName,
      actorUserId: actorUserId,
      actorRole: actorRole,
      allowSelfApprove: allowSelfApprove,
    );
  }

  @override
  Future<ExpenseEntity> rejectExpense({
    required String expenseId,
    required String actorName,
    required String actorUserId,
    required String reason,
  }) {
    return remoteDataSource.rejectExpense(
      expenseId: expenseId,
      actorName: actorName,
      actorUserId: actorUserId,
      reason: reason,
    );
  }

  @override
  Future<ExpenseEntity> voidPaidExpense({
    required String expenseId,
    required String actorName,
    required String actorUserId,
    required String reason,
  }) {
    return remoteDataSource.voidPaidExpense(
      expenseId: expenseId,
      actorName: actorName,
      actorUserId: actorUserId,
      reason: reason,
    );
  }

  @override
  Future<List<FundAccountEntity>> getAllFundAccounts() async {
    return List.from(await remoteDataSource.getAllFundAccounts());
  }

  @override
  Future<void> insertFundAccount(FundAccountEntity account) async {
    await remoteDataSource.insertFundAccount(
      FundAccountModel.fromEntity(account),
    );
  }

  @override
  Future<void> updateFundAccount(FundAccountEntity account) async {
    await remoteDataSource.updateFundAccount(
      FundAccountModel.fromEntity(account),
    );
  }

  @override
  Future<void> updateFundAccountOrder(List<String> orderedIds) =>
      remoteDataSource.updateFundAccountOrder(orderedIds);

  @override
  Future<void> deleteFundAccount(String id) =>
      remoteDataSource.deleteFundAccount(id);

  @override
  Future<FundTransactionEntity?> getTransactionById(String id) =>
      remoteDataSource.getTransactionById(id);

  @override
  Future<List<FundTransactionEntity>> getTransactionsForAccount(
    String accountId,
  ) async {
    return List.from(
      await remoteDataSource.getTransactionsForAccount(accountId),
    );
  }

  @override
  Future<List<FundTransactionEntity>> getAllTransactions() async {
    return List.from(await remoteDataSource.getAllTransactions());
  }

  @override
  Future<FundTransactionEntity> postFundMovement(PostFundRequest request) {
    return remoteDataSource.postFundMovement(request);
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
  }) {
    return remoteDataSource.transferBetweenAccounts(
      fromAccountId: fromAccountId,
      toAccountId: toAccountId,
      amountMajor: amountMajor,
      currency: currency,
      description: description,
      performedBy: performedBy,
      performedByUserId: performedByUserId,
      fromBucket: fromBucket,
      toBucket: toBucket,
    );
  }

  @override
  Future<void> transferBucket({
    required String fundAccountId,
    required double amountMajor,
    required FundBucket fromBucket,
    required FundBucket toBucket,
    required String performedBy,
    required String? performedByUserId,
  }) {
    return remoteDataSource.transferBucket(
      fundAccountId: fundAccountId,
      amountMajor: amountMajor,
      fromBucket: fromBucket,
      toBucket: toBucket,
      performedBy: performedBy,
      performedByUserId: performedByUserId,
    );
  }

  @override
  Future<List<PettyCashSessionEntity>> getPettyCashSessions(
    String accountId,
  ) async {
    return List.from(await remoteDataSource.getPettyCashSessions(accountId));
  }

  @override
  Future<PettyCashSessionEntity?> getOpenSession(String accountId) =>
      remoteDataSource.getOpenSession(accountId);

  @override
  Future<void> openPettyCashSession(PettyCashSessionEntity session) async {
    await remoteDataSource.openPettyCashSession(
      PettyCashSessionModel.fromEntity(session),
    );
  }

  @override
  Future<PettyCashSessionEntity> closePettyCashSession(
          PettyCashCloseRequest request) =>
      remoteDataSource.closePettyCashSession(request);

  @override
  Future<FundAccountEntity> getFundAccountById(String accountId) =>
      remoteDataSource.getFundAccountById(accountId);

  @override
  Future<PettyCashSessionEntity?> verifyPettyCashSession({
    required String sessionId,
    required String verifiedBy,
    required String? verifiedByUserId,
    String? resolutionNotes,
    PettyCashResolution? resolution,
  }) {
    return remoteDataSource.verifyPettyCashSession(
      sessionId: sessionId,
      verifiedBy: verifiedBy,
      verifiedByUserId: verifiedByUserId,
      resolutionNotes: resolutionNotes,
      resolution: resolution,
    );
  }

  @override
  Future<String> uploadClosingSheet(XFile file, String sessionId) =>
      remoteDataSource.uploadClosingSheet(file, sessionId);

  @override
  Future<List<SessionExpenseItem>> getSessionMovements(
    PettyCashSessionEntity session,
  ) =>
      remoteDataSource.getSessionMovements(session);

  @override
  Future<LedgerDayTotals> getLedgerDayTotals(String accountId, DateTime day, {DateTime? sessionOpenedAt}) =>
      remoteDataSource.getLedgerDayTotals(accountId, day, sessionOpenedAt: sessionOpenedAt);

  @override
  Future<bool> isDayLocked(String fundAccountId, DateTime day) =>
      remoteDataSource.isDayLocked(fundAccountId, day);

  @override
  Future<List<CashAdvanceEntity>> getCashAdvances({
    String? fundAccountId,
  }) async {
    return List.from(
      await remoteDataSource.getCashAdvances(fundAccountId: fundAccountId),
    );
  }

  @override
  Future<CashAdvanceEntity> issueCashAdvance(CashAdvanceEntity advance) {
    return remoteDataSource.issueCashAdvance(
      advance: CashAdvanceModel.fromEntity(advance),
    );
  }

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
  }) {
    return remoteDataSource.settleCashAdvance(
      advanceId: advanceId,
      settleAmountMajor: settleAmountMajor,
      actorName: actorName,
      actorUserId: actorUserId,
      returnToFund: returnToFund,
      returnToAccountId: returnToAccountId,
      returnPaymentMethod: returnPaymentMethod,
      spentExpenses: spentExpenses,
    );
  }

  @override
  Future<CashAdvanceEntity> requestCashAdvance(CashAdvanceEntity advance) =>
      remoteDataSource.requestCashAdvance(
        advance: CashAdvanceModel.fromEntity(advance),
      );

  @override
  Future<CashAdvanceEntity> approveCashAdvance({
    required String advanceId,
    required String actorName,
    required String actorUserId,
    String? actorEmployeeId,
    bool actorIsAdmin = false,
  }) =>
      remoteDataSource.approveCashAdvance(
        advanceId: advanceId,
        actorName: actorName,
        actorUserId: actorUserId,
        actorEmployeeId: actorEmployeeId,
        actorIsAdmin: actorIsAdmin,
      );

  @override
  Future<CashAdvanceEntity> rejectCashAdvance({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  }) =>
      remoteDataSource.rejectCashAdvance(
        advanceId: advanceId,
        reason: reason,
        actorName: actorName,
        actorUserId: actorUserId,
      );

  @override
  Future<CashAdvanceEntity> cancelCashAdvance({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  }) =>
      remoteDataSource.cancelCashAdvance(
        advanceId: advanceId,
        reason: reason,
        actorName: actorName,
        actorUserId: actorUserId,
      );

  @override
  Future<CashAdvanceEntity> issueApprovedCashAdvance({
    required String advanceId,
    required String fundAccountId,
    String? paymentMethod,
    required DateTime issuedAt,
    required String actorName,
    required String actorUserId,
    String? actorEmployeeId,
  }) =>
      remoteDataSource.issueApprovedCashAdvance(
        advanceId: advanceId,
        fundAccountId: fundAccountId,
        paymentMethod: paymentMethod,
        issuedAt: issuedAt,
        actorName: actorName,
        actorUserId: actorUserId,
        actorEmployeeId: actorEmployeeId,
      );

  @override
  Future<CashAdvanceEntity> requestAdvanceWriteOff({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  }) =>
      remoteDataSource.requestAdvanceWriteOff(
        advanceId: advanceId,
        reason: reason,
        actorName: actorName,
        actorUserId: actorUserId,
      );

  @override
  Future<CashAdvanceEntity> approveAdvanceWriteOff({
    required String advanceId,
    required String actorName,
    required String actorUserId,
  }) =>
      remoteDataSource.approveAdvanceWriteOff(
        advanceId: advanceId,
        actorName: actorName,
        actorUserId: actorUserId,
      );

  @override
  Future<CashAdvanceEntity> rejectAdvanceWriteOff({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  }) =>
      remoteDataSource.rejectAdvanceWriteOff(
        advanceId: advanceId,
        reason: reason,
        actorName: actorName,
        actorUserId: actorUserId,
      );

  @override
  Future<List<SalaryStructureEntity>> getSalaryStructures() async {
    return List.from(await remoteDataSource.getSalaryStructures());
  }

  @override
  Future<SalaryStructureEntity> saveSalaryStructure(
    SalaryStructureEntity structure,
  ) {
    return remoteDataSource.saveSalaryStructure(
      SalaryStructureModel.fromEntity(structure),
    );
  }

  @override
  Future<void> deleteSalaryStructure(String employeeId) =>
      remoteDataSource.deleteSalaryStructure(employeeId);

  @override
  Future<List<SalaryPaymentEntity>> getSalaryPayments({String? period}) async {
    return List.from(await remoteDataSource.getSalaryPayments(period: period));
  }

  @override
  Future<List<SalaryPaymentEntity>> generateSalaryRun({
    required String period,
    required String actorName,
    String? actorUserId,
  }) async {
    return List.from(
      await remoteDataSource.generateSalaryRun(
        period: period,
        actorName: actorName,
        actorUserId: actorUserId,
      ),
    );
  }

  @override
  Future<SalaryPaymentEntity> saveSalaryPayment(SalaryPaymentEntity payment) {
    return remoteDataSource.saveSalaryPayment(
      SalaryPaymentModel.fromEntity(payment),
    );
  }

  @override
  Future<SalaryPaymentEntity> finalizeSalaryPayment({
    required SalaryPaymentEntity payment,
    required String actorName,
    String? actorUserId,
  }) {
    return remoteDataSource.finalizeSalaryPayment(
      payment: SalaryPaymentModel.fromEntity(payment),
      actorName: actorName,
      actorUserId: actorUserId,
    );
  }

  @override
  Future<SalaryPaymentEntity> reopenSalaryPayment({
    required String paymentId,
    required String actorName,
    String? actorUserId,
  }) {
    return remoteDataSource.reopenSalaryPayment(
      paymentId: paymentId,
      actorName: actorName,
      actorUserId: actorUserId,
    );
  }

  @override
  Future<SalaryPaymentEntity> paySalary({
    required String paymentId,
    required String fundAccountId,
    required String actorName,
    String? actorUserId,
    String paymentMethod = 'cash',
    Map<String, double> advanceRecoveries = const {},
  }) {
    return remoteDataSource.paySalary(
      paymentId: paymentId,
      fundAccountId: fundAccountId,
      actorName: actorName,
      actorUserId: actorUserId,
      paymentMethod: paymentMethod,
      advanceRecoveries: advanceRecoveries,
    );
  }

  @override
  Future<void> deleteSalaryPayment(String paymentId) =>
      remoteDataSource.deleteSalaryPayment(paymentId);

  @override
  Future<SalaryPaymentEntity> voidSalaryPayment({
    required String paymentId,
    required String reason,
    required String actorName,
    String? actorUserId,
  }) {
    return remoteDataSource.voidSalaryPayment(
      paymentId: paymentId,
      reason: reason,
      actorName: actorName,
      actorUserId: actorUserId,
    );
  }

  @override
  Future<FinancePolicyEntity> getFinancePolicy() =>
      remoteDataSource.getFinancePolicy();

  @override
  Future<void> saveFinancePolicy(FinancePolicyEntity policy) =>
      remoteDataSource.saveFinancePolicy(policy);

  @override
  Future<List<ExpenseCategoryEntity>> getExpenseCategories() async {
    return List.from(await remoteDataSource.getExpenseCategories());
  }

  @override
  Future<void> insertExpenseCategory(ExpenseCategoryEntity category) async {
    await remoteDataSource.insertExpenseCategory(
      ExpenseCategoryModel.fromEntity(category),
    );
  }

  @override
  Future<void> updateExpenseCategory(ExpenseCategoryEntity category) async {
    await remoteDataSource.updateExpenseCategory(
      ExpenseCategoryModel.fromEntity(category),
    );
  }

  @override
  Future<void> deleteExpenseCategory(String id) =>
      remoteDataSource.deleteExpenseCategory(id);

  @override
  Future<int> countExpensesUsing({required String category, String? type}) =>
      remoteDataSource.countExpensesUsing(category: category, type: type);

  @override
  Future<List<FundAccountTypeEntity>> getFundAccountTypes() async {
    return List.from(await remoteDataSource.getFundAccountTypes());
  }

  @override
  Future<void> insertFundAccountType(FundAccountTypeEntity type) async {
    await remoteDataSource.insertFundAccountType(
      FundAccountTypeModel.fromEntity(type),
    );
  }

  @override
  Future<void> updateFundAccountType(FundAccountTypeEntity type) async {
    await remoteDataSource.updateFundAccountType(
      FundAccountTypeModel.fromEntity(type),
    );
  }

  @override
  Future<void> deleteFundAccountType(String id) =>
      remoteDataSource.deleteFundAccountType(id);

  @override
  Future<void> resetFinanceModuleData() =>
      remoteDataSource.resetFinanceModuleData();
}
