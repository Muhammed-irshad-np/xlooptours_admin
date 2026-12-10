import '../entities/cash_advance_entity.dart';
import '../entities/expense_entity.dart';
import '../repositories/finance_repository.dart';

class GetCashAdvancesUseCase {
  final FinanceRepository repository;
  GetCashAdvancesUseCase(this.repository);
  Future<List<CashAdvanceEntity>> call({String? fundAccountId}) =>
      repository.getCashAdvances(fundAccountId: fundAccountId);
}

class IssueCashAdvanceUseCase {
  final FinanceRepository repository;
  IssueCashAdvanceUseCase(this.repository);
  Future<CashAdvanceEntity> call(CashAdvanceEntity advance) =>
      repository.issueCashAdvance(advance);
}

class SettleCashAdvanceUseCase {
  final FinanceRepository repository;
  SettleCashAdvanceUseCase(this.repository);
  Future<CashAdvanceEntity> call({
    required String advanceId,
    required double settleAmountMajor,
    required String actorName,
    required String actorUserId,
    required bool returnToFund,
    String? returnToAccountId,
    String? returnPaymentMethod,
    List<ExpenseEntity> spentExpenses = const [],
  }) =>
      repository.settleCashAdvance(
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

/// The approval workflow around an advance: request → approve / reject →
/// issue, cancelling before issue, and Admin-approved write-offs.
class CashAdvanceWorkflowUseCase {
  final FinanceRepository repository;
  CashAdvanceWorkflowUseCase(this.repository);

  Future<CashAdvanceEntity> request(CashAdvanceEntity advance) =>
      repository.requestCashAdvance(advance);

  Future<CashAdvanceEntity> approve({
    required String advanceId,
    required String actorName,
    required String actorUserId,
    String? actorEmployeeId,
    bool actorIsAdmin = false,
  }) =>
      repository.approveCashAdvance(
        advanceId: advanceId,
        actorName: actorName,
        actorUserId: actorUserId,
        actorEmployeeId: actorEmployeeId,
        actorIsAdmin: actorIsAdmin,
      );

  Future<CashAdvanceEntity> reject({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  }) =>
      repository.rejectCashAdvance(
        advanceId: advanceId,
        reason: reason,
        actorName: actorName,
        actorUserId: actorUserId,
      );

  Future<CashAdvanceEntity> cancel({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  }) =>
      repository.cancelCashAdvance(
        advanceId: advanceId,
        reason: reason,
        actorName: actorName,
        actorUserId: actorUserId,
      );

  Future<CashAdvanceEntity> issue({
    required String advanceId,
    required String fundAccountId,
    String? paymentMethod,
    required DateTime issuedAt,
    required String actorName,
    required String actorUserId,
    String? actorEmployeeId,
  }) =>
      repository.issueApprovedCashAdvance(
        advanceId: advanceId,
        fundAccountId: fundAccountId,
        paymentMethod: paymentMethod,
        issuedAt: issuedAt,
        actorName: actorName,
        actorUserId: actorUserId,
        actorEmployeeId: actorEmployeeId,
      );

  Future<CashAdvanceEntity> requestWriteOff({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  }) =>
      repository.requestAdvanceWriteOff(
        advanceId: advanceId,
        reason: reason,
        actorName: actorName,
        actorUserId: actorUserId,
      );

  Future<CashAdvanceEntity> approveWriteOff({
    required String advanceId,
    required String actorName,
    required String actorUserId,
  }) =>
      repository.approveAdvanceWriteOff(
        advanceId: advanceId,
        actorName: actorName,
        actorUserId: actorUserId,
      );

  Future<CashAdvanceEntity> rejectWriteOff({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  }) =>
      repository.rejectAdvanceWriteOff(
        advanceId: advanceId,
        reason: reason,
        actorName: actorName,
        actorUserId: actorUserId,
      );
}
