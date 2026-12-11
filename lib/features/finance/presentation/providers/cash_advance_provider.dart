import 'package:flutter/foundation.dart';
import 'quiet_refresh.dart';
import '../../domain/entities/cash_advance_entity.dart';
import '../../domain/entities/expense_entity.dart';
import '../../domain/usecases/cash_advance_usecases.dart';

class CashAdvanceProvider with ChangeNotifier {
  final GetCashAdvancesUseCase getCashAdvancesUseCase;
  final IssueCashAdvanceUseCase issueCashAdvanceUseCase;
  final SettleCashAdvanceUseCase settleCashAdvanceUseCase;
  final CashAdvanceWorkflowUseCase workflowUseCase;

  CashAdvanceProvider({
    required this.getCashAdvancesUseCase,
    required this.issueCashAdvanceUseCase,
    required this.settleCashAdvanceUseCase,
    required this.workflowUseCase,
  });

  List<CashAdvanceEntity> _advances = [];
  bool _isLoading = false;
  String? _error;

  List<CashAdvanceEntity> get advances => _advances;
  List<CashAdvanceEntity> get openAdvances =>
      _advances.where((a) => a.isOpen).toList();

  /// Requests waiting for someone to approve or reject them.
  int get pendingApprovalCount =>
      _advances.where((a) => a.isAwaitingApproval).length;

  /// Approved advances waiting for the cashier to hand over the cash.
  int get awaitingIssueCount =>
      _advances.where((a) => a.isAwaitingIssue).length;

  bool get isLoading => _isLoading;
  String? get error => _error;

  final _quiet = QuietRefresh();

  /// Account filter of the last [load], reused by [refreshQuietly].
  String? _loadedFundAccountId;

  /// Reloads the advances without a spinner, after another device changed
  /// them.
  Future<void> refreshQuietly() => _quiet.run(() async {
        final accountId = _loadedFundAccountId;
        final list = await getCashAdvancesUseCase(fundAccountId: accountId);
        if (_loadedFundAccountId != accountId) return;
        _advances = list;
        notifyListeners();
      });

  Future<void> load({String? fundAccountId}) async {
    _loadedFundAccountId = fundAccountId;
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      _advances =
          await getCashAdvancesUseCase(fundAccountId: fundAccountId);
    } catch (e) {
      _error = e.toString();
      debugPrint('Error loading advances: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Runs [action], then swaps the returned advance into the list (or adds
  /// it at the top when it is new).
  Future<CashAdvanceEntity> _apply(
    Future<CashAdvanceEntity> Function() action,
  ) async {
    _error = null;
    try {
      final saved = await action();
      final i = _advances.indexWhere((a) => a.id == saved.id);
      if (i == -1) {
        _advances = [saved, ..._advances];
      } else {
        _advances[i] = saved;
      }
      notifyListeners();
      return saved;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  /// Issues straight away, with no approval. Only for a petty cash shortage
  /// charged to an employee when an Admin verifies the session; every other
  /// advance goes through [request].
  Future<void> issue(CashAdvanceEntity advance) =>
      _apply(() => issueCashAdvanceUseCase(advance));

  Future<CashAdvanceEntity> request(CashAdvanceEntity advance) =>
      _apply(() => workflowUseCase.request(advance));

  Future<CashAdvanceEntity> approve({
    required String advanceId,
    required String actorName,
    required String actorUserId,
    String? actorEmployeeId,
    bool actorIsAdmin = false,
  }) =>
      _apply(() => workflowUseCase.approve(
            advanceId: advanceId,
            actorName: actorName,
            actorUserId: actorUserId,
            actorEmployeeId: actorEmployeeId,
            actorIsAdmin: actorIsAdmin,
          ));

  Future<CashAdvanceEntity> reject({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  }) =>
      _apply(() => workflowUseCase.reject(
            advanceId: advanceId,
            reason: reason,
            actorName: actorName,
            actorUserId: actorUserId,
          ));

  Future<CashAdvanceEntity> cancel({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  }) =>
      _apply(() => workflowUseCase.cancel(
            advanceId: advanceId,
            reason: reason,
            actorName: actorName,
            actorUserId: actorUserId,
          ));

  Future<CashAdvanceEntity> issueApproved({
    required String advanceId,
    required String fundAccountId,
    String? paymentMethod,
    required DateTime issuedAt,
    required String actorName,
    required String actorUserId,
    String? actorEmployeeId,
  }) =>
      _apply(() => workflowUseCase.issue(
            advanceId: advanceId,
            fundAccountId: fundAccountId,
            paymentMethod: paymentMethod,
            issuedAt: issuedAt,
            actorName: actorName,
            actorUserId: actorUserId,
            actorEmployeeId: actorEmployeeId,
          ));

  Future<void> settle({
    required String advanceId,
    required double amount,
    required String actorName,
    required String actorUserId,
    bool returnToFund = true,
    String? returnToAccountId,
    String? returnPaymentMethod,
    List<ExpenseEntity> spentExpenses = const [],
  }) =>
      _apply(() => settleCashAdvanceUseCase(
            advanceId: advanceId,
            settleAmountMajor: amount,
            actorName: actorName,
            actorUserId: actorUserId,
            returnToFund: returnToFund,
            returnToAccountId: returnToAccountId,
            returnPaymentMethod: returnPaymentMethod,
            spentExpenses: spentExpenses,
          ));

  Future<CashAdvanceEntity> requestWriteOff({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  }) =>
      _apply(() => workflowUseCase.requestWriteOff(
            advanceId: advanceId,
            reason: reason,
            actorName: actorName,
            actorUserId: actorUserId,
          ));

  Future<CashAdvanceEntity> approveWriteOff({
    required String advanceId,
    required String actorName,
    required String actorUserId,
  }) =>
      _apply(() => workflowUseCase.approveWriteOff(
            advanceId: advanceId,
            actorName: actorName,
            actorUserId: actorUserId,
          ));

  Future<CashAdvanceEntity> rejectWriteOff({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  }) =>
      _apply(() => workflowUseCase.rejectWriteOff(
            advanceId: advanceId,
            reason: reason,
            actorName: actorName,
            actorUserId: actorUserId,
          ));
}
