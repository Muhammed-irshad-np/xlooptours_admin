import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:firebase_storage/firebase_storage.dart';
import 'package:xloop_invoice/core/utils/upload_progress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';
import '../../domain/entities/cash_advance_entity.dart';
import '../../domain/entities/day_lock_entity.dart';
import '../../domain/entities/expense_entity.dart';
import '../../domain/entities/finance_policy_entity.dart';
import '../../domain/entities/fund_account_entity.dart';
import '../../domain/entities/fund_transaction_entity.dart';
import '../../domain/entities/ledger_day_totals.dart';
import '../../domain/entities/petty_cash_session_entity.dart';
import '../../domain/entities/petty_cash_close_request.dart';
import '../../domain/services/petty_cash_close_calculator.dart';
import '../../domain/services/petty_cash_open_guard.dart';
import '../../domain/services/session_ledger_classifier.dart';
import '../../domain/entities/post_fund_request.dart';
import '../../domain/entities/salary_entity.dart';
import '../../domain/entities/session_expense_item.dart';
import '../models/cash_advance_model.dart';
import '../models/expense_model.dart';
import '../models/fund_account_model.dart';
import '../models/fund_transaction_model.dart';
import '../models/petty_cash_session_model.dart';
import '../models/salary_models.dart';
import '../models/expense_category_model.dart';
import '../../domain/entities/fund_account_type_entity.dart';
import '../models/fund_account_type_model.dart';

/// Category and type stamped on the `expenses` mirror of a salary payment.
/// Matching the seeded EMPLOYEES category keeps payroll inside the normal
/// expense reports and filters.
const String salaryExpenseCategory = 'EMPLOYEES';
const String salaryExpenseType = 'Salary';

/// Type stamped on the `expenses` mirror of an external driver's monthly trip
/// closing. Same EMPLOYEES category as payroll, but kept apart in reports.
const String driverTripExpenseType = 'Driver Trip Payment';

/// Category and type stamped on the expense recorded when the unrecovered
/// remainder of a cash advance is written off.
const String advanceWriteOffExpenseCategory = 'EMPLOYEES';
const String advanceWriteOffExpenseType = 'Advance Write-off';

/// Category/type of the tracking-only expense recorded when a petty cash
/// shortage is written off at verification.
const String pettyCashShortageExpenseCategory = 'COMPANY';
const String pettyCashShortageExpenseType = 'Petty Cash Shortage';

abstract class FinanceRemoteDataSource {
  // Expenses
  Future<List<ExpenseModel>> getAllExpenses();
  /// Paginated fetch. Pass [cursor] from the previous page's last doc.
  /// Returns at most [pageSize] results (default 150).
  Future<(List<ExpenseModel>, DocumentSnapshot?)> getExpensesPage({
    DocumentSnapshot? cursor,
    int pageSize = 150,
  });

  /// Expenses that are committed but not yet posted to a wallet
  /// (status pending / approved). Used to project future balances.
  Future<List<ExpenseModel>> getOutstandingExpenses();
  Future<List<ExpenseModel>> getExpensesByDateRange(DateTime start, DateTime end);
  Future<List<ExpenseModel>> getExpensesByAccount(String fundAccountId);
  Future<ExpenseModel?> getExpenseById(String id);
  Future<void> insertExpense(ExpenseModel expense);
  Future<void> updateExpense(ExpenseModel expense);
  Future<void> deleteExpense(String id);
  Future<String> generateReferenceNumber();
  Future<String> uploadReceipt(XFile file, String expenseId);

  Future<ExpenseModel> approveAndPostExpense({
    required String expenseId,
    required String actorName,
    required String actorUserId,
    required String actorRole,
    bool allowSelfApprove = false,
  });

  Future<ExpenseModel> rejectExpense({
    required String expenseId,
    required String actorName,
    required String actorUserId,
    required String reason,
  });

  Future<ExpenseModel> voidPaidExpense({
    required String expenseId,
    required String actorName,
    required String actorUserId,
    required String reason,
  });

  // Fund accounts
  Future<List<FundAccountModel>> getAllFundAccounts();
  Future<void> insertFundAccount(FundAccountModel account);
  Future<void> updateFundAccount(FundAccountModel account);

  /// Saves the grid order: each id in [orderedIds] gets its index as
  /// `sortOrder`.
  Future<void> updateFundAccountOrder(List<String> orderedIds);
  Future<void> deactivateFundAccount(String id);
  Future<void> deleteFundAccount(String id);

  // Fund transactions
  Future<FundTransactionModel?> getTransactionById(String id);
  Future<List<FundTransactionModel>> getTransactionsForAccount(String accountId);

  /// Every ledger row across all fund accounts, newest first (reports).
  Future<List<FundTransactionModel>> getAllTransactions();
  Future<FundTransactionModel> postFundMovement(PostFundRequest request);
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
  /// fund account (total balance unchanged).
  Future<void> transferBucket({
    required String fundAccountId,
    required double amountMajor,
    required FundBucket fromBucket,
    required FundBucket toBucket,
    required String performedBy,
    required String? performedByUserId,
  });

  // Petty cash + day lock
  Future<List<PettyCashSessionModel>> getPettyCashSessions(String accountId);
  Future<PettyCashSessionModel?> getOpenSession(String accountId);
  Future<void> openPettyCashSession(PettyCashSessionModel session);
  /// Closes the register in one transaction: records any Cash↔STC transfer,
  /// posts the count variance so the account equals what was counted, and
  /// stores the count on the session.
  Future<PettyCashSessionModel> closePettyCashSession(
      PettyCashCloseRequest request);

  /// Verifies and locks the day. For sessions whose variance was posted at
  /// closing, [resolution] says how a shortage is settled (salary recovery
  /// and/or write-off) or why an overage is accepted.
  ///
  /// When this clears the last earlier day still outstanding, today's
  /// register opens straight away and is returned; otherwise null.
  Future<PettyCashSessionModel?> verifyPettyCashSession({
    required String sessionId,
    required String verifiedBy,
    required String? verifiedByUserId,
    String? resolutionNotes,
    PettyCashResolution? resolution,
  });
  Future<FundAccountModel> getFundAccountById(String accountId);
  Future<String> uploadClosingSheet(XFile file, String sessionId);
  /// Every movement of the session window: money out, money in and
  /// Cash↔STC rebalances, each tagged with its [SessionMoneyDirection].
  Future<List<SessionExpenseItem>> getSessionMovements(PettyCashSessionEntity session);
  Future<LedgerDayTotals> getLedgerDayTotals(String accountId, DateTime day, {DateTime? sessionOpenedAt});
  Future<bool> isDayLocked(String fundAccountId, DateTime day);

  // Advances
  Future<List<CashAdvanceModel>> getCashAdvances({String? fundAccountId});
  Future<CashAdvanceModel> issueCashAdvance({
    required CashAdvanceModel advance,
  });
  Future<CashAdvanceModel> settleCashAdvance({
    required String advanceId,
    required double settleAmountMajor,
    required String actorName,
    required String actorUserId,
    required bool returnToFund,
    String? returnToAccountId,
    String? returnPaymentMethod,
    List<ExpenseEntity> spentExpenses = const [],
  });

  /// Closes outstanding advance as a loss. No cash returns to the fund
  /// (money already left when the advance was issued).
  Future<CashAdvanceModel> writeOffCashAdvance({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  });

  // Advance approval workflow: request → approve → issue. No money moves
  // until [issueApprovedCashAdvance].

  /// Records a request. Fills [CashAdvanceEntity.requestedBy] from the model.
  Future<CashAdvanceModel> requestCashAdvance({
    required CashAdvanceModel advance,
  });
  Future<CashAdvanceModel> approveCashAdvance({
    required String advanceId,
    required String actorName,
    required String actorUserId,
    String? actorEmployeeId,
    bool actorIsAdmin = false,
  });
  Future<CashAdvanceModel> rejectCashAdvance({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  });

  /// Withdraws a request, or an approval nobody collected.
  Future<CashAdvanceModel> cancelCashAdvance({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  });

  /// The cashier hands over the cash: the money leaves [fundAccountId] now.
  Future<CashAdvanceModel> issueApprovedCashAdvance({
    required String advanceId,
    required String fundAccountId,
    String? paymentMethod,
    required DateTime issuedAt,
    required String actorName,
    required String actorUserId,
    String? actorEmployeeId,
  });

  /// Asks an Admin to write off what is left on an open advance.
  Future<CashAdvanceModel> requestAdvanceWriteOff({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  });

  /// An Admin (not the one who asked) writes the advance off.
  Future<CashAdvanceModel> approveAdvanceWriteOff({
    required String advanceId,
    required String actorName,
    required String actorUserId,
  });
  Future<CashAdvanceModel> rejectAdvanceWriteOff({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  });

  // Salaries
  Future<List<SalaryStructureModel>> getSalaryStructures();
  Future<SalaryStructureModel> saveSalaryStructure(
    SalaryStructureModel structure,
  );
  Future<void> deleteSalaryStructure(String employeeId);

  Future<List<SalaryPaymentModel>> getSalaryPayments({String? period});

  /// Creates a pending salary row for every active salary structure that has
  /// no row for [period] yet. Rerunning the same month is a no-op.
  Future<List<SalaryPaymentModel>> generateSalaryRun({
    required String period,
    required String actorName,
    String? actorUserId,
  });

  /// Upsert of a pending salary row (amounts, deductions, notes). Always
  /// saved as pending; a finalized row must be reopened before it can change.
  Future<SalaryPaymentModel> saveSalaryPayment(SalaryPaymentModel payment);

  /// Locks [payment]'s amounts and fund account so it can be paid. The net
  /// and leave deduction are recomputed here, never trusted from the UI.
  Future<SalaryPaymentModel> finalizeSalaryPayment({
    required SalaryPaymentModel payment,
    required String actorName,
    String? actorUserId,
  });

  /// Sends a finalized (unpaid) row back to pending so its amounts can change.
  Future<SalaryPaymentModel> reopenSalaryPayment({
    required String paymentId,
    required String actorName,
    String? actorUserId,
  });

  /// Posts the net salary out of [fundAccountId] and marks the row paid.
  ///
  /// Enforces the same wallet rules as an expense payment (day locks, an open
  /// petty cash session, per-bucket balances), recovers any [advanceRecoveries]
  /// against the employee's cash advances, and mirrors the payment into the
  /// `expenses` collection so payroll appears in expense reports.
  Future<SalaryPaymentModel> paySalary({
    required String paymentId,
    required String fundAccountId,
    required String actorName,
    String? actorUserId,
    String paymentMethod = 'cash',
    Map<String, double> advanceRecoveries = const {},
  });

  Future<void> deleteSalaryPayment(String paymentId);

  /// Reverses a paid salary; the money goes back to the fund account.
  Future<SalaryPaymentModel> voidSalaryPayment({
    required String paymentId,
    required String reason,
    required String actorName,
    String? actorUserId,
  });

  // Policy
  Future<FinancePolicyEntity> getFinancePolicy();
  Future<void> saveFinancePolicy(FinancePolicyEntity policy);

  // Categories
  Future<List<ExpenseCategoryModel>> getExpenseCategories();
  Future<void> insertExpenseCategory(ExpenseCategoryModel category);
  Future<void> updateExpenseCategory(ExpenseCategoryModel category);
  Future<void> deleteExpenseCategory(String id);

  /// How many expenses (any status) are filed under [category], or under
  /// [type] within it when given. Names are matched as text, the way
  /// expenses store them.
  Future<int> countExpensesUsing({required String category, String? type});

  // Account Types
  Future<List<FundAccountTypeModel>> getFundAccountTypes();
  Future<void> insertFundAccountType(FundAccountTypeModel type);
  Future<void> updateFundAccountType(FundAccountTypeModel type);
  Future<void> deleteFundAccountType(String id);

  /// Development-only tool: wipes test data across all finance collections.
  Future<void> resetFinanceModuleData();
}

class FinanceRemoteDataSourceImpl implements FinanceRemoteDataSource {
  final FirebaseFirestore firestore;
  final FirebaseStorage storage;
  final _uuid = const Uuid();

  FinanceRemoteDataSourceImpl({
    required this.firestore,
    required this.storage,
  });

  CollectionReference<Map<String, dynamic>> get _expenses =>
      firestore.collection('expenses');
  CollectionReference<Map<String, dynamic>> get _accounts =>
      firestore.collection('fund_accounts');
  CollectionReference<Map<String, dynamic>> get _txs =>
      firestore.collection('fund_transactions');
  CollectionReference<Map<String, dynamic>> get _counters =>
      firestore.collection('counters');
  CollectionReference<Map<String, dynamic>> get _audit =>
      firestore.collection('finance_audit_log');
  CollectionReference<Map<String, dynamic>> get _dayLocks =>
      firestore.collection('finance_day_locks');
  CollectionReference<Map<String, dynamic>> get _advances =>
      firestore.collection('cash_advances');
  CollectionReference<Map<String, dynamic>> get _salaryStructures =>
      firestore.collection('salary_structures');
  CollectionReference<Map<String, dynamic>> get _salaryPayments =>
      firestore.collection('salary_payments');
  DocumentReference<Map<String, dynamic>> get _policyDoc =>
      firestore.collection('finance_settings').doc('policy');

  // ─── Concurrency guards ─────────────────────────────────────
  //
  // Several people work the finance module at once, each on their own
  // device. An action checks a record (its status, what is still owed) and
  // then writes, and someone else can act in between: both see "pending",
  // both pay. Two guards close that gap:
  //
  //  * [_writeIfStill] re-checks the record inside a transaction and writes
  //    only if it still passes. For actions that change one record at once.
  //  * [_claim] marks a record as being worked on, for actions that post to
  //    the ledger in several steps (pay a salary, issue an advance). A
  //    second attempt finds the mark and stops instead of paying twice.

  /// Field holding a [_claim]: `{id, by, action, at}`.
  static const _claimField = 'processing';

  /// A claim older than this is treated as abandoned (the browser closed
  /// mid-way), so the record does not stay blocked.
  static const _claimTtl = Duration(minutes: 3);

  /// Who holds the live claim on [data], or null when nobody does.
  String? _claimHolder(Map<String, dynamic>? data, {String? except}) {
    final claim = data?[_claimField];
    if (claim is! Map) return null;
    if (except != null && claim['id'] == except) return null;
    final at = DateTime.tryParse('${claim['at'] ?? ''}');
    if (at == null || DateTime.now().difference(at) > _claimTtl) return null;
    final by = '${claim['by'] ?? ''}'.trim();
    return by.isEmpty ? 'Someone else' : by;
  }

  /// Re-reads [ref] in a transaction and runs [write] only when nobody holds
  /// a claim on it (other than [ownClaim]) and [conflict] finds nothing
  /// wrong with the fresh data. [conflict] gets null when the document does
  /// not exist, and returns the message to show, or null to go ahead.
  Future<void> _writeIfStill(
    DocumentReference<Map<String, dynamic>> ref, {
    required String? Function(Map<String, dynamic>? data) conflict,
    required void Function(Transaction txn, Map<String, dynamic>? data) write,
    String? ownClaim,
  }) async {
    // On Flutter web an error thrown inside runTransaction loses its
    // message, so the transaction returns the problem ('' when none) and it
    // is thrown out here.
    final problem = await firestore.runTransaction<String>((txn) async {
      final snap = await txn.get(ref);
      final data = snap.exists ? snap.data() : null;
      final holder = _claimHolder(data, except: ownClaim);
      if (holder != null) {
        return '$holder is working on this right now. '
            'Wait a moment, then try again.';
      }
      final issue = conflict(data);
      if (issue != null) return issue;
      write(txn, data);
      return '';
    });
    if (problem.isNotEmpty) throw StateError(problem);
  }

  /// Marks [ref] as being worked on by [actorName] for [action], once
  /// [conflict] passes on a fresh read (see [_writeIfStill]). Returns the
  /// claim id: hand it to [_release] in a `finally`.
  Future<String> _claim(
    DocumentReference<Map<String, dynamic>> ref, {
    required String action,
    required String actorName,
    required String? Function(Map<String, dynamic>? data) conflict,
  }) async {
    final id = _uuid.v4();
    await _writeIfStill(
      ref,
      conflict: conflict,
      write: (txn, _) => txn.update(ref, {
        _claimField: {
          'id': id,
          'by': actorName,
          'action': action,
          'at': DateTime.now().toIso8601String(),
        },
      }),
    );
    return id;
  }

  /// Removes claim [claimId] from [ref], if it is still there.
  Future<void> _release(
    DocumentReference<Map<String, dynamic>> ref,
    String claimId,
  ) async {
    try {
      await firestore.runTransaction<String>((txn) async {
        final snap = await txn.get(ref);
        final claim = snap.data()?[_claimField];
        if (claim is Map && claim['id'] == claimId) {
          txn.update(ref, {_claimField: FieldValue.delete()});
        }
        return '';
      });
    } catch (e) {
      // The claim lapses on its own after [_claimTtl].
      debugPrint('Could not release claim on ${ref.path}: $e');
    }
  }

  /// Message for a record another device changed after this one read it.
  static String _changedMeanwhile(String what, String nowStatus) =>
      'Someone else just changed this $what: it is now $nowStatus. '
      'Nothing was saved.';

  /// Last issued ledger number for `fund_transactions` (TXN-xxxxx).
  DocumentReference<Map<String, dynamic>> get _txReferenceCounter =>
      _counters.doc('fund_transaction_reference');

  /// Reserves [count] consecutive ledger numbers (`TXN-10001`, ...) inside
  /// [txn], so a ledger row and its number commit or fail together.
  /// Firestore needs every read before the first write, so call this after
  /// the transaction's other reads and before any `txn.set`/`txn.update`.
  Future<List<String>> _reserveTxReferences(Transaction txn,
      [int count = 1]) async {
    final snap = await txn.get(_txReferenceCounter);
    final last = (snap.data()?['value'] as num?)?.toInt() ?? 10000;
    txn.set(_txReferenceCounter, {'value': last + count},
        SetOptions(merge: true));
    return [for (var i = 1; i <= count; i++) 'TXN-${last + i}'];
  }

  // ─── Expenses ───────────────────────────────────────────────

  @override
  Future<List<ExpenseModel>> getAllExpenses() async {
    // Unbounded fetch — use getExpensesPage() for large datasets.
    final snapshot = await _expenses.orderBy('date', descending: true).get();
    return snapshot.docs.map((d) => ExpenseModel.fromJson(d.data())).toList();
  }

  @override
  Future<(List<ExpenseModel>, DocumentSnapshot?)> getExpensesPage({
    DocumentSnapshot? cursor,
    int pageSize = 150,
  }) async {
    Query<Map<String, dynamic>> q = _expenses
        .orderBy('date', descending: true)
        .limit(pageSize);
    if (cursor != null) {
      q = q.startAfterDocument(cursor);
    }
    final snapshot = await q.get();
    final docs = snapshot.docs
        .map((d) => ExpenseModel.fromJson(d.data()))
        .toList();
    final lastDoc = snapshot.docs.isNotEmpty ? snapshot.docs.last : null;
    return (docs, lastDoc);
  }

  @override
  Future<List<ExpenseModel>> getOutstandingExpenses() async {
    // Single-field `whereIn` — no composite index required. Sorting happens
    // client-side so this keeps working without a Firestore index deploy.
    final snapshot = await _expenses
        .where('status', whereIn: [
          ExpenseStatus.pending.name,
          ExpenseStatus.approved.name,
        ])
        .get();
    final docs = snapshot.docs
        .map((d) => ExpenseModel.fromJson(d.data()))
        .toList();
    docs.sort((a, b) => b.date.compareTo(a.date));
    return docs;
  }

  @override
  Future<List<ExpenseModel>> getExpensesByDateRange(
    DateTime start,
    DateTime end,
  ) async {
    final snapshot = await _expenses
        .where('date', isGreaterThanOrEqualTo: start.toIso8601String())
        .where('date', isLessThanOrEqualTo: end.toIso8601String())
        .orderBy('date', descending: true)
        .get();
    return snapshot.docs.map((d) => ExpenseModel.fromJson(d.data())).toList();
  }

  @override
  Future<List<ExpenseModel>> getExpensesByAccount(String fundAccountId) async {
    // Equality-only query (no composite index required); sort client-side.
    final snapshot = await _expenses
        .where('fundAccountId', isEqualTo: fundAccountId)
        .get();
    final list =
        snapshot.docs.map((d) => ExpenseModel.fromJson(d.data())).toList();
    list.sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  @override
  Future<ExpenseModel?> getExpenseById(String id) async {
    final doc = await _expenses.doc(id).get();
    if (!doc.exists || doc.data() == null) return null;
    return ExpenseModel.fromJson(doc.data()!);
  }

  @override
  Future<void> insertExpense(ExpenseModel expense) async {
    final data = expense.toJson();
    data['amountMinor'] = expense.resolvedAmountMinor;
    await _expenses.doc(expense.id).set(data);
    await _writeAudit(
      action: 'expense.insert',
      entityType: 'expense',
      entityId: expense.id,
      actorUserId: expense.submittedByUserId,
      actorName: expense.submittedBy,
      detail: expense.referenceNumber,
    );
  }

  @override
  Future<void> updateExpense(ExpenseModel expense) async {
    // Only drafts and pending expenses can change. Checked again at the
    // moment of writing, in case someone approved it meanwhile.
    final ref = _expenses.doc(expense.id);
    await _writeIfStill(
      ref,
      conflict: (data) {
        if (data == null) return null;
        final status = ExpenseModel.fromJson(data).status;
        if (status.canEdit) return null;
        return 'This expense is ${status.displayName.toLowerCase()} now, so '
            'it can no longer be edited. Void or reverse it instead.';
      },
      write: (txn, _) => txn.set(
        ref,
        _stripNulls(expense.toJson()),
        SetOptions(merge: true),
      ),
    );
  }

  @override
  Future<void> deleteExpense(String id) async {
    final existing = await getExpenseById(id);
    if (existing == null) return;
    if (!existing.status.canHardDelete) {
      throw StateError(
        'Cannot delete posted/closed expense. Void it instead.',
      );
    }
    // Deleting an expense someone is approving right now would leave its
    // ledger payment behind, so the status is checked again as it goes.
    final ref = _expenses.doc(id);
    await _writeIfStill(
      ref,
      conflict: (data) {
        if (data == null) return null;
        final status = ExpenseModel.fromJson(data).status;
        if (status.canHardDelete) return null;
        return _changedMeanwhile('expense', status.displayName.toLowerCase());
      },
      write: (txn, data) {
        if (data != null) txn.delete(ref);
      },
    );
    await _writeAudit(
      action: 'expense.delete_draft',
      entityType: 'expense',
      entityId: id,
      actorName: 'system',
      detail: existing.referenceNumber,
    );
  }

  @override
  Future<String> generateReferenceNumber() async {
    final counterRef = _counters.doc('expense_reference');
    return firestore.runTransaction((txn) async {
      final snap = await txn.get(counterRef);
      int next = 10001;
      if (snap.exists) {
        next = ((snap.data()?['value'] as num?)?.toInt() ?? 10000) + 1;
      }
      txn.set(counterRef, {'value': next}, SetOptions(merge: true));
      return '#$next';
    });
  }

  @override
  Future<String> uploadReceipt(XFile file, String expenseId) async {
    final ext = file.name.split('.').last;
    final ref = storage.ref(
      'expenses/$expenseId/receipt_${DateTime.now().millisecondsSinceEpoch}.$ext',
    );
    final bytes = await file.readAsBytes();
    final metadata = SettableMetadata(contentType: _getMimeType(ext));
    await trackUpload(ref.putData(bytes, metadata), label: 'receipt');
    return ref.getDownloadURL();
  }

  @override
  Future<ExpenseModel> approveAndPostExpense({
    required String expenseId,
    required String actorName,
    required String actorUserId,
    required String actorRole,
    bool allowSelfApprove = false,
  }) async {
    // Validate OUTSIDE the transaction so Flutter web surfaces real messages
    // (exceptions inside runTransaction become "Dart exception thrown…").
    final policy = await getFinancePolicy();
    final existing = await getExpenseById(expenseId);
    if (existing == null) {
      throw StateError('Expense not found');
    }
    if (existing.status == ExpenseStatus.paid) {
      return existing;
    }
    if (existing.status != ExpenseStatus.pending &&
        existing.status != ExpenseStatus.approved) {
      throw StateError(
        'Expense cannot be paid from status ${existing.status.name}',
      );
    }
    if (policy.blockSelfApprove &&
        !allowSelfApprove &&
        existing.submittedByUserId != null &&
        existing.submittedByUserId == actorUserId &&
        actorUserId.isNotEmpty) {
      throw StateError('Cannot approve your own expense');
    }
    if (policy.multiLevelApprovalEnabled && policy.approvalChain.isNotEmpty) {
      final stage = policy.stageForAmount(existing.amount);
      if (stage != null &&
          !stage.isUserAuthorized(actorRole.toLowerCase(), actorUserId) &&
          !allowSelfApprove) {
        throw StateError(
          'Approval for ${existing.amount} SAR requires "${stage.name}". Your account is not authorized for this stage.',
        );
      }
    } else if (!policy.canApproveAmount(actorRole, existing.amount) &&
        !allowSelfApprove) {
      final limit = policy.limitForRole(actorRole);
      throw StateError(
        'Amount ${existing.amount} exceeds your approval limit'
        '${limit != null ? ' ($limit)' : ''}. Your role: $actorRole',
      );
    }
    _assertExpensePolicy(
      existing,
      policy,
      accountRequiresReceipt:
          await _accountRequiresReceipt(existing.fundAccountId),
    );

    if (!existing.isNonWallet && existing.fundAccountId.isNotEmpty) {
      // The cash leaves when the expense is approved, so the ledger row is
      // posted today. Check today's lock, not the receipt date: an old
      // receipt whose day is already verified is paid from today's register.
      final postingDay = DateTime.now();
      final results = await Future.wait([
        isDayLocked(existing.fundAccountId, postingDay),
        _accounts.doc(existing.fundAccountId).get(),
      ]);
      final dayLocked = results[0] as bool;
      final accSnap = results[1] as DocumentSnapshot<Map<String, dynamic>>;

      if (dayLocked) {
        throw StateError(
          'Today (${DayLockEntity.dayKeyFrom(postingDay)}) is already locked '
          'for this fund account after petty cash verification, so nothing '
          'can be paid from it today.',
        );
      }
      if (!accSnap.exists || accSnap.data() == null) {
        throw StateError(
          'Fund account not found (${existing.fundAccountId}). '
          'Pick a valid wallet on the expense.',
        );
      }
      final account = FundAccountModel.fromJson(accSnap.data()!);
      if (!account.isActive) {
        throw StateError('Fund account is inactive');
      }
      if (account.type == FundAccountType.pettyCash) {
        final openSession = await getOpenSession(account.id);
        if (openSession == null) {
          throw StateError(
            'Cannot pay from Petty Cash account "${account.name}" because no petty cash session is currently open. '
            'Please open a session first in the Petty Cash tab.',
          );
        }
      }
      final amountMinor = existing.resolvedAmountMinor;
      final amountMajor = amountMinor / 100.0;
      final balAfterMinor = account.currentBalanceMinor - amountMinor;
      if (balAfterMinor < 0) {
        throw StateError(
          'Insufficient fund balance '
          '(have ${account.currentBalance.toStringAsFixed(2)}, '
          'need ${amountMajor.toStringAsFixed(2)} ${existing.currency})',
        );
      }
      final bucket = _resolvePaymentBucket(
        paymentMethod: existing.paymentMethod,
        cashBalance: account.cashBalance,
        stcPayBalance: account.stcPayBalance,
      );
      if (bucket == FundBucket.cash &&
          account.cashBalance + 1e-9 < amountMajor) {
        throw StateError(
          'Insufficient cash balance '
          '(have ${account.cashBalance.toStringAsFixed(2)}, '
          'need ${amountMajor.toStringAsFixed(2)}). '
          'Deposit cash into this wallet first, or use STC Pay.',
        );
      }
      if (bucket == FundBucket.stcPay &&
          account.stcPayBalance + 1e-9 < amountMajor) {
        throw StateError(
          'Insufficient STC Pay balance '
          '(have ${account.stcPayBalance.toStringAsFixed(2)}, '
          'need ${amountMajor.toStringAsFixed(2)})',
        );
      }
    }

    try {
      final result = await firestore.runTransaction((txn) async {
        final expRef = _expenses.doc(expenseId);
        final expSnap = await txn.get(expRef);
        if (!expSnap.exists || expSnap.data() == null) {
          throw Exception('Expense not found');
        }
        final expense = ExpenseModel.fromJson(expSnap.data()!);

        if (expense.status == ExpenseStatus.paid) {
          return expense;
        }
        if (expense.status != ExpenseStatus.pending &&
            expense.status != ExpenseStatus.approved) {
          throw Exception(
            'Expense status changed to ${expense.status.name}',
          );
        }

        final now = DateTime.now();
        String? ledgerId;
        double? balAfter;
        int? balAfterMinor;

        if (!expense.isNonWallet && expense.fundAccountId.isNotEmpty) {
          // Same rule as the pre-check: the posting day (today) must be open.
          final lockId = DayLockEntity.lockId(expense.fundAccountId, now);
          final lockSnap = await txn.get(_dayLocks.doc(lockId));
          if (lockSnap.exists) {
            throw Exception('Day was locked during approve');
          }

          final accountRef = _accounts.doc(expense.fundAccountId);
          final accSnap = await txn.get(accountRef);
          if (!accSnap.exists || accSnap.data() == null) {
            throw Exception('Fund account not found');
          }
          final account = FundAccountModel.fromJson(accSnap.data()!);
          if (!account.isActive) {
            throw Exception('Fund account is inactive');
          }

          final amountMinor = expense.resolvedAmountMinor;
          final amountMajor = amountMinor / 100.0;
          final balBeforeMinor = account.currentBalanceMinor;
          balAfterMinor = balBeforeMinor - amountMinor;
          if (balAfterMinor < 0) {
            throw Exception('Insufficient fund balance');
          }

          final bucket = _resolvePaymentBucket(
            paymentMethod: expense.paymentMethod,
            cashBalance: account.cashBalance,
            stcPayBalance: account.stcPayBalance,
          );
          double cash = account.cashBalance;
          double stc = account.stcPayBalance;
          if (bucket == FundBucket.cash) {
            if (cash + 1e-9 < amountMajor) {
              throw Exception('Insufficient cash balance');
            }
            cash -= amountMajor;
          } else if (bucket == FundBucket.stcPay) {
            if (stc + 1e-9 < amountMajor) {
              throw Exception('Insufficient STC Pay balance');
            }
            stc -= amountMajor;
          } else {
            // FundBucket.total: deduct from cash first, then remainder from STC Pay
            if (cash >= amountMajor) {
              cash -= amountMajor;
            } else {
              final rem = amountMajor - cash;
              cash = 0;
              stc = (stc - rem).clamp(0.0, double.infinity);
            }
          }

          ledgerId = _uuid.v4();
          final ledgerRef = (await _reserveTxReferences(txn)).single;
          final balBefore = balBeforeMinor / 100.0;
          balAfter = balAfterMinor / 100.0;

          final tx = FundTransactionModel(
            id: ledgerId,
            referenceNumber: ledgerRef,
            fundAccountId: expense.fundAccountId,
            type: FundTransactionType.expensePayment,
            amount: amountMajor,
            amountMinor: amountMinor,
            currency: expense.currency,
            description:
                'Payment ${expense.referenceNumber} — ${expense.expenseType}',
            referenceExpenseId: expense.id,
            performedBy: actorName,
            performedByUserId: actorUserId,
            date: now,
            createdAt: now,
            balanceBefore: balBefore,
            balanceAfter: balAfter,
            bucket: bucket,
          );

          // set() allows full document; update() rejects null fields on web.
          txn.set(_txs.doc(ledgerId), _stripNulls(tx.toJson()));
          final cashMinor = ((cash < 0 ? 0.0 : cash) * 100).round();
          final stcMinor = ((stc < 0 ? 0.0 : stc) * 100).round();
          txn.update(accountRef, {
            'currentBalanceMinor': balAfterMinor,
            'cashBalanceMinor': cashMinor,
            'stcPayBalanceMinor': stcMinor,
            'currentBalance': balAfter,
            'cashBalance': cash < 0 ? 0.0 : cash,
            'stcPayBalance': stc < 0 ? 0.0 : stc,
          });
        }

        final updated = expense.copyWith(
          status: expense.isNonWallet
              ? ExpenseStatus.approved
              : ExpenseStatus.paid,
          approvedBy: actorName,
          approvedByUserId: actorUserId,
          approvedAt: expense.approvedAt ?? now,
          paidBy: expense.isNonWallet ? null : actorName,
          paidByUserId: expense.isNonWallet ? null : actorUserId,
          paidAt: expense.isNonWallet ? null : now,
          ledgerEntryId: ledgerId,
          balanceAfter: expense.isNonWallet ? null : balAfter,
          balanceAfterMinor: expense.isNonWallet ? null : balAfterMinor,
          updatedAt: now,
          amountMinor: expense.resolvedAmountMinor,
        );

        // Merge set so null fields are not sent as invalid update values.
        txn.set(
          expRef,
          _stripNulls(ExpenseModel.fromEntity(updated).toJson()),
          SetOptions(merge: true),
        );
        return ExpenseModel.fromEntity(updated);
      });

      // Non-blocking audit log so response returns immediately to UI
      unawaited(
        _writeAudit(
          action: result.isNonWallet
              ? 'expense.approve'
              : 'expense.approve_and_post',
          entityType: 'expense',
          entityId: expenseId,
          actorUserId: actorUserId,
          actorName: actorName,
          detail: result.referenceNumber,
        ),
      );
      return result;
    } catch (e) {
      throw StateError(_unwrapFirebaseError(e));
    }
  }

  @override
  Future<ExpenseModel> rejectExpense({
    required String expenseId,
    required String actorName,
    required String actorUserId,
    required String reason,
  }) async {
    final existing = await getExpenseById(expenseId);
    if (existing == null) throw StateError('Expense not found');
    if (!existing.status.canReject) {
      throw StateError('Cannot reject expense in status ${existing.status.name}');
    }
    final now = DateTime.now();
    final updated = existing.copyWith(
      status: ExpenseStatus.rejected,
      approvedBy: actorName,
      approvedByUserId: actorUserId,
      approvedAt: now,
      rejectionReason: reason,
      updatedAt: now,
    );
    final ref = _expenses.doc(expenseId);
    await _writeIfStill(
      ref,
      conflict: (data) {
        if (data == null) return 'Expense not found';
        final status = ExpenseModel.fromJson(data).status;
        if (status.canReject) return null;
        return _changedMeanwhile('expense', status.displayName.toLowerCase());
      },
      write: (txn, _) =>
          txn.update(ref, ExpenseModel.fromEntity(updated).toJson()),
    );
    await _writeAudit(
      action: 'expense.reject',
      entityType: 'expense',
      entityId: expenseId,
      actorUserId: actorUserId,
      actorName: actorName,
      detail: reason,
    );
    return ExpenseModel.fromEntity(updated);
  }

  @override
  Future<ExpenseModel> voidPaidExpense({
    required String expenseId,
    required String actorName,
    required String actorUserId,
    required String reason,
  }) async {
    return firestore.runTransaction((txn) async {
      final expRef = _expenses.doc(expenseId);
      final expSnap = await txn.get(expRef);
      if (!expSnap.exists || expSnap.data() == null) {
        throw StateError('Expense not found');
      }
      final expense = ExpenseModel.fromJson(expSnap.data()!);
      if (expense.status == ExpenseStatus.voided) return expense;
      if (!expense.status.canVoid) {
        throw StateError('Only paid expenses can be voided');
      }
      // Payroll mirrors are owned by the salary record — voiding here alone
      // would refund the wallet while the salary still reads as paid.
      if (expense.salaryPaymentId != null &&
          expense.salaryPaymentId!.isNotEmpty) {
        throw StateError(
          'This is a salary payment. Void it from the Salaries tab so the '
          'payroll record, the wallet and any advance recovery all reverse '
          'together.',
        );
      }

      final now = DateTime.now();
      String? reverseId;

      if (!expense.isNonWallet &&
          expense.fundAccountId.isNotEmpty &&
          expense.ledgerEntryId != null) {
        final accountRef = _accounts.doc(expense.fundAccountId);
        final accSnap = await txn.get(accountRef);
        if (!accSnap.exists || accSnap.data() == null) {
          throw StateError('Fund account not found');
        }
        final account = FundAccountModel.fromJson(accSnap.data()!);
        final amountMinor = expense.resolvedAmountMinor;
        final amountMajor = amountMinor / 100.0;
        final balBeforeMinor = account.currentBalanceMinor;
        final balAfterMinor = balBeforeMinor + amountMinor;
        final balBefore = balBeforeMinor / 100.0;
        final balAfter = balAfterMinor / 100.0;

        final bucket = _bucketFromPaymentMethod(expense.paymentMethod);
        double cash = account.cashBalance;
        double stc = account.stcPayBalance;
        if (bucket == FundBucket.cash) {
          cash += amountMajor;
        } else if (bucket == FundBucket.stcPay) {
          stc += amountMajor;
        }

        reverseId = _uuid.v4();
        final reverseRef = (await _reserveTxReferences(txn)).single;
        final tx = FundTransactionModel(
          id: reverseId,
          referenceNumber: reverseRef,
          fundAccountId: expense.fundAccountId,
          type: FundTransactionType.reversal,
          amount: amountMajor,
          amountMinor: amountMinor,
          currency: expense.currency,
          description: 'Void ${expense.referenceNumber}: $reason',
          referenceExpenseId: expense.id,
          reversesTransactionId: expense.ledgerEntryId,
          performedBy: actorName,
          performedByUserId: actorUserId,
          date: now,
          createdAt: now,
          balanceBefore: balBefore,
          balanceAfter: balAfter,
          bucket: bucket,
          auditNote: reason,
        );
        txn.set(_txs.doc(reverseId), tx.toJson());
        final cashMinor = ((cash < 0 ? 0.0 : cash) * 100).round();
        final stcMinor = ((stc < 0 ? 0.0 : stc) * 100).round();
        txn.update(accountRef, {
          'currentBalanceMinor': balAfterMinor,
          'cashBalanceMinor': cashMinor,
          'stcPayBalanceMinor': stcMinor,
          'currentBalance': balAfter,
          'cashBalance': cash,
          'stcPayBalance': stc,
        });
        if (expense.ledgerEntryId != null) {
          txn.update(_txs.doc(expense.ledgerEntryId!), {'isReversed': true});
        }
      }

      final updated = expense.copyWith(
        status: ExpenseStatus.voided,
        voidedBy: actorName,
        voidedByUserId: actorUserId,
        voidedAt: now,
        voidReason: reason,
        reverseLedgerEntryId: reverseId,
        updatedAt: now,
      );
      txn.update(expRef, ExpenseModel.fromEntity(updated).toJson());
      return ExpenseModel.fromEntity(updated);
    }).then((result) async {
      await _writeAudit(
        action: 'expense.void',
        entityType: 'expense',
        entityId: expenseId,
        actorUserId: actorUserId,
        actorName: actorName,
        detail: reason,
      );
      return result;
    });
  }

  // ─── Fund accounts ──────────────────────────────────────────

  @override
  Future<List<FundAccountModel>> getAllFundAccounts() async {
    final snapshot = await _accounts.orderBy('name').get();
    return snapshot.docs
        .map((d) => FundAccountModel.fromJson(d.data()))
        .toList();
  }

  @override
  Future<void> insertFundAccount(FundAccountModel account) async {
    await _accounts.doc(account.id).set(account.toJson());
  }

  @override
  Future<void> updateFundAccount(FundAccountModel account) async {
    // Do not allow clients to overwrite balances via this path.
    // Both legacy double fields and new int minor fields are stripped.
    final data = account.toJson();
    data.remove('currentBalance');
    data.remove('cashBalance');
    data.remove('stcPayBalance');
    data.remove('currentBalanceMinor');
    data.remove('cashBalanceMinor');
    data.remove('stcPayBalanceMinor');
    // An account's type is fixed once it is created: sessions, closing rules
    // and reports all depend on it, and changing it midway left old petty
    // cash registers open under the wrong rules.
    data.remove('type');
    data.remove('accountTypeId');
    data.remove('accountTypeName');
    await _accounts.doc(account.id).update(data);
  }

  @override
  Future<void> updateFundAccountOrder(List<String> orderedIds) async {
    final batch = firestore.batch();
    for (var i = 0; i < orderedIds.length; i++) {
      batch.update(_accounts.doc(orderedIds[i]), {'sortOrder': i});
    }
    await batch.commit();
  }

  @override
  Future<void> deactivateFundAccount(String id) async {
    await _accounts.doc(id).update({'isActive': false});
  }

  @override
  Future<void> deleteFundAccount(String id) async {
    final accSnap = await _accounts.doc(id).get();
    if (!accSnap.exists || accSnap.data() == null) return;
    final account = FundAccountModel.fromJson(accSnap.data()!);

    if (account.currentBalanceMinor > 0) {
      throw StateError(
        'Cannot close account "${account.name}" with an active balance of ${account.currentBalance.toStringAsFixed(2)} ${account.currency}. Please transfer or withdraw all funds first.',
      );
    }

    // Soft-delete only: deactivate. Hard delete blocked for posted history.
    final txs = await _txs.where('fundAccountId', isEqualTo: id).limit(1).get();
    if (txs.docs.isNotEmpty) {
      await deactivateFundAccount(id);
      return;
    }
    await _accounts.doc(id).delete();
  }

  // ─── Fund transactions ──────────────────────────────────────

  @override
  Future<FundTransactionModel?> getTransactionById(String id) async {
    final doc = await _txs.doc(id).get();
    if (!doc.exists || doc.data() == null) return null;
    return FundTransactionModel.fromJson(doc.data()!);
  }

  @override
  Future<List<FundTransactionModel>> getTransactionsForAccount(
    String accountId,
  ) async {
    // Equality-only query so approve/UI works without waiting for composite
    // index deploy. Optional index still speeds large accounts later.
    final snapshot =
        await _txs.where('fundAccountId', isEqualTo: accountId).get();
    final list = snapshot.docs
        .map((d) => FundTransactionModel.fromJson(d.data()))
        .toList();
    list.sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  @override
  Future<List<FundTransactionModel>> getAllTransactions() async {
    // Unfiltered on purpose: reports need the full history for opening
    // balances, and filtering client-side also covers legacy rows whose
    // `date` is not an ISO string.
    final snapshot = await _txs.get();
    final list = snapshot.docs
        .map((d) => FundTransactionModel.fromJson(d.data()))
        .toList();
    list.sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  @override
  Future<FundTransactionModel> postFundMovement(PostFundRequest request) async {
    if (request.amountMajor <= 0) {
      throw ArgumentError('Amount must be positive');
    }
    final movementDate = request.date ?? DateTime.now();
    await _throwIfDayLocked(request.fundAccountId, movementDate);

    return firestore.runTransaction((txn) async {
      final accountRef = _accounts.doc(request.fundAccountId);
      final accSnap = await txn.get(accountRef);
      if (!accSnap.exists || accSnap.data() == null) {
        throw StateError('Fund account not found');
      }
      final account = FundAccountModel.fromJson(accSnap.data()!);
      if (!account.isActive) {
        throw StateError('Fund account is inactive');
      }

      final amountMinor = (request.amountMajor * 100).round();
      final amountMajor = amountMinor / 100.0;
      final balBeforeMinor = account.currentBalanceMinor;
      final deltaMinor = request.credit ? amountMinor : -amountMinor;
      final balAfterMinor = balBeforeMinor + deltaMinor;
      if (balAfterMinor < 0) {
        throw StateError('Insufficient fund balance');
      }

      double cash = account.cashBalance;
      double stc = account.stcPayBalance;

      if (request.cashDeltaMajor != null) {
        cash += request.cashDeltaMajor!;
        if (cash < -1e-9) throw StateError('Insufficient cash balance');
      } else if (request.bucket == FundBucket.cash) {
        cash += request.credit ? amountMajor : -amountMajor;
        if (cash < -1e-9) throw StateError('Insufficient cash balance');
      }

      if (request.stcPayDeltaMajor != null) {
        stc += request.stcPayDeltaMajor!;
        if (stc < -1e-9) throw StateError('Insufficient STC Pay balance');
      } else if (request.bucket == FundBucket.stcPay) {
        stc += request.credit ? amountMajor : -amountMajor;
        if (stc < -1e-9) throw StateError('Insufficient STC Pay balance');
      }

      // If bucket is FundBucket.total and neither cashDelta nor stcPayDelta was explicitly set:
      if (request.cashDeltaMajor == null &&
          request.stcPayDeltaMajor == null &&
          (request.bucket == FundBucket.total ||
              (request.bucket != FundBucket.cash &&
                  request.bucket != FundBucket.stcPay))) {
        if (request.credit) {
          // Default incoming money to cash bucket
          cash += amountMajor;
        } else {
          // Outgoing money: deduct from cash first, then remainder from STC
          if (cash >= amountMajor) {
            cash -= amountMajor;
          } else {
            final remainder = amountMajor - cash;
            cash = 0;
            stc = (stc - remainder).clamp(0.0, double.infinity);
          }
        }
      }

      if (cash < 0) cash = 0;
      if (stc < 0) stc = 0;

      final balBefore = balBeforeMinor / 100.0;
      final balAfter = balAfterMinor / 100.0;
      final id = _uuid.v4();
      final txRef = (await _reserveTxReferences(txn)).single;

      final tx = FundTransactionModel(
        id: id,
        referenceNumber: txRef,
        fundAccountId: request.fundAccountId,
        type: request.type,
        amount: amountMajor,
        amountMinor: amountMinor,
        currency: request.currency,
        description: request.description,
        referenceExpenseId: request.referenceExpenseId,
        transferToAccountId: request.transferToAccountId,
        transferPairId: request.transferPairId,
        reversesTransactionId: request.reversesTransactionId,
        performedBy: request.performedBy,
        performedByUserId: request.performedByUserId,
        date: movementDate,
        createdAt: DateTime.now(),
        balanceBefore: balBefore,
        balanceAfter: balAfter,
        bucket: request.bucket,
        auditNote: request.auditNote,
      );

      txn.set(_txs.doc(id), tx.toJson());
      final cashMinor = ((cash < 0 ? 0.0 : cash) * 100).round();
      final stcMinor = ((stc < 0 ? 0.0 : stc) * 100).round();
      txn.update(accountRef, {
        'currentBalanceMinor': balAfterMinor,
        'cashBalanceMinor': cashMinor,
        'stcPayBalanceMinor': stcMinor,
        'currentBalance': balAfter,
        'cashBalance': cash,
        'stcPayBalance': stc,
      });
      return tx;
    });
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
    if (fromAccountId == toAccountId) {
      throw ArgumentError('Cannot transfer to the same account');
    }
    final now = DateTime.now();
    await _throwIfDayLocked(fromAccountId, now);
    await _throwIfDayLocked(toAccountId, now);
    final pairId = _uuid.v4();
    await firestore.runTransaction((txn) async {
      final fromRef = _accounts.doc(fromAccountId);
      final toRef = _accounts.doc(toAccountId);
      final fromSnap = await txn.get(fromRef);
      final toSnap = await txn.get(toRef);
      if (!fromSnap.exists || fromSnap.data() == null) {
        throw StateError('Source account not found');
      }
      if (!toSnap.exists || toSnap.data() == null) {
        throw StateError('Destination account not found');
      }
      final from = FundAccountModel.fromJson(fromSnap.data()!);
      final to = FundAccountModel.fromJson(toSnap.data()!);
      if (!from.isActive || !to.isActive) {
        throw StateError('Both accounts must be active');
      }

      final amountMinor = (amountMajor * 100).round();
      final amount = amountMinor / 100.0;
      final fromBeforeM = from.currentBalanceMinor;
      final toBeforeM = to.currentBalanceMinor;
      if (fromBeforeM < amountMinor) {
        throw StateError('Insufficient balance on source account');
      }
      final fromAfterM = fromBeforeM - amountMinor;
      final toAfterM = toBeforeM + amountMinor;

      double fromCash = from.cashBalance;
      double fromStc = from.stcPayBalance;
      double toCash = to.cashBalance;
      double toStc = to.stcPayBalance;

      if (from.isPettyCash) {
        if (fromBucket == FundBucket.cash) {
          if (fromCash + 1e-9 < amount) throw StateError('Insufficient Physical Cash balance on source account');
          fromCash -= amount;
        } else if (fromBucket == FundBucket.stcPay) {
          if (fromStc + 1e-9 < amount) throw StateError('Insufficient STC Pay balance on source account');
          fromStc -= amount;
        } else {
          if (fromCash >= amount) {
            fromCash -= amount;
          } else if (fromStc >= amount) {
            fromStc -= amount;
          } else {
            fromCash = (fromCash - amount).clamp(0.0, double.infinity);
          }
        }
      } else {
        if (fromBucket == FundBucket.cash) {
          fromCash -= amount;
        } else if (fromBucket == FundBucket.stcPay) {
          fromStc -= amount;
        }
      }

      if (to.isPettyCash) {
        if (toBucket == FundBucket.stcPay) {
          toStc += amount;
        } else {
          toCash += amount;
        }
      } else {
        if (toBucket == FundBucket.cash) {
          toCash += amount;
        } else if (toBucket == FundBucket.stcPay) {
          toStc += amount;
        }
      }

      final now = DateTime.now();
      final outId = _uuid.v4();
      final inId = _uuid.v4();
      final pairRefs = await _reserveTxReferences(txn, 2);

      final outTx = FundTransactionModel(
        id: outId,
        referenceNumber: pairRefs[0],
        fundAccountId: fromAccountId,
        type: FundTransactionType.transfer,
        amount: amount,
        amountMinor: amountMinor,
        currency: currency,
        description: 'Transfer out → ${to.name}: $description',
        transferToAccountId: toAccountId,
        transferPairId: pairId,
        performedBy: performedBy,
        performedByUserId: performedByUserId,
        date: now,
        createdAt: now,
        balanceBefore: fromBeforeM / 100.0,
        balanceAfter: fromAfterM / 100.0,
        bucket: fromBucket,
      );
      final inTx = FundTransactionModel(
        id: inId,
        referenceNumber: pairRefs[1],
        fundAccountId: toAccountId,
        type: FundTransactionType.transfer,
        amount: amount,
        amountMinor: amountMinor,
        currency: currency,
        description: 'Transfer in ← ${from.name}: $description',
        transferToAccountId: fromAccountId,
        transferPairId: pairId,
        performedBy: performedBy,
        performedByUserId: performedByUserId,
        date: now,
        createdAt: now,
        balanceBefore: toBeforeM / 100.0,
        balanceAfter: toAfterM / 100.0,
        bucket: toBucket,
      );

      txn.set(_txs.doc(outId), outTx.toJson());
      txn.set(_txs.doc(inId), inTx.toJson());
      final fromCashMinor = ((fromCash < 0 ? 0.0 : fromCash) * 100).round();
      final fromStcMinor = ((fromStc < 0 ? 0.0 : fromStc) * 100).round();
      final toCashMinor = ((toCash < 0 ? 0.0 : toCash) * 100).round();
      final toStcMinor = ((toStc < 0 ? 0.0 : toStc) * 100).round();
      txn.update(fromRef, {
        'currentBalanceMinor': fromAfterM,
        'cashBalanceMinor': fromCashMinor,
        'stcPayBalanceMinor': fromStcMinor,
        'currentBalance': fromAfterM / 100.0,
        'cashBalance': fromCash < 0 ? 0.0 : fromCash,
        'stcPayBalance': fromStc < 0 ? 0.0 : fromStc,
      });
      txn.update(toRef, {
        'currentBalanceMinor': toAfterM,
        'cashBalanceMinor': toCashMinor,
        'stcPayBalanceMinor': toStcMinor,
        'currentBalance': toAfterM / 100.0,
        'cashBalance': toCash < 0 ? 0.0 : toCash,
        'stcPayBalance': toStc < 0 ? 0.0 : toStc,
      });
    });
  }

  // ─── Bucket rebalance ───────────────────────────────────────

  @override
  Future<void> transferBucket({
    required String fundAccountId,
    required double amountMajor,
    required FundBucket fromBucket,
    required FundBucket toBucket,
    required String performedBy,
    required String? performedByUserId,
  }) async {
    if (fromBucket == toBucket) {
      throw ArgumentError('Source and destination buckets must differ');
    }
    if (amountMajor <= 0) {
      throw ArgumentError('Amount must be positive');
    }
    final now = DateTime.now();
    await _throwIfDayLocked(fundAccountId, now);

    await firestore.runTransaction((txn) async {
      final accountRef = _accounts.doc(fundAccountId);
      final accSnap = await txn.get(accountRef);
      if (!accSnap.exists || accSnap.data() == null) {
        throw StateError('Fund account not found');
      }
      final account = FundAccountModel.fromJson(accSnap.data()!);
      if (!account.isActive) {
        throw StateError('Fund account is inactive');
      }

      final amountMinor = (amountMajor * 100).round();
      final amount = amountMinor / 100.0;

      double cash = account.cashBalance;
      double stc = account.stcPayBalance;

      // Deduct from source bucket
      if (fromBucket == FundBucket.cash) {
        if (cash + 1e-9 < amount) {
          throw StateError('Insufficient Physical Cash balance');
        }
        cash -= amount;
      } else if (fromBucket == FundBucket.stcPay) {
        if (stc + 1e-9 < amount) {
          throw StateError('Insufficient STC Pay balance');
        }
        stc -= amount;
      }

      // Credit to destination bucket
      if (toBucket == FundBucket.cash) {
        cash += amount;
      } else if (toBucket == FundBucket.stcPay) {
        stc += amount;
      }

      // Create an adjustment transaction for audit trail.
      // Balance total stays the same so balanceBefore == balanceAfter.
      final totalBalance = account.currentBalanceMinor / 100.0;
      final txId = _uuid.v4();
      final adjustRef = (await _reserveTxReferences(txn)).single;
      final adjustTx = FundTransactionModel(
        id: txId,
        referenceNumber: adjustRef,
        fundAccountId: fundAccountId,
        type: FundTransactionType.adjustment,
        amount: amount,
        amountMinor: amountMinor,
        currency: account.currency,
        description:
            'Bucket rebalance: ${fromBucket.displayName} → ${toBucket.displayName}',
        performedBy: performedBy,
        performedByUserId: performedByUserId,
        date: now,
        createdAt: now,
        balanceBefore: totalBalance,
        balanceAfter: totalBalance,
        bucket: fromBucket,
        auditNote:
            'Intra-account bucket transfer: ${amount.toStringAsFixed(2)} ${account.currency}',
      );

      txn.set(_txs.doc(txId), adjustTx.toJson());

      final cashMinor = ((cash < 0 ? 0.0 : cash) * 100).round();
      final stcMinor = ((stc < 0 ? 0.0 : stc) * 100).round();
      txn.update(accountRef, {
        'cashBalanceMinor': cashMinor,
        'stcPayBalanceMinor': stcMinor,
        'cashBalance': cash < 0 ? 0.0 : cash,
        'stcPayBalance': stc < 0 ? 0.0 : stc,
        // currentBalanceMinor stays the same
      });
    });

    await _writeAudit(
      action: 'fund.bucket_transfer',
      entityType: 'fund_account',
      entityId: fundAccountId,
      actorUserId: performedByUserId,
      actorName: performedBy,
      detail:
          '${amountMajor.toStringAsFixed(2)} ${fromBucket.displayName} → ${toBucket.displayName}',
    );
  }

  // ─── Petty cash ─────────────────────────────────────────────

  @override
  Future<List<PettyCashSessionModel>> getPettyCashSessions(
    String accountId,
  ) async {
    final snapshot = await firestore
        .collection('petty_cash_sessions')
        .where('fundAccountId', isEqualTo: accountId)
        .get();
    final list = snapshot.docs
        .map((d) => PettyCashSessionModel.fromJson(d.data()))
        .toList();
    list.sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  @override
  Future<PettyCashSessionModel?> getOpenSession(String accountId) async {
    // Prefer equality-only + filter to avoid composite index on status.
    final snapshot = await firestore
        .collection('petty_cash_sessions')
        .where('fundAccountId', isEqualTo: accountId)
        .get();
    for (final doc in snapshot.docs) {
      final s = PettyCashSessionModel.fromJson(doc.data());
      if (s.status == PettyCashSessionStatus.open) return s;
    }
    return null;
  }

  @override
  Future<void> openPettyCashSession(PettyCashSessionModel session) async {
    // Guard 1: check if day is already locked
    final locked = await isDayLocked(session.fundAccountId, session.date);
    if (locked) {
      throw StateError(
          'This account has already been verified and locked for this date. Cannot open a new session.');
    }

    // Guard 2: every earlier day must be closed and verified & locked first.
    final allSessions = await getPettyCashSessions(session.fundAccountId);
    final blocked = PettyCashOpenGuard.blockReason(allSessions, session.date);
    if (blocked != null) throw StateError(blocked);

    // Guard 3: check if any session already exists for this calendar day
    final targetDay =
        DateTime(session.date.year, session.date.month, session.date.day);
    for (final s in allSessions) {
      final sDay = DateTime(s.date.year, s.date.month, s.date.day);
      if (sDay == targetDay) {
        if (s.status == PettyCashSessionStatus.verified) {
          throw StateError(
              'Today\'s session has already been verified and locked.');
        }
        if (s.status == PettyCashSessionStatus.closed) {
          throw StateError(
              'Today\'s session has already been closed. A daily register can only be opened once per day.');
        }
        if (s.status == PettyCashSessionStatus.open) {
          throw StateError('An open session already exists for this account');
        }
      }
    }

    // Snapshot live balances from the ledger inside a transaction so the
    // opening balance cannot be tampered with by the client.
    //
    // Two people can open the same register at the same moment, and a
    // transaction cannot run the session query above. So the day also has
    // one slot document, `petty_cash_day_slots/<account>_<day>`, that the
    // transaction reads and takes: the second opener finds it taken.
    final lockId = DayLockEntity.lockId(session.fundAccountId, session.date);
    final slotRef = firestore.collection('petty_cash_day_slots').doc(lockId);
    // Errors are returned, not thrown: on Flutter web an error thrown inside
    // runTransaction loses its message.
    final problem = await firestore.runTransaction<String>((txn) async {
      final lockSnap = await txn.get(_dayLocks.doc(lockId));
      if (lockSnap.exists) {
        return 'Day is already locked for this account';
      }

      final sessionRef = firestore
          .collection('petty_cash_sessions')
          .doc(session.id);

      final slotSnap = await txn.get(slotRef);
      final slotSessionId = slotSnap.data()?['sessionId'] as String?;
      if (slotSessionId != null && slotSessionId != session.id) {
        // A slot whose session was deleted since does not block the day.
        final holder = await txn.get(
          firestore.collection('petty_cash_sessions').doc(slotSessionId),
        );
        if (holder.exists) {
          return 'A register was just opened for this day by '
              '${slotSnap.data()?['openedBy'] ?? 'someone else'}.';
        }
      }

      // Re-check for sessions for this day (covers days opened before the
      // slot documents existed), and the earlier-days rule once more.
      final existing = await firestore
          .collection('petty_cash_sessions')
          .where('fundAccountId', isEqualTo: session.fundAccountId)
          .get();
      final existingSessions = existing.docs
          .map((doc) => PettyCashSessionModel.fromJson(doc.data()))
          .toList();
      for (final s in existingSessions) {
        final sDay = DateTime(s.date.year, s.date.month, s.date.day);
        if (sDay == targetDay && s.id != session.id) {
          return 'A session already exists for this date';
        }
      }
      final stillBlocked =
          PettyCashOpenGuard.blockReason(existingSessions, session.date);
      if (stillBlocked != null) return stillBlocked;

      final accSnap = await txn.get(_accounts.doc(session.fundAccountId));
      if (!accSnap.exists || accSnap.data() == null) {
        return 'Fund account not found';
      }
      final account = FundAccountModel.fromJson(accSnap.data()!);
      if (!account.isActive) {
        return 'Fund account is inactive';
      }

      // Override client-supplied opening balances with the authoritative
      // ledger snapshot. This ensures expectedClosingBalance is grounded
      // in actual money, not whatever the user typed.
      final snapshotted = PettyCashSessionModel.fromEntity(
        session.copyWith(
          openingCashBalance: account.cashBalance,
          openingStcPayBalance: account.stcPayBalance,
        ),
      );

      txn.set(sessionRef, snapshotted.toJson());
      txn.set(slotRef, {
        'sessionId': session.id,
        'fundAccountId': session.fundAccountId,
        'day': DayLockEntity.dayKeyFrom(session.date),
        'openedBy': session.openedBy,
        'openedAt': DateTime.now().toIso8601String(),
      });
      return '';
    });
    if (problem.isNotEmpty) throw StateError(problem);

    await _writeAudit(
      action: 'petty_cash.open',
      entityType: 'petty_cash_session',
      entityId: session.id,
      actorName: session.openedBy,
      detail: 'fundAccount=${session.fundAccountId}',
    );
  }

  @override
  Future<FundAccountModel> getFundAccountById(String accountId) =>
      _getFundAccountOrThrow(accountId);

  @override
  Future<PettyCashSessionModel> closePettyCashSession(
    PettyCashCloseRequest request,
  ) async {
    final sessionRef =
        firestore.collection('petty_cash_sessions').doc(request.sessionId);
    final preSnap = await sessionRef.get();
    if (!preSnap.exists || preSnap.data() == null) {
      throw StateError('Session not found');
    }
    final pre = PettyCashSessionModel.fromJson(preSnap.data()!);
    if (pre.status != PettyCashSessionStatus.open) {
      throw StateError('Only open sessions can be closed');
    }
    // Rule: a register closes only once every expense on its account is
    // cleared (paid or rejected). Firestore client transactions cannot run
    // queries, so this is checked here, just before the transaction.
    final uncleared = (await getExpensesByAccount(pre.fundAccountId))
        .where((e) => e.blocksPettyCashClose)
        .toList();
    if (uncleared.isNotEmpty) {
      final n = uncleared.length;
      throw StateError(
        '$n expense${n == 1 ? ' is' : 's are'} still waiting to be cleared '
        'on this account (draft, pending approval or approved but not '
        'paid). Pay or reject ${n == 1 ? 'it' : 'them'} before closing the '
        'register.',
      );
    }
    // The day's deposits/expenses, kept on the session for the history view.
    // The expected amounts themselves come from the account inside the
    // transaction below.
    final totals = await getLedgerDayTotals(
      pre.fundAccountId,
      pre.date,
      sessionOpenedAt: pre.createdAt,
    );
    final notes = request.notes?.trim();
    final now = DateTime.now();

    // Run every check once outside the transaction: on Flutter web an error
    // thrown inside runTransaction loses its message. The same checks run
    // again inside the transaction against fresh reads.
    if (await isDayLocked(pre.fundAccountId, now)) {
      throw StateError(
        'Day ${DayLockEntity.dayKeyFrom(now)} is already locked for this '
        'account, so nothing can be posted to it.',
      );
    }
    _planPettyCashClose(
      request: request,
      account: await _getFundAccountOrThrow(pre.fundAccountId),
      // Fresh read (not the cached policy) so both checks use the same rules.
      policy: FinancePolicyEntity.fromJson((await _policyDoc.get()).data()),
      notes: notes,
    );

    final closed = await firestore.runTransaction((txn) async {
      // ── Reads (all before the first write) ──
      final sSnap = await txn.get(sessionRef);
      if (!sSnap.exists || sSnap.data() == null) {
        throw StateError('Session not found');
      }
      final session = PettyCashSessionModel.fromJson(sSnap.data()!);
      if (session.status != PettyCashSessionStatus.open) {
        throw StateError('This register has already been closed');
      }
      final accountRef = _accounts.doc(session.fundAccountId);
      final accSnap = await txn.get(accountRef);
      if (!accSnap.exists || accSnap.data() == null) {
        throw StateError('Fund account not found');
      }
      final account = FundAccountModel.fromJson(accSnap.data()!);
      if (!account.isActive) {
        throw StateError('Fund account is inactive');
      }
      final lockSnap = await txn
          .get(_dayLocks.doc(DayLockEntity.lockId(session.fundAccountId, now)));
      if (lockSnap.exists) {
        throw StateError(
          'Day ${DayLockEntity.dayKeyFrom(now)} is already locked for this '
          'account, so nothing can be posted to it.',
        );
      }
      final policySnap = await txn.get(_policyDoc);
      final policy = FinancePolicyEntity.fromJson(policySnap.data());

      final plan = _planPettyCashClose(
        request: request,
        account: account,
        policy: policy,
        notes: notes,
      );

      final refs = plan.lines.isEmpty
          ? const <String>[]
          : await _reserveTxReferences(txn, plan.lines.length);

      // ── Writes ──
      final dayKey = DayLockEntity.dayKeyFrom(session.date);
      final txIds = <String>[];
      for (var i = 0; i < plan.lines.length; i++) {
        final line = plan.lines[i];
        final id = _uuid.v4();
        txIds.add(id);
        final isTransfer = line.kind == PettyCashLineKind.transfer;
        final amount = line.amountMinor / 100.0;
        final tx = FundTransactionModel(
          id: id,
          referenceNumber: refs[i],
          fundAccountId: session.fundAccountId,
          type: FundTransactionType.adjustment,
          amount: amount,
          amountMinor: line.amountMinor,
          currency: account.currency,
          description: isTransfer
              ? 'Register closing $dayKey: ${line.bucket.displayName} → '
                  '${line.toBucket!.displayName}'
              : 'Register closing $dayKey: ${line.bucket.displayName} '
                  '${line.isCredit ? 'overage' : 'shortage'}',
          performedBy: request.closedBy,
          performedByUserId: request.closedByUserId,
          date: now,
          createdAt: now,
          balanceBefore: line.balanceBeforeMinor / 100.0,
          balanceAfter: line.balanceAfterMinor / 100.0,
          bucket: line.bucket,
          auditNote: isTransfer
              ? 'petty_cash_close_transfer:${session.id}'
              : 'petty_cash_close_variance:${session.id}',
        );
        txn.set(_txs.doc(id), tx.toJson());
      }

      if (plan.lines.isNotEmpty) {
        txn.update(accountRef, {
          'currentBalanceMinor': plan.newTotalMinor,
          'cashBalanceMinor': plan.newCashMinor,
          'stcPayBalanceMinor': plan.newStcMinor,
          'currentBalance': plan.newTotalMinor / 100.0,
          'cashBalance': plan.newCashMinor / 100.0,
          'stcPayBalance': plan.newStcMinor / 100.0,
        });
      }

      final result = PettyCashSessionModel.fromEntity(session.copyWith(
        status: PettyCashSessionStatus.closed,
        closedBy: request.closedBy,
        closedAt: now,
        cashDeposits: totals.cashDeposits,
        stcPayDeposits: totals.stcPayDeposits,
        cashExpenses: totals.cashExpenses,
        stcPayExpenses: totals.stcPayExpenses,
        cashInHand: plan.countedCashMinor / 100.0,
        stcPayBalance: plan.countedStcMinor / 100.0,
        closingBalance: plan.countedTotalMinor / 100.0,
        expectedCashAtClose: plan.expectedCashMinor / 100.0,
        expectedStcPayAtClose: plan.expectedStcMinor / 100.0,
        discrepancy: plan.totalVarianceMinor / 100.0,
        varianceCorrected: true,
        closeTransactionIds: txIds,
        closeTransferCashToStc: plan.transferCashToStcMinor / 100.0,
        recountCount: request.recountCount,
        firstCountCash: request.firstCountCashMinor == null
            ? null
            : request.firstCountCashMinor! / 100.0,
        firstCountStcPay: request.firstCountStcMinor == null
            ? null
            : request.firstCountStcMinor! / 100.0,
        notes: (notes != null && notes.isNotEmpty) ? notes : null,
      ));
      // update (not set) keeps any legacy fields on the document.
      txn.update(sessionRef, result.toJson());
      return result;
    });

    await _writeAudit(
      action: 'petty_cash.close',
      entityType: 'petty_cash_session',
      entityId: closed.id,
      actorUserId: request.closedByUserId,
      actorName: request.closedBy,
      detail: 'counted cash=${closed.cashInHand.toStringAsFixed(2)} '
          'stc=${(closed.stcPayBalance ?? 0).toStringAsFixed(2)}; '
          'expected cash=${closed.expectedCashClosing.toStringAsFixed(2)} '
          'stc=${closed.expectedStcPayClosing.toStringAsFixed(2)}; '
          'transfer=${closed.closeTransferCashToStc.toStringAsFixed(2)}; '
          'disc=${closed.discrepancy?.toStringAsFixed(2)}; '
          'recounts=${closed.recountCount}; '
          'ledger=${closed.closeTransactionIds.join(',')}',
    );
    return closed;
  }

  /// Checks a closing against the account and policy and returns what to
  /// post. Throws with a message the closer can act on.
  PettyCashClosePlan _planPettyCashClose({
    required PettyCashCloseRequest request,
    required FundAccountEntity account,
    required FinancePolicyEntity policy,
    required String? notes,
  }) {
    if (!account.isActive) {
      throw StateError('Fund account is inactive');
    }
    if (account.cashBalanceMinor != request.seenAccountCashMinor ||
        account.stcPayBalanceMinor != request.seenAccountStcMinor) {
      throw PettyCashBalancesChangedError(
        accountCashMinor: account.cashBalanceMinor,
        accountStcMinor: account.stcPayBalanceMinor,
      );
    }
    final plan = PettyCashCloseCalculator.plan(
      accountTotalMinor: account.currentBalanceMinor,
      accountCashMinor: account.cashBalanceMinor,
      accountStcMinor: account.stcPayBalanceMinor,
      countedCashMinor: request.countedCashMinor,
      countedStcMinor: request.countedStcMinor,
      transferCashToStcMinor: request.transferCashToStcMinor,
    );
    final checks = PettyCashCloseCalculator.checks(
      cashVarianceMinor: plan.cashVarianceMinor,
      stcVarianceMinor: plan.stcVarianceMinor,
      recountAboveMinor:
          PettyCashCloseCalculator.toMinor(policy.pettyCashRecountAbove),
      adminCloseAboveMinor:
          PettyCashCloseCalculator.toMinor(policy.pettyCashAdminCloseAbove),
    );
    if (checks.needsReason && (notes == null || notes.isEmpty)) {
      throw StateError('Please explain the difference before closing.');
    }
    if (checks.needsRecount && request.recountCount < 1) {
      throw StateError(
        'The difference is more than '
        '${policy.pettyCashRecountAbove.toStringAsFixed(2)} SAR. '
        'Please count again before closing.',
      );
    }
    if (checks.needsAdmin && !request.closerCanApproveLargeVariance) {
      throw StateError(
        'The difference is more than '
        '${policy.pettyCashAdminCloseAbove.toStringAsFixed(2)} SAR. '
        'An admin must close this register.',
      );
    }
    return plan;
  }

  @override
  Future<PettyCashSessionModel?> verifyPettyCashSession({
    required String sessionId,
    required String verifiedBy,
    required String? verifiedByUserId,
    String? resolutionNotes,
    PettyCashResolution? resolution,
  }) async {
    final fundAccountId = await _verifyAndLockSession(
      sessionId: sessionId,
      verifiedBy: verifiedBy,
      verifiedByUserId: verifiedByUserId,
      resolutionNotes: resolutionNotes,
      resolution: resolution,
    );
    return _openTodayAfterVerify(fundAccountId);
  }

  /// A day that could not open at 8 AM because an earlier one was still
  /// pending verification opens as soon as the last such day is locked, the
  /// way the 8 AM run would have opened it. Before that hour nothing opens
  /// here: the 8 AM run will. Returns the register opened, or null when
  /// today stays as it is (it already has a register, or another earlier
  /// day is still outstanding). Never throws: the verify has already
  /// succeeded, and the Open button remains if this does not.
  Future<PettyCashSessionModel?> _openTodayAfterVerify(
    String fundAccountId,
  ) async {
    final now = DateTime.now();
    if (now.hour < PettyCashOpenGuard.autoOpenHour) return null;
    try {
      final sessions = await getPettyCashSessions(fundAccountId);
      final today = DateTime(now.year, now.month, now.day);
      final todayTaken = sessions.any(
        (s) => DateTime(s.date.year, s.date.month, s.date.day) == today,
      );
      if (todayTaken) return null;
      if (PettyCashOpenGuard.blockReason(sessions, now) != null) return null;

      final account = await _getFundAccountOrThrow(fundAccountId);
      if (!account.isActive || !account.isPettyCash) return null;

      // Opening balances are snapshotted from the account inside
      // openPettyCashSession, which also re-applies every guard.
      await openPettyCashSession(PettyCashSessionModel(
        id: _uuid.v4(),
        fundAccountId: fundAccountId,
        date: now,
        openedBy: PettyCashOpenGuard.openedAfterVerifyActor,
        createdAt: now,
      ));
      return await getOpenSession(fundAccountId);
    } catch (e) {
      debugPrint('Petty cash open after verify skipped: $e');
      return null;
    }
  }

  /// Verifies and locks [sessionId]'s day; returns its fund account id.
  Future<String> _verifyAndLockSession({
    required String sessionId,
    required String verifiedBy,
    required String? verifiedByUserId,
    String? resolutionNotes,
    PettyCashResolution? resolution,
  }) async {
    final ref = firestore.collection('petty_cash_sessions').doc(sessionId);
    final snap = await ref.get();
    if (!snap.exists || snap.data() == null) {
      throw StateError('Session not found');
    }
    final session = PettyCashSessionModel.fromJson(snap.data()!);
    if (session.status != PettyCashSessionStatus.closed) {
      throw StateError('Only closed sessions can be verified');
    }
    if (!session.varianceCorrected) {
      await _verifyLegacySession(
        ref: ref,
        session: session,
        sessionId: sessionId,
        verifiedBy: verifiedBy,
        verifiedByUserId: verifiedByUserId,
        resolutionNotes: resolutionNotes,
      );
      return session.fundAccountId;
    }

    // The variance was already posted to the account at closing, so the
    // account is correct. Verifying only decides who carries a shortage:
    // a salary recovery (an advance with no fund movement, recovered at
    // payroll) and/or a write-off (recorded as a tracking-only expense).
    final r = resolution ?? const PettyCashResolution();
    final reason = r.reason?.trim();
    final varianceMinor =
        PettyCashCloseCalculator.toMinor(session.discrepancy ?? 0);
    var recoveryMinor = 0;
    var writeOffMinor = 0;
    final String resolutionKey;
    if (varianceMinor < 0) {
      final split = PettyCashCloseCalculator.splitShortage(
        shortageMinor: -varianceMinor,
        recoveryMinor: r.salaryRecoveryMinor,
      );
      recoveryMinor = split.recoveryMinor;
      writeOffMinor = split.writeOffMinor;
      if (recoveryMinor > 0 &&
          (r.employeeId == null || r.employeeId!.isEmpty)) {
        throw StateError(
            'Choose the employee whose salary the shortage is recovered from');
      }
      if (writeOffMinor > 0 && (reason == null || reason.isEmpty)) {
        throw StateError('A reason is required to write off a shortage');
      }
      resolutionKey = recoveryMinor > 0 && writeOffMinor > 0
          ? 'salaryRecoveryAndWriteOff'
          : (recoveryMinor > 0 ? 'salaryRecovery' : 'writeOff');
    } else if (varianceMinor > 0) {
      if (r.salaryRecoveryMinor != 0) {
        throw StateError('An overage cannot be recovered from salary');
      }
      if (reason == null || reason.isEmpty) {
        throw StateError('Please note why the overage is accepted');
      }
      resolutionKey = 'overageAccepted';
    } else {
      if (r.salaryRecoveryMinor != 0) {
        throw StateError('This session is balanced; there is nothing to recover');
      }
      resolutionKey = 'balanced';
    }

    if (recoveryMinor > 0) {
      final empSnap =
          await firestore.collection('employees').doc(r.employeeId).get();
      final data = empSnap.data();
      if (empSnap.exists && data != null && data['isActive'] == false) {
        throw StateError(
          '${r.employeeName ?? 'This employee'} is inactive and cannot be '
          'charged a salary recovery',
        );
      }
    }

    final account = await _getFundAccountOrThrow(session.fundAccountId);
    final now = DateTime.now();
    final dayKey = DayLockEntity.dayKeyFrom(session.date);
    final fmt = PettyCashCloseCalculator.formatPlain;

    CashAdvanceModel? advance;
    if (recoveryMinor > 0) {
      advance = CashAdvanceModel(
        id: _uuid.v4(),
        fundAccountId: account.id,
        fundAccountName: account.name,
        employeeId: r.employeeId!,
        employeeName: r.employeeName ?? '',
        amount: recoveryMinor / 100.0,
        amountMinor: recoveryMinor,
        settledAmount: 0,
        currency: account.currency,
        purpose: 'Petty cash shortage $dayKey - recover from salary',
        status: CashAdvanceStatus.open,
        issuedBy: verifiedBy,
        issuedByUserId: verifiedByUserId,
        issuedAt: now,
        notes: 'Shortage on ${account.name} register $dayKey '
            '(session ${session.id}). No money left the fund with this '
            'advance: the shortage was taken off the account when the '
            'register was closed.',
        createdAt: now,
      );
    }

    ExpenseModel? writeOff;
    if (writeOffMinor > 0) {
      writeOff = ExpenseModel(
        id: _uuid.v4(),
        referenceNumber: await generateReferenceNumber(),
        date: now,
        createdAt: now,
        submittedBy: verifiedBy,
        submittedByRole: 'ADMIN',
        submittedByUserId: verifiedByUserId,
        expenseCategory: pettyCashShortageExpenseCategory,
        expenseType: pettyCashShortageExpenseType,
        description: 'Petty cash shortage written off: ${account.name} '
            'register $dayKey',
        amount: writeOffMinor / 100.0,
        amountMinor: writeOffMinor,
        currency: account.currency,
        fundAccountId: account.id,
        fundAccountName: account.name,
        // Tracking-only: the shortage already left the account at closing.
        isNonWallet: true,
        status: ExpenseStatus.approved,
        approvedBy: verifiedBy,
        approvedByUserId: verifiedByUserId,
        approvedAt: now,
        notes: reason,
      );
    }

    final summary = switch (resolutionKey) {
      'balanced' => null,
      'overageAccepted' =>
        'Overage of ${fmt(varianceMinor)} SAR accepted: $reason',
      _ => [
          if (recoveryMinor > 0)
            '${fmt(recoveryMinor)} SAR to be recovered from '
                '${r.employeeName}\'s salary',
          if (writeOffMinor > 0)
            '${fmt(writeOffMinor)} SAR written off: $reason',
        ].join('; '),
    };
    final existingNotes = session.notes ?? '';
    final combinedNotes = summary == null
        ? existingNotes
        : (existingNotes.isNotEmpty
            ? '$existingNotes\n[Resolution: $summary]'
            : '[Resolution: $summary]');
    final lockId = DayLockEntity.lockId(session.fundAccountId, session.date);

    await firestore.runTransaction((txn) async {
      final fresh = await txn.get(ref);
      if (!fresh.exists || fresh.data() == null) {
        throw StateError('Session not found');
      }
      if (PettyCashSessionModel.fromJson(fresh.data()!).status !=
          PettyCashSessionStatus.closed) {
        throw StateError('This session has already been verified');
      }
      txn.update(ref, _stripNulls({
        'status': 'verified',
        'verifiedBy': verifiedBy,
        'verifiedAt': now.toIso8601String(),
        'notes': combinedNotes.isNotEmpty ? combinedNotes : null,
        'resolution': resolutionKey,
        'salaryRecoveryAmount': recoveryMinor / 100.0,
        'writeOffAmount': writeOffMinor / 100.0,
        'resolutionAdvanceId': advance?.id,
        'resolutionExpenseId': writeOff?.id,
      }));
      txn.set(_dayLocks.doc(lockId), {
        'id': lockId,
        'fundAccountId': session.fundAccountId,
        'dayKey': DayLockEntity.dayKeyFrom(session.date),
        'day': DateTime(session.date.year, session.date.month, session.date.day)
            .toIso8601String(),
        'lockedBy': verifiedBy,
        'lockedByUserId': verifiedByUserId,
        'lockedAt': now.toIso8601String(),
        'sessionId': sessionId,
        'reason': 'Petty cash day verified',
      });
      if (advance != null) {
        txn.set(_advances.doc(advance.id), _stripNulls(advance.toJson()));
      }
      if (writeOff != null) {
        txn.set(_expenses.doc(writeOff.id), _stripNulls(writeOff.toJson()));
      }
    });

    await _writeAudit(
      action: 'petty_cash.verify_and_lock',
      entityType: 'petty_cash_session',
      entityId: sessionId,
      actorUserId: verifiedByUserId,
      actorName: verifiedBy,
      detail: 'dayLock=$lockId resolution=$resolutionKey '
          'recovery=${fmt(recoveryMinor)} writeOff=${fmt(writeOffMinor)}'
          '${advance != null ? ' advance=${advance.id}' : ''}'
          '${writeOff != null ? ' expense=${writeOff.id}' : ''}',
    );
    return session.fundAccountId;
  }

  /// Sessions closed before closing posted the variance: verifying only
  /// locks the day and records the note (unchanged behaviour).
  Future<void> _verifyLegacySession({
    required DocumentReference<Map<String, dynamic>> ref,
    required PettyCashSessionModel session,
    required String sessionId,
    required String verifiedBy,
    required String? verifiedByUserId,
    String? resolutionNotes,
  }) async {
    final now = DateTime.now();
    final lockId = DayLockEntity.lockId(session.fundAccountId, session.date);
    final dayKey = DayLockEntity.dayKeyFrom(session.date);

    final existingNotes = session.notes ?? '';
    final combinedNotes = resolutionNotes != null && resolutionNotes.trim().isNotEmpty
        ? (existingNotes.isNotEmpty
            ? '$existingNotes\n[Resolution: ${resolutionNotes.trim()}]'
            : '[Resolution: ${resolutionNotes.trim()}]')
        : existingNotes;

    await firestore.runTransaction((txn) async {
      final updateData = <String, dynamic>{
        'status': 'verified',
        'verifiedBy': verifiedBy,
        'verifiedAt': now.toIso8601String(),
      };
      if (combinedNotes.isNotEmpty) {
        updateData['notes'] = combinedNotes;
      }
      txn.update(ref, updateData);
      txn.set(_dayLocks.doc(lockId), {
        'id': lockId,
        'fundAccountId': session.fundAccountId,
        'dayKey': dayKey,
        'day': DateTime(session.date.year, session.date.month, session.date.day)
            .toIso8601String(),
        'lockedBy': verifiedBy,
        'lockedByUserId': verifiedByUserId,
        'lockedAt': now.toIso8601String(),
        'sessionId': sessionId,
        'reason': 'Petty cash day verified',
      });
    });
    await _writeAudit(
      action: 'petty_cash.verify_and_lock',
      entityType: 'petty_cash_session',
      entityId: sessionId,
      actorUserId: verifiedByUserId,
      actorName: verifiedBy,
      detail:
          'dayLock=$lockId${resolutionNotes != null && resolutionNotes.isNotEmpty ? ' resolution=$resolutionNotes' : ''}',
    );
  }

  @override
  Future<LedgerDayTotals> getLedgerDayTotals(
    String accountId,
    DateTime day, {
    DateTime? sessionOpenedAt,
  }) async {
    final start = DateTime(day.year, day.month, day.day);
    final end = start.add(const Duration(days: 1));
    // Fetch account txs and filter in memory (avoids composite index issues).
    final all = await getTransactionsForAccount(accountId);
    final window = all.where((tx) {
      if (sessionOpenedAt != null) {
        // A register covers everything posted since it was opened, even
        // when it stays open past midnight. Earlier postings are already in
        // the opening balance snapshot. Filtering by posting time (not the
        // row's date) keeps opening + in − out equal to the account balance.
        return !tx.createdAt.isBefore(sessionOpenedAt);
      }
      return !tx.date.isBefore(start) && tx.date.isBefore(end);
    }).toList();

    var cashIn = 0, stcIn = 0, cashOut = 0, stcOut = 0;
    for (final (tx, dir) in SessionLedgerClassifier.classify(window)) {
      final minor = tx.resolvedAmountMinor;
      // Rows on the account as a whole (no bucket) count as Cash.
      final stc = tx.bucket == FundBucket.stcPay;
      if (dir == SessionMoneyDirection.moneyIn) {
        if (stc) {
          stcIn += minor;
        } else {
          cashIn += minor;
        }
      } else if (dir == SessionMoneyDirection.moneyOut) {
        if (stc) {
          stcOut += minor;
        } else {
          cashOut += minor;
        }
      }
    }
    return LedgerDayTotals(
      cashDeposits: cashIn / 100.0,
      stcPayDeposits: stcIn / 100.0,
      cashExpenses: cashOut / 100.0,
      stcPayExpenses: stcOut / 100.0,
    );
  }

  @override
  Future<List<SessionExpenseItem>> getSessionMovements(
    PettyCashSessionEntity session,
  ) async {
    final start = DateTime(session.date.year, session.date.month, session.date.day);
    final isOpen = session.status == PettyCashSessionStatus.open;
    final closedAt = session.closedAt;
    // Open register: everything posted since it opened, however many days
    // that is. Closed with a close time: everything posted while it was
    // open. Older closed sessions (no close time): their calendar day.
    final bool spansPostings = isOpen || closedAt != null;
    final DateTime lastDay = isOpen ? DateTime.now() : (closedAt ?? start);
    final end = DateTime(lastDay.year, lastDay.month, lastDay.day)
        .add(const Duration(days: 1));

    // 1. The account's rows inside the session window, sorted the same way
    // the closing totals were counted (see getLedgerDayTotals).
    final allTxs = await getTransactionsForAccount(session.fundAccountId);
    final window = allTxs.where((tx) {
      if (spansPostings) {
        if (tx.createdAt.isBefore(session.createdAt)) return false;
        if (!isOpen && tx.createdAt.isAfter(closedAt!)) return false;
        return true;
      }
      return !tx.date.isBefore(start) && tx.date.isBefore(end);
    }).toList();
    final sessionTxs = SessionLedgerClassifier.classify(window);

    // 2. Fetch all expenses for account
    final allExpenses = await getExpensesByAccount(session.fundAccountId);
    final expenseMap = <String, ExpenseModel>{};
    for (final exp in allExpenses) {
      expenseMap[exp.id] = exp;
    }

    // 3. Map transactions to SessionExpenseItems
    final items = <SessionExpenseItem>[];
    final matchedExpenseIds = <String>{};

    for (final (tx, direction) in sessionTxs) {
      ExpenseModel? matched;
      if (tx.referenceExpenseId != null) {
        matched = expenseMap[tx.referenceExpenseId];
      }
      matched ??= allExpenses.where((e) => e.ledgerEntryId == tx.id).firstOrNull;
      if (matched != null) {
        matchedExpenseIds.add(matched.id);
      }

      if (direction != SessionMoneyDirection.moneyOut) {
        items.add(_incomingSessionItem(tx, direction, matched));
        continue;
      }

      final refNum = matched?.referenceNumber ?? tx.displayReference;

      final title = (matched?.description != null && matched!.description!.isNotEmpty)
          ? matched.description!
          : (matched?.expenseType ?? tx.description);

      final category = (matched?.expenseCategory != null && matched!.expenseCategory.isNotEmpty)
          ? matched.expenseCategory
          : (tx.type == FundTransactionType.expensePayment ? 'Expense Payment' : tx.type.displayName);

      final expenseType = matched?.expenseType ??
          (tx.bucket == FundBucket.cash ? 'Cash Outflow' : 'Digital Outflow');

      items.add(SessionExpenseItem(
        id: tx.id,
        transactionId: tx.id,
        expenseId: matched?.id,
        referenceNumber: refNum,
        title: title,
        category: category,
        expenseType: expenseType,
        amount: tx.amount,
        bucket: tx.bucket,
        date: tx.date,
        performedBy: (matched?.submittedBy != null && matched!.submittedBy.isNotEmpty)
            ? matched.submittedBy
            : tx.performedBy,
        notes: matched?.description ?? tx.description,
        receiptUrls: matched?.receiptUrls ?? const [],
        status: matched?.status.displayName ?? 'Paid',
        vehicleName: matched?.vehicleName,
        employeeName: matched?.employeeName,
        originalExpense: matched,
        originalTransaction: tx,
      ));
    }

    // 4. Include any expenses in the session period not matched to a transaction
    for (final exp in allExpenses) {
      if (matchedExpenseIds.contains(exp.id)) continue;
      // The drawer outflow is the advance withdrawal already listed above;
      // what was spent from it, or written off, is not a second outflow.
      if (exp.cashAdvanceId != null) continue;
      final expDate = exp.paidAt ?? exp.date;
      if (!expDate.isBefore(start) && expDate.isBefore(end)) {
        if (exp.status == ExpenseStatus.paid || exp.status == ExpenseStatus.approved) {
          items.add(SessionExpenseItem(
            id: exp.id,
            expenseId: exp.id,
            referenceNumber: exp.referenceNumber,
            title: (exp.description != null && exp.description!.isNotEmpty)
                ? exp.description!
                : exp.expenseType,
            category: exp.expenseCategory,
            expenseType: exp.expenseType,
            amount: exp.amount,
            bucket: exp.paymentMethod.toLowerCase().contains('stc')
                ? FundBucket.stcPay
                : FundBucket.cash,
            date: expDate,
            performedBy: exp.submittedBy,
            notes: exp.description,
            receiptUrls: exp.receiptUrls,
            status: exp.status.displayName,
            vehicleName: exp.vehicleName,
            employeeName: exp.employeeName,
            originalExpense: exp,
          ));
        }
      }
    }

    items.sort((a, b) => b.date.compareTo(a.date));
    return items;
  }

  /// A row of money coming in (deposit, transfer in, void refund, upward
  /// adjustment) or a Cash↔STC rebalance, for the session movement list.
  SessionExpenseItem _incomingSessionItem(
    FundTransactionModel tx,
    SessionMoneyDirection direction,
    ExpenseModel? voidedExpense,
  ) {
    final isRebalance = direction == SessionMoneyDirection.internal;
    final String category;
    if (isRebalance) {
      category = 'Cash ↔ STC Pay';
    } else if (tx.type == FundTransactionType.reversal) {
      category = 'Void refund';
    } else if (tx.type == FundTransactionType.transfer) {
      category = 'Transfer in';
    } else {
      category = tx.type.displayName;
    }
    final toBucket = !isRebalance
        ? null
        : (tx.bucket == FundBucket.stcPay ? FundBucket.cash : FundBucket.stcPay);
    return SessionExpenseItem(
      id: tx.id,
      transactionId: tx.id,
      expenseId: voidedExpense?.id,
      referenceNumber: tx.displayReference,
      title: tx.description,
      category: category,
      expenseType: '',
      amount: tx.amount,
      bucket: tx.bucket,
      date: tx.date,
      performedBy: tx.performedBy,
      notes: tx.auditNote,
      status: '',
      originalExpense: voidedExpense,
      originalTransaction: tx,
      direction: direction,
      toBucket: toBucket,
    );
  }

  @override
  Future<bool> isDayLocked(String fundAccountId, DateTime day) async {
    final id = DayLockEntity.lockId(fundAccountId, day);
    final snap = await _dayLocks.doc(id).get();
    return snap.exists;
  }

  // ─── Advances ───────────────────────────────────────────────

  @override
  Future<List<CashAdvanceModel>> getCashAdvances({String? fundAccountId}) async {
    QuerySnapshot<Map<String, dynamic>> snap;
    if (fundAccountId != null) {
      snap = await _advances
          .where('fundAccountId', isEqualTo: fundAccountId)
          .get();
    } else {
      snap = await _advances.get();
    }
    final list =
        snap.docs.map((d) => CashAdvanceModel.fromJson(d.data())).toList();

    // Approvals nobody collected in time lapse. There is no scheduled job,
    // so whoever loads the list first after the deadline closes them.
    if (list.any((a) => a.isAwaitingIssue)) {
      final days = (await getFinancePolicy()).advanceApprovalExpiryDays;
      for (var i = 0; i < list.length; i++) {
        if (!list[i].isApprovalExpired(days)) continue;
        try {
          list[i] = await _expireApproval(list[i], days);
        } catch (_) {
          // A user who may not write advances still sees the list; the
          // cashier's next load, or the issue check, closes it instead.
        }
      }
    }

    list.sort((a, b) => b.issuedAt.compareTo(a.issuedAt));
    return list;
  }

  @override
  Future<CashAdvanceModel> issueCashAdvance({
    required CashAdvanceModel advance,
  }) async {
    // Only an active employee can be given company cash.
    if (advance.employeeId.isNotEmpty) {
      final empSnap =
          await firestore.collection('employees').doc(advance.employeeId).get();
      final data = empSnap.data();
      if (empSnap.exists && data != null && data['isActive'] == false) {
        throw StateError(
          '${advance.employeeName} is inactive and cannot be issued an advance',
        );
      }
    }

    // Petty cash rules, same as an expense or salary: cash only leaves the
    // drawer inside an open session, so it shows up in that day's count.
    final account = await _getFundAccountOrThrow(advance.fundAccountId);
    final session =
        await _requireOpenSessionIfPetty(account, 'issue an advance from');
    if (session != null &&
        DayLockEntity.dayKeyFrom(advance.issuedAt)
                .compareTo(DayLockEntity.dayKeyFrom(session.date)) <
            0) {
      throw StateError(
        'A petty cash advance cannot be dated before the open session '
        '(${DayLockEntity.dayKeyFrom(session.date)}). Earlier days have '
        'already been counted.',
      );
    }

    // A petty cash drawer pays out of the bucket the issuer picked (cash or
    // STC Pay); other accounts, and drawers with no split yet, use the total.
    final bucket = account.isPettyCash
        ? _resolvePaymentBucket(
            paymentMethod: advance.paymentMethod ?? 'cash',
            cashBalance: account.cashBalance,
            stcPayBalance: account.stcPayBalance,
          )
        : FundBucket.total;
    final tx = await postFundMovement(
      PostFundRequest(
        fundAccountId: advance.fundAccountId,
        type: FundTransactionType.withdrawal,
        amountMajor: advance.amount,
        currency: advance.currency,
        description:
            'Advance to ${advance.employeeName}: ${advance.purpose}',
        performedBy: advance.issuedBy,
        performedByUserId: advance.issuedByUserId,
        bucket: bucket,
        credit: false,
        auditNote: 'cash_advance:${advance.id}',
        date: advance.issuedAt,
      ),
    );
    // copyWith keeps the request / approval history of an approved advance.
    final withLedger = CashAdvanceModel.fromEntity(
      advance.copyWith(
        settledAmount: 0,
        status: CashAdvanceStatus.open,
        issueLedgerEntryId: tx.id,
        paymentMethod:
            account.isPettyCash ? advance.paymentMethod ?? 'cash' : null,
      ),
    );
    await _advances.doc(advance.id).set(withLedger.toJson());
    await _writeAudit(
      action: 'advance.issue',
      entityType: 'cash_advance',
      entityId: advance.id,
      actorUserId: advance.issuedByUserId,
      actorName: advance.issuedBy,
      detail: '${advance.amount} to ${advance.employeeName}',
    );
    return withLedger;
  }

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
  }) async {
    if (settleAmountMajor < 0 || spentExpenses.any((e) => e.amount <= 0)) {
      throw ArgumentError('Settle amounts must be positive');
    }
    final spentTotal =
        spentExpenses.fold<double>(0, (acc, e) => acc + e.amount);
    final total = settleAmountMajor + spentTotal;
    if (total <= 0) {
      throw ArgumentError('Settle amount must be positive');
    }
    // Hold the advance while money moves, so two people settling it at once
    // cannot both take the same outstanding amount.
    final advanceRef = _advances.doc(advanceId);
    final claim = await _claim(
      advanceRef,
      action: 'settle',
      actorName: actorName,
      conflict: (data) {
        if (data == null) return 'Advance not found';
        final current = CashAdvanceModel.fromJson(data);
        if (!current.isOpen) {
          return 'This advance is '
              '${current.status.displayName.toLowerCase()}, not open';
        }
        if (total > current.outstanding + 1e-9) {
          return 'Settle amount exceeds outstanding ${current.outstanding}';
        }
        return null;
      },
    );
    try {
      return await _settleClaimedAdvance(
        advanceId: advanceId,
        settleAmountMajor: settleAmountMajor,
        spentExpenses: spentExpenses,
        spentTotal: spentTotal,
        total: total,
        actorName: actorName,
        actorUserId: actorUserId,
        returnToFund: returnToFund,
        returnToAccountId: returnToAccountId,
        returnPaymentMethod: returnPaymentMethod,
      );
    } finally {
      await _release(advanceRef, claim);
    }
  }

  /// [settleCashAdvance] once the advance is claimed.
  Future<CashAdvanceModel> _settleClaimedAdvance({
    required String advanceId,
    required double settleAmountMajor,
    required List<ExpenseEntity> spentExpenses,
    required double spentTotal,
    required double total,
    required String actorName,
    required String actorUserId,
    required bool returnToFund,
    String? returnToAccountId,
    String? returnPaymentMethod,
    SalaryPaymentEntity? fromSalary,
  }) async {
    final snap = await _advances.doc(advanceId).get();
    if (!snap.exists || snap.data() == null) {
      throw StateError('Advance not found');
    }
    final advance = CashAdvanceModel.fromJson(snap.data()!);
    if (!advance.isOpen) {
      throw StateError('Advance is not open');
    }
    final outstanding = advance.outstanding;
    if (total > outstanding + 1e-9) {
      throw StateError('Settle amount exceeds outstanding $outstanding');
    }
    // Returned cash goes into the chosen account (by default the one the
    // advance was paid from). A petty cash drawer needs an open session.
    final returnAccountId = (returnToAccountId ?? '').isNotEmpty
        ? returnToAccountId!
        : advance.fundAccountId;
    String? returnAccountName;
    var returnBucket = FundBucket.total;
    if (returnToFund && settleAmountMajor > 0) {
      final account = await _getFundAccountOrThrow(returnAccountId);
      if (!account.isActive) {
        throw StateError('${account.name} is closed');
      }
      if (account.currency != advance.currency) {
        throw StateError(
          '${account.name} holds ${account.currency}, but the advance is in '
          '${advance.currency}',
        );
      }
      await _requireOpenSessionIfPetty(account, 'return advance cash to');
      returnAccountName = account.name;
      // Cash handed back to a petty drawer lands in the bucket the settler
      // picked; without a pick it goes where the advance was paid from.
      if (account.isPettyCash) {
        final method = returnPaymentMethod ??
            (returnAccountId == advance.fundAccountId
                ? advance.paymentMethod
                : null) ??
            'cash';
        returnBucket = _bucketFromPaymentMethod(method);
        if (returnBucket == FundBucket.total) returnBucket = FundBucket.cash;
      }
    }
    final returnedElsewhere =
        returnAccountName != null && returnAccountId != advance.fundAccountId;

    // What the employee spent becomes approved, tracking-only expenses: the
    // advance already took this money out of the fund, so approving them
    // must not take it out again. Approved rows cannot be edited, deleted or
    // voided, which keeps them in step with the advance they settle.
    final now = DateTime.now();
    final spent = <ExpenseModel>[];
    for (final e in spentExpenses) {
      spent.add(
        ExpenseModel.fromEntity(
          e.copyWith(
            id: e.id.isEmpty ? _uuid.v4() : e.id,
            referenceNumber: await generateReferenceNumber(),
            createdAt: now,
            amountMinor: e.resolvedAmountMinor,
            currency: advance.currency,
            fundAccountId: advance.fundAccountId,
            fundAccountName: advance.fundAccountName,
            isNonWallet: true,
            status: ExpenseStatus.approved,
            approvedBy: actorName,
            approvedByUserId: actorUserId,
            approvedAt: now,
            cashAdvanceId: advance.id,
          ),
        ),
      );
    }

    if (returnToFund && settleAmountMajor > 0) {
      await postFundMovement(
        PostFundRequest(
          fundAccountId: returnAccountId,
          type: FundTransactionType.deposit,
          amountMajor: settleAmountMajor,
          currency: advance.currency,
          description: returnedElsewhere
              ? 'Advance settlement from ${advance.employeeName} '
                  '(issued from ${advance.fundAccountName ?? advance.fundAccountId})'
              : 'Advance settlement from ${advance.employeeName}',
          performedBy: actorName,
          performedByUserId: actorUserId,
          bucket: returnBucket,
          credit: true,
          auditNote: 'cash_advance_settle:${advance.id}',
        ),
      );
    }

    final newSettled = advance.settledAmount + total;
    final fully = newSettled + 1e-9 >= advance.amount;
    final note = [
      if (advance.notes != null && advance.notes!.isNotEmpty) advance.notes,
      if (spent.isNotEmpty)
        'SETTLED ${total.toStringAsFixed(2)} ${advance.currency} by '
            '$actorName: '
            '${settleAmountMajor > 0 ? '${settleAmountMajor.toStringAsFixed(2)} returned, ' : ''}'
            '${spentTotal.toStringAsFixed(2)} spent '
            '(${spent.map((e) => e.referenceNumber).join(', ')})',
      if (returnedElsewhere)
        'RETURNED ${settleAmountMajor.toStringAsFixed(2)} ${advance.currency} '
            'to $returnAccountName by $actorName',
    ].join('\n');
    // How it was paid back, so the advance can show it later.
    final settlements = [
      ...advance.settlements,
      if (fromSalary != null)
        AdvanceSettlement(
          method: AdvanceSettlementMethod.salary,
          amount: total,
          at: now,
          by: actorName,
          salaryPaymentId: fromSalary.id,
          salaryPeriod: fromSalary.period,
          isTripPayment: fromSalary.isTripSettlement,
        )
      else ...[
        if (settleAmountMajor > 0)
          AdvanceSettlement(
            method: AdvanceSettlementMethod.cashReturned,
            amount: settleAmountMajor,
            at: now,
            by: actorName,
            accountName: returnToFund
                ? (returnAccountName ?? advance.fundAccountName)
                : null,
          ),
        if (spentTotal > 0)
          AdvanceSettlement(
            method: AdvanceSettlementMethod.spent,
            amount: spentTotal,
            at: now,
            by: actorName,
            expenseRefs: spent
                .map((e) => e.referenceNumber)
                .where((r) => r.isNotEmpty)
                .toList(),
          ),
      ],
    ];
    final updated = CashAdvanceModel.fromEntity(
      advance.copyWith(
        settledAmount: newSettled,
        settlements: settlements,
        status: fully
            ? CashAdvanceStatus.settled
            : CashAdvanceStatus.partiallySettled,
        settledAt: fully ? now : advance.settledAt,
        notes: note.isEmpty ? null : note,
      ),
    );
    final batch = firestore.batch();
    for (final e in spent) {
      batch.set(_expenses.doc(e.id), _stripNulls(e.toJson()));
    }
    batch.update(_advances.doc(advanceId), _stripNulls(updated.toJson()));
    await batch.commit();
    if (spent.isNotEmpty) {
      await _writeAudit(
        action: 'advance.settle',
        entityType: 'cash_advance',
        entityId: advanceId,
        actorUserId: actorUserId,
        actorName: actorName,
        detail: 'returned=$settleAmountMajor spent=$spentTotal '
            'expenses=${spent.map((e) => e.referenceNumber).join(',')}',
      );
    }
    return updated;
  }

  @override
  Future<CashAdvanceModel> writeOffCashAdvance({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  }) async {
    final trimmed = reason.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Write-off reason is required');
    }
    final snap = await _advances.doc(advanceId).get();
    if (!snap.exists || snap.data() == null) {
      throw StateError('Advance not found');
    }
    final advance = CashAdvanceModel.fromJson(snap.data()!);
    if (!advance.isOpen) {
      throw StateError('Only open advances can be written off');
    }
    final outstanding = advance.outstanding;
    if (outstanding <= 1e-9) {
      throw StateError('Nothing left to write off');
    }

    final note = [
      if (advance.notes != null && advance.notes!.isNotEmpty) advance.notes,
      'WRITE-OFF ${outstanding.toStringAsFixed(2)} ${advance.currency} '
          'by $actorName: $trimmed',
    ].join('\n');

    final updated = CashAdvanceModel.fromEntity(
      advance.copyWith(
        status: CashAdvanceStatus.writtenOff,
        settledAt: DateTime.now(),
        notes: note,
      ),
    );

    // The loss is a real cost, so it lands in the expense list and reports.
    // Tracking-only: the money left the fund when the advance was issued.
    final now = DateTime.now();
    final expense = ExpenseModel(
      id: _uuid.v4(),
      referenceNumber: await generateReferenceNumber(),
      date: now,
      createdAt: now,
      submittedBy: actorName,
      submittedByRole: 'ADMIN',
      submittedByUserId: actorUserId,
      expenseCategory: advanceWriteOffExpenseCategory,
      expenseType: advanceWriteOffExpenseType,
      description: 'Advance to ${advance.employeeName} written off: '
          '${advance.purpose}',
      amount: outstanding,
      amountMinor: (outstanding * 100).round(),
      currency: advance.currency,
      fundAccountId: advance.fundAccountId,
      fundAccountName: advance.fundAccountName,
      isNonWallet: true,
      status: ExpenseStatus.approved,
      employeeId: advance.employeeId,
      employeeName: advance.employeeName,
      approvedBy: actorName,
      approvedByUserId: actorUserId,
      approvedAt: now,
      notes: trimmed,
      cashAdvanceId: advance.id,
    );

    // Written only if nobody settled or wrote off this advance meanwhile,
    // so the loss is booked once and for the amount really left.
    final advanceRef = _advances.doc(advanceId);
    await _writeIfStill(
      advanceRef,
      conflict: (data) {
        if (data == null) return 'Advance not found';
        final current = CashAdvanceModel.fromJson(data);
        if (current.isOpen &&
            (current.settledAmount - advance.settledAmount).abs() < 1e-9) {
          return null;
        }
        return _changedMeanwhile(
          'advance',
          current.status.displayName.toLowerCase(),
        );
      },
      write: (txn, _) {
        txn.set(_expenses.doc(expense.id), _stripNulls(expense.toJson()));
        txn.update(advanceRef, _stripNulls(updated.toJson()));
      },
    );
    await _writeAudit(
      action: 'advance.write_off',
      entityType: 'cash_advance',
      entityId: advanceId,
      actorUserId: actorUserId,
      actorName: actorName,
      detail: 'outstanding=$outstanding reason=$trimmed',
    );
    return updated;
  }

  // ─── Advance approval workflow ──────────────────────────────

  Future<CashAdvanceModel> _loadAdvance(String advanceId) async {
    final snap = await _advances.doc(advanceId).get();
    if (!snap.exists || snap.data() == null) {
      throw StateError('Advance not found');
    }
    return CashAdvanceModel.fromJson(snap.data()!);
  }

  /// Saves [advance]. With [stillValid], the save only goes through if the
  /// stored advance, read again at the moment of writing, still passes it:
  /// it returns null to go ahead or the problem to show. Without it the
  /// advance is written as is (a new request).
  Future<CashAdvanceModel> _saveAdvance(
    CashAdvanceEntity advance, {
    required String action,
    required String actorName,
    required String actorUserId,
    String? detail,
    String? Function(CashAdvanceModel current)? stillValid,
  }) async {
    final model = CashAdvanceModel.fromEntity(advance);
    final ref = _advances.doc(model.id);
    if (stillValid == null) {
      await ref.set(_stripNulls(model.toJson()));
    } else {
      await _writeIfStill(
        ref,
        conflict: (data) => data == null
            ? 'Advance not found'
            : stillValid(CashAdvanceModel.fromJson(data)),
        write: (txn, _) => txn.set(ref, _stripNulls(model.toJson())),
      );
    }
    await _writeAudit(
      action: action,
      entityType: 'cash_advance',
      entityId: model.id,
      actorUserId: actorUserId,
      actorName: actorName,
      detail: detail,
    );
    return model;
  }

  /// [stillValid] check for [_saveAdvance]: the advance must still pass
  /// [ok], as it did when the action read it.
  static String? Function(CashAdvanceModel) _advanceStill(
    bool Function(CashAdvanceModel current) ok,
  ) =>
      (current) => ok(current)
          ? null
          : _changedMeanwhile(
              'advance',
              current.status.displayName.toLowerCase(),
            );

  void _requireReason(String reason, String what) {
    if (reason.trim().isEmpty) {
      throw ArgumentError('A reason is required to $what');
    }
  }

  Future<CashAdvanceModel> _expireApproval(
    CashAdvanceEntity advance,
    int days,
  ) =>
      _saveAdvance(
        advance.copyWith(
          status: CashAdvanceStatus.cancelled,
          cancelledBy: 'System',
          cancelledAt: DateTime.now(),
          cancelReason: 'Not collected within $days days of approval',
        ),
        action: 'advance.expire',
        actorName: 'System',
        actorUserId: '',
        stillValid: _advanceStill((c) => c.isAwaitingIssue),
      );

  /// The employee's employment type ('internal' / 'external'), after checking
  /// they are still active: inactive staff can't be given company cash.
  Future<String> _activeEmploymentType(
    String employeeId,
    String employeeName,
  ) async {
    if (employeeId.isEmpty) return 'internal';
    final snap = await firestore.collection('employees').doc(employeeId).get();
    final data = snap.data();
    if (snap.exists && data != null && data['isActive'] == false) {
      throw StateError(
        '$employeeName is inactive and cannot be given an advance',
      );
    }
    return (data?['employmentType'] as String?) ?? 'internal';
  }

  /// Blocks [amount] when it would take what the employee owes (open
  /// advances + requests not issued yet) over the policy limit for their
  /// employment type. The limits are in SAR, so only SAR advances count.
  Future<void> _assertAdvanceOwedLimit({
    required CashAdvanceEntity advance,
    required FinancePolicyEntity policy,
  }) async {
    final type =
        await _activeEmploymentType(advance.employeeId, advance.employeeName);
    if (advance.currency != 'SAR') return;
    final limits = policy.advanceOwedLimits(type);
    if (limits.blockAbove <= 0) return;
    final snap = await _advances
        .where('employeeId', isEqualTo: advance.employeeId)
        .get();
    final check = AdvanceOwedCheck.compute(
      advances: snap.docs.map((d) => CashAdvanceModel.fromJson(d.data())),
      employeeId: advance.employeeId,
      amount: advance.amount,
      currency: advance.currency,
      blockAbove: limits.blockAbove,
      warnAbove: limits.warnAbove,
      excludeId: advance.id,
    );
    if (check.isBlocked) {
      final kind = type == 'external' ? 'External' : 'Internal';
      throw StateError(
        '${advance.employeeName} would owe '
        '${check.projected.toStringAsFixed(2)} SAR with this advance. '
        '$kind employees can owe at most '
        '${limits.blockAbove.toStringAsFixed(2)} SAR '
        '(owes ${check.owedNow.toStringAsFixed(2)} now'
        '${check.pending > 0 ? ', ${check.pending.toStringAsFixed(2)} pending' : ''}).',
      );
    }
  }

  @override
  Future<CashAdvanceModel> requestCashAdvance({
    required CashAdvanceModel advance,
  }) async {
    if (advance.amount <= 0) {
      throw ArgumentError('Advance amount must be positive');
    }
    if (advance.purpose.trim().isEmpty) {
      throw ArgumentError('Purpose is required');
    }
    final account = await _getFundAccountOrThrow(advance.fundAccountId);
    if (!account.isActive) {
      throw StateError('${account.name} is closed');
    }
    final policy = await getFinancePolicy();
    await _assertAdvanceOwedLimit(advance: advance, policy: policy);

    final now = DateTime.now();
    return _saveAdvance(
      advance.copyWith(
        status: CashAdvanceStatus.requested,
        settledAmount: 0,
        issuedBy: '',
        issuedByUserId: null,
        issueLedgerEntryId: null,
        settledAt: null,
        requestedAt: advance.requestedAt ?? now,
      ),
      action: 'advance.request',
      actorName: advance.requestedBy ?? '',
      actorUserId: advance.requestedByUserId ?? '',
      detail: '${advance.amount} for ${advance.employeeName}',
    );
  }

  @override
  Future<CashAdvanceModel> approveCashAdvance({
    required String advanceId,
    required String actorName,
    required String actorUserId,
    String? actorEmployeeId,
    bool actorIsAdmin = false,
  }) async {
    final advance = await _loadAdvance(advanceId);
    if (!advance.isAwaitingApproval) {
      throw StateError(
        'This advance is ${advance.status.displayName.toLowerCase()}, '
        'not waiting for approval',
      );
    }
    // Admins and Super Admins may approve their own requests.
    if (!actorIsAdmin &&
        (advance.requestedByUserId ?? '').isNotEmpty &&
        advance.requestedByUserId == actorUserId) {
      throw StateError(
        'You requested this advance, so someone else must approve it',
      );
    }
    if (!actorIsAdmin &&
        (actorEmployeeId ?? '').isNotEmpty &&
        actorEmployeeId == advance.employeeId) {
      throw StateError(
        'This advance is for you, so someone else must approve it',
      );
    }
    final policy = await getFinancePolicy();
    if (policy.advanceNeedsAdmin(advance.amount) && !actorIsAdmin) {
      throw StateError(
        'Advances above '
        '${policy.advanceAdminApprovalAbove.toStringAsFixed(2)} SAR '
        'need an Admin to approve',
      );
    }
    await _assertAdvanceOwedLimit(advance: advance, policy: policy);

    return _saveAdvance(
      advance.copyWith(
        status: CashAdvanceStatus.approved,
        approvedBy: actorName,
        approvedByUserId: actorUserId,
        approvedAt: DateTime.now(),
      ),
      action: 'advance.approve',
      actorName: actorName,
      actorUserId: actorUserId,
      stillValid: _advanceStill((c) => c.isAwaitingApproval),
      detail: '${advance.amount} for ${advance.employeeName}',
    );
  }

  @override
  Future<CashAdvanceModel> rejectCashAdvance({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  }) async {
    _requireReason(reason, 'reject an advance');
    final advance = await _loadAdvance(advanceId);
    if (!advance.isAwaitingApproval) {
      throw StateError(
        'Only advances waiting for approval can be rejected',
      );
    }
    return _saveAdvance(
      advance.copyWith(
        status: CashAdvanceStatus.rejected,
        rejectedBy: actorName,
        rejectedByUserId: actorUserId,
        rejectedAt: DateTime.now(),
        rejectionReason: reason.trim(),
      ),
      action: 'advance.reject',
      actorName: actorName,
      actorUserId: actorUserId,
      stillValid: _advanceStill((c) => c.isAwaitingApproval),
      detail: reason.trim(),
    );
  }

  @override
  Future<CashAdvanceModel> cancelCashAdvance({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  }) async {
    _requireReason(reason, 'cancel an advance');
    final advance = await _loadAdvance(advanceId);
    if (!advance.status.isInWorkflow) {
      throw StateError(
        'Only advances not issued yet can be cancelled',
      );
    }
    return _saveAdvance(
      advance.copyWith(
        status: CashAdvanceStatus.cancelled,
        cancelledBy: actorName,
        cancelledByUserId: actorUserId,
        cancelledAt: DateTime.now(),
        cancelReason: reason.trim(),
      ),
      action: 'advance.cancel',
      actorName: actorName,
      actorUserId: actorUserId,
      stillValid: _advanceStill((c) => c.status.isInWorkflow),
      detail: reason.trim(),
    );
  }

  @override
  Future<CashAdvanceModel> issueApprovedCashAdvance({
    required String advanceId,
    required String fundAccountId,
    String? paymentMethod,
    required DateTime issuedAt,
    required String actorName,
    required String actorUserId,
    String? actorEmployeeId,
  }) async {
    final advance = await _loadAdvance(advanceId);
    if (!advance.isAwaitingIssue) {
      throw StateError(
        advance.isAwaitingApproval
            ? 'This advance has not been approved yet'
            : 'This advance is ${advance.status.displayName.toLowerCase()}, '
                'not waiting to be issued',
      );
    }
    final policy = await getFinancePolicy();
    final days = policy.advanceApprovalExpiryDays;
    if (advance.isApprovalExpired(days)) {
      await _expireApproval(advance, days);
      throw StateError(
        'This approval expired: it was not collected within $days days. '
        'Request the advance again.',
      );
    }
    if ((actorEmployeeId ?? '').isNotEmpty &&
        actorEmployeeId == advance.employeeId) {
      throw StateError(
        'This advance is for you, so someone else must hand over the cash',
      );
    }
    if (advance.approvedAt != null &&
        DayLockEntity.dayKeyFrom(issuedAt)
                .compareTo(DayLockEntity.dayKeyFrom(advance.approvedAt!)) <
            0) {
      throw StateError('An advance cannot be issued before it was approved');
    }
    // The account was chosen at request time and approved with it: the
    // cashier pays from that account, never another.
    if (advance.fundAccountId.isNotEmpty &&
        fundAccountId != advance.fundAccountId) {
      throw StateError(
        'This advance was approved to be paid from '
        '${advance.fundAccountName ?? advance.fundAccountId}; it cannot be '
        'paid from another account',
      );
    }
    final account = await _getFundAccountOrThrow(fundAccountId);
    if (!account.isActive) {
      throw StateError('${account.name} is closed');
    }
    if (account.currency != advance.currency) {
      throw StateError(
        '${account.name} holds ${account.currency}, but the advance is in '
        '${advance.currency}',
      );
    }
    // Other advances may have been issued since this one was approved.
    await _assertAdvanceOwedLimit(advance: advance, policy: policy);

    // Hold the advance while the cash leaves the fund, so a second cashier
    // pressing Issue at the same time cannot pay it out again.
    final ref = _advances.doc(advanceId);
    final claim = await _claim(
      ref,
      action: 'issue',
      actorName: actorName,
      conflict: (data) {
        if (data == null) return 'Advance not found';
        final current = CashAdvanceModel.fromJson(data);
        if (current.isAwaitingIssue) return null;
        return _changedMeanwhile(
          'advance',
          current.status.displayName.toLowerCase(),
        );
      },
    );
    try {
      return await issueCashAdvance(
        advance: CashAdvanceModel.fromEntity(
          advance.copyWith(
            fundAccountId: account.id,
            fundAccountName: account.name,
            issuedBy: actorName,
            issuedByUserId: actorUserId,
            issuedAt: issuedAt,
            paymentMethod:
                account.isPettyCash ? paymentMethod ?? 'cash' : null,
          ),
        ),
      );
    } finally {
      await _release(ref, claim);
    }
  }

  @override
  Future<CashAdvanceModel> requestAdvanceWriteOff({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  }) async {
    _requireReason(reason, 'write off an advance');
    final advance = await _loadAdvance(advanceId);
    if (!advance.isOpen) {
      throw StateError('Only open advances can be written off');
    }
    if (advance.outstanding <= 1e-9) {
      throw StateError('Nothing left to write off');
    }
    if (advance.hasPendingWriteOff) {
      throw StateError('A write-off is already waiting for an Admin');
    }
    return _saveAdvance(
      advance.copyWith(
        writeOffRequestedBy: actorName,
        writeOffRequestedByUserId: actorUserId,
        writeOffRequestedAt: DateTime.now(),
        writeOffReason: reason.trim(),
      ),
      action: 'advance.write_off_request',
      actorName: actorName,
      actorUserId: actorUserId,
      stillValid: (c) => c.hasPendingWriteOff
          ? 'A write-off is already waiting for an Admin'
          : _advanceStill((c) => c.isOpen)(c),
      detail: 'outstanding=${advance.outstanding} reason=${reason.trim()}',
    );
  }

  @override
  Future<CashAdvanceModel> approveAdvanceWriteOff({
    required String advanceId,
    required String actorName,
    required String actorUserId,
  }) async {
    final advance = await _loadAdvance(advanceId);
    if (!advance.hasPendingWriteOff) {
      throw StateError('No write-off is waiting on this advance');
    }
    return writeOffCashAdvance(
      advanceId: advanceId,
      reason: '${advance.writeOffReason ?? ''} '
          '(requested by ${advance.writeOffRequestedBy ?? 'unknown'})',
      actorName: actorName,
      actorUserId: actorUserId,
    );
  }

  @override
  Future<CashAdvanceModel> rejectAdvanceWriteOff({
    required String advanceId,
    required String reason,
    required String actorName,
    required String actorUserId,
  }) async {
    _requireReason(reason, 'reject a write-off');
    final advance = await _loadAdvance(advanceId);
    if (!advance.hasPendingWriteOff) {
      throw StateError('No write-off is waiting on this advance');
    }
    final note = [
      if (advance.notes != null && advance.notes!.isNotEmpty) advance.notes,
      'WRITE-OFF REJECTED by $actorName: ${reason.trim()} '
          '(asked by ${advance.writeOffRequestedBy ?? 'unknown'}: '
          '${advance.writeOffReason ?? ''})',
    ].join('\n');
    // update, not set: the cleared fields must be deleted from the document.
    final ref = _advances.doc(advanceId);
    await _writeIfStill(
      ref,
      conflict: (data) {
        if (data == null) return 'Advance not found';
        if (CashAdvanceModel.fromJson(data).hasPendingWriteOff) return null;
        return 'This write-off was just approved or rejected by someone '
            'else. Nothing was saved.';
      },
      write: (txn, _) => txn.update(ref, {
        'notes': note,
        'writeOffRequestedBy': FieldValue.delete(),
        'writeOffRequestedByUserId': FieldValue.delete(),
        'writeOffRequestedAt': FieldValue.delete(),
        'writeOffReason': FieldValue.delete(),
      }),
    );
    await _writeAudit(
      action: 'advance.write_off_reject',
      entityType: 'cash_advance',
      entityId: advanceId,
      actorUserId: actorUserId,
      actorName: actorName,
      detail: reason.trim(),
    );
    return CashAdvanceModel.fromEntity(
      advance.copyWith(
        notes: note,
        writeOffRequestedBy: null,
        writeOffRequestedByUserId: null,
        writeOffRequestedAt: null,
        writeOffReason: null,
      ),
    );
  }

  // ─── Salaries ───────────────────────────────────────────────

  @override
  Future<List<SalaryStructureModel>> getSalaryStructures() async {
    final snap = await _salaryStructures.get();
    final list =
        snap.docs.map((d) => SalaryStructureModel.fromJson(d.data())).toList();
    list.sort((a, b) => a.employeeName.compareTo(b.employeeName));
    return list;
  }

  @override
  Future<SalaryStructureModel> saveSalaryStructure(
    SalaryStructureModel structure,
  ) async {
    if (structure.employeeId.isEmpty) {
      throw ArgumentError('Employee is required');
    }
    if (structure.basicSalary < 0 || structure.allowances < 0) {
      throw ArgumentError('Salary amounts cannot be negative');
    }
    if (structure.grossSalary <= 0) {
      throw ArgumentError('Monthly salary must be greater than zero');
    }
    await _salaryStructures
        .doc(structure.employeeId)
        .set(structure.toJson(), SetOptions(merge: true));
    await _writeAudit(
      action: 'salary.structure_save',
      entityType: 'salary_structure',
      entityId: structure.employeeId,
      actorName: structure.updatedBy,
      detail:
          '${structure.employeeName} gross=${structure.grossSalary} ${structure.currency}',
    );
    return structure;
  }

  @override
  Future<void> deleteSalaryStructure(String employeeId) async {
    await _salaryStructures.doc(employeeId).delete();
    await _writeAudit(
      action: 'salary.structure_delete',
      entityType: 'salary_structure',
      entityId: employeeId,
    );
  }

  @override
  Future<List<SalaryPaymentModel>> getSalaryPayments({String? period}) async {
    QuerySnapshot<Map<String, dynamic>> snap;
    if (period != null && period.isNotEmpty) {
      snap = await _salaryPayments.where('period', isEqualTo: period).get();
    } else {
      snap = await _salaryPayments.get();
    }
    final list =
        snap.docs.map((d) => SalaryPaymentModel.fromJson(d.data())).toList();
    list.sort((a, b) {
      final byPeriod = b.period.compareTo(a.period);
      if (byPeriod != 0) return byPeriod;
      return a.employeeName.compareTo(b.employeeName);
    });
    return list;
  }

  @override
  Future<List<SalaryPaymentModel>> generateSalaryRun({
    required String period,
    required String actorName,
    String? actorUserId,
  }) async {
    final structures =
        (await getSalaryStructures()).where((s) => s.isActive).toList();
    final existing = await getSalaryPayments(period: period);
    final existingEmployeeIds = existing
        .where((p) => p.kind == SalaryPaymentKind.salary)
        .map((p) => p.employeeId)
        .toSet();

    final now = DateTime.now();
    final candidates = <SalaryPaymentModel>[];

    for (final s in structures) {
      if (existingEmployeeIds.contains(s.employeeId)) continue;
      final net = SalaryPaymentEntity.computeNet(
        basicSalary: s.basicSalary,
        allowances: s.allowances,
      );
      final payment = SalaryPaymentModel(
        id: SalaryPaymentEntity.buildId(period, s.employeeId),
        period: period,
        employeeId: s.employeeId,
        employeeName: s.employeeName,
        position: s.position,
        basicSalary: s.basicSalary,
        allowances: s.allowances,
        netAmount: net,
        netAmountMinor: (net * 100).round(),
        currency: s.currency,
        fundAccountId: s.defaultFundAccountId,
        status: SalaryPaymentStatus.pending,
        createdAt: now,
        createdBy: actorName,
      );
      candidates.add(payment);
    }

    // Two people generating the same month at once must not overwrite each
    // other's rows (one may already be finalized), so each row is created
    // only if it is still missing when the transaction runs.
    final created = candidates.isEmpty
        ? <SalaryPaymentModel>[]
        : await firestore.runTransaction<List<SalaryPaymentModel>>(
            (txn) async {
              final missing = <SalaryPaymentModel>[];
              for (final payment in candidates) {
                final snap = await txn.get(_salaryPayments.doc(payment.id));
                if (!snap.exists) missing.add(payment);
              }
              for (final payment in missing) {
                txn.set(_salaryPayments.doc(payment.id), payment.toJson());
              }
              return missing;
            },
          );

    if (created.isNotEmpty) {
      await _writeAudit(
        action: 'salary.run_generate',
        entityType: 'salary_run',
        entityId: period,
        actorUserId: actorUserId,
        actorName: actorName,
        detail: '${created.length} salaries generated',
      );
    }

    return getSalaryPayments(period: period);
  }

  @override
  Future<SalaryPaymentModel> saveSalaryPayment(
    SalaryPaymentModel payment,
  ) async {
    if (payment.netAmount < 0) {
      throw ArgumentError('Net salary cannot be negative');
    }
    final ref = _salaryPayments.doc(payment.id);
    final snap = await ref.get();
    if (snap.exists && snap.data() != null) {
      final existing = SalaryPaymentModel.fromJson(snap.data()!);
      if (!existing.status.canEdit) {
        throw StateError(_lockedMessage(existing.status));
      }
    }
    // Finalizing goes through [finalizeSalaryPayment] only, so a plain save
    // can never skip its checks.
    final pending = SalaryPaymentModel.fromEntity(
      payment.copyWith(status: SalaryPaymentStatus.pending),
    );
    await _writeIfStill(
      ref,
      conflict: _salaryStill((s) => s.canEdit, mayBeNew: true),
      write: (txn, _) =>
          txn.set(ref, pending.toJson(), SetOptions(merge: true)),
    );
    return pending;
  }

  /// [_writeIfStill] conflict check for a salary row: it must exist (unless
  /// [mayBeNew]) and its stored status must still pass [ok].
  static String? Function(Map<String, dynamic>?) _salaryStill(
    bool Function(SalaryPaymentStatus status) ok, {
    bool mayBeNew = false,
  }) =>
      (data) {
        if (data == null) return mayBeNew ? null : 'Salary record not found';
        final status = SalaryPaymentModel.fromJson(data).status;
        if (ok(status)) return null;
        return _changedMeanwhile('salary', status.displayName.toLowerCase());
      };

  static String _lockedMessage(SalaryPaymentStatus status) =>
      switch (status) {
        SalaryPaymentStatus.finalized =>
          'This salary is finalized. Reopen it before changing the amounts.',
        SalaryPaymentStatus.paid =>
          'This salary is already paid. Void it first.',
        SalaryPaymentStatus.voided => 'This salary was voided.',
        SalaryPaymentStatus.pending => '',
      };

  /// Leave deduction and net pay worked out from [payment]'s own components,
  /// with [advanceRecovery] taken off. Throws when the figures don't add up.
  ({double leaveDeduction, double net}) _computeSalaryNet(
    SalaryPaymentEntity payment,
    double advanceRecovery,
  ) {
    if (payment.basicSalary < 0 ||
        payment.allowances < 0 ||
        payment.extraAllowance < 0 ||
        payment.deductions < 0 ||
        advanceRecovery < 0) {
      throw StateError('Salary amounts cannot be negative');
    }
    final daysInMonth = SalaryPaymentEntity.daysInPeriod(payment.period);
    if (payment.leaveDays < 0 || payment.leaveDays > daysInMonth) {
      throw StateError('Leave days must be between 0 and $daysInMonth');
    }
    // Trip settlements have no leave.
    final leaveDeduction = payment.isTripSettlement
        ? 0.0
        : SalaryPaymentEntity.leaveDeductionFor(
            basicSalary: payment.basicSalary,
            allowances: payment.allowances,
            leaveDays: payment.leaveDays,
            daysInMonth: daysInMonth,
          );
    final net = SalaryPaymentEntity.computeNet(
      basicSalary: payment.basicSalary,
      allowances: payment.allowances,
      extraAllowance: payment.extraAllowance,
      leaveDeduction: leaveDeduction,
      deductions: payment.deductions,
      advanceRecovery: advanceRecovery,
    );
    if (net <= 0 && advanceRecovery <= 0) {
      throw StateError('Net salary must be greater than zero');
    }
    if (payment.grossSalary -
            leaveDeduction -
            payment.deductions -
            advanceRecovery <
        -1e-9) {
      throw StateError(
        'Leave, deductions and advance recovery exceed gross pay',
      );
    }
    return (leaveDeduction: leaveDeduction, net: net);
  }

  @override
  Future<SalaryPaymentModel> finalizeSalaryPayment({
    required SalaryPaymentModel payment,
    required String actorName,
    String? actorUserId,
  }) async {
    final ref = _salaryPayments.doc(payment.id);
    final snap = await ref.get();
    if (snap.exists && snap.data() != null) {
      final existing = SalaryPaymentModel.fromJson(snap.data()!);
      if (!existing.status.canFinalize) {
        throw StateError(_lockedMessage(existing.status));
      }
    }

    final fundAccountId = payment.fundAccountId;
    if (fundAccountId == null || fundAccountId.isEmpty) {
      throw StateError('Choose the fund account this is paid from');
    }
    final accSnap = await _accounts.doc(fundAccountId).get();
    if (!accSnap.exists || accSnap.data() == null) {
      throw StateError('Fund account not found');
    }
    final account = FundAccountModel.fromJson(accSnap.data()!);
    if (!account.isActive) {
      throw StateError('Fund account is inactive');
    }
    if (account.currency != payment.currency) {
      throw StateError(
        'Account currency ${account.currency} does not match salary currency '
        '${payment.currency}',
      );
    }

    final recovery = (payment.advanceRecovery * 100).round() / 100.0;
    if (recovery > 0) {
      final advSnap = await _advances
          .where('employeeId', isEqualTo: payment.employeeId)
          .get();
      final outstanding = SalaryPaymentEntity.totalOutstanding(
        advSnap.docs.map((d) => CashAdvanceModel.fromJson(d.data())).toList(),
      );
      if (recovery > outstanding + 1e-9) {
        throw StateError(
          'Advance recovery ${recovery.toStringAsFixed(2)} exceeds the '
          '${outstanding.toStringAsFixed(2)} ${payment.employeeName} still owes',
        );
      }
    }

    final totals = _computeSalaryNet(payment, recovery);
    final now = DateTime.now();
    final finalized = SalaryPaymentModel.fromEntity(
      payment.copyWith(
        status: SalaryPaymentStatus.finalized,
        leaveDays: payment.isTripSettlement ? 0 : payment.leaveDays,
        leaveDeduction: totals.leaveDeduction,
        advanceRecovery: recovery,
        // Which advances are settled is decided when the money moves.
        advanceRecoveries: const {},
        netAmount: totals.net,
        netAmountMinor: (totals.net * 100).round(),
        fundAccountName: account.name,
        finalizedAt: now,
        finalizedBy: actorName,
        finalizedByUserId: actorUserId,
      ),
    );
    // Not null-stripped: a note or deduction cleared by the finalizer must
    // overwrite the old value.
    await _writeIfStill(
      ref,
      conflict: _salaryStill((s) => s.canFinalize, mayBeNew: true),
      write: (txn, _) =>
          txn.set(ref, finalized.toJson(), SetOptions(merge: true)),
    );
    await _writeAudit(
      action: 'salary.finalize',
      entityType: 'salary_payment',
      entityId: payment.id,
      actorUserId: actorUserId,
      actorName: actorName,
      detail:
          '${payment.kind.name} ${payment.employeeName} ${payment.period} '
          'net=${totals.net} ${payment.currency} '
          'advanceRecovery=$recovery from ${account.name}',
    );
    return finalized;
  }

  @override
  Future<SalaryPaymentModel> reopenSalaryPayment({
    required String paymentId,
    required String actorName,
    String? actorUserId,
  }) async {
    final ref = _salaryPayments.doc(paymentId);
    final snap = await ref.get();
    if (!snap.exists || snap.data() == null) {
      throw StateError('Salary record not found');
    }
    final payment = SalaryPaymentModel.fromJson(snap.data()!);
    if (!payment.status.canReopen) {
      throw StateError(
        'Only a finalized, unpaid salary can be reopened '
        '(this one is ${payment.status.displayName.toLowerCase()})',
      );
    }
    await _writeIfStill(
      ref,
      conflict: _salaryStill((s) => s.canReopen),
      write: (txn, _) => txn.update(ref, {
        'status': SalaryPaymentStatus.pending.name,
        'finalizedAt': FieldValue.delete(),
        'finalizedBy': FieldValue.delete(),
        'finalizedByUserId': FieldValue.delete(),
      }),
    );
    await _writeAudit(
      action: 'salary.reopen',
      entityType: 'salary_payment',
      entityId: paymentId,
      actorUserId: actorUserId,
      actorName: actorName,
      detail: '${payment.employeeName} ${payment.period}',
    );
    final fresh = await ref.get();
    return SalaryPaymentModel.fromJson(fresh.data()!);
  }

  @override
  Future<void> deleteSalaryPayment(String paymentId) async {
    final snap = await _salaryPayments.doc(paymentId).get();
    if (!snap.exists || snap.data() == null) return;
    final payment = SalaryPaymentModel.fromJson(snap.data()!);
    if (!payment.status.canDelete) {
      throw StateError('Only unpaid salaries can be removed. Void instead.');
    }
    final ref = _salaryPayments.doc(paymentId);
    await _writeIfStill(
      ref,
      conflict: _salaryStill((s) => s.canDelete, mayBeNew: true),
      write: (txn, data) {
        if (data != null) txn.delete(ref);
      },
    );
    await _writeAudit(
      action: 'salary.delete_pending',
      entityType: 'salary_payment',
      entityId: paymentId,
      detail: '${payment.employeeName} ${payment.period}',
    );
  }

  @override
  Future<SalaryPaymentModel> paySalary({
    required String paymentId,
    required String fundAccountId,
    required String actorName,
    String? actorUserId,
    String paymentMethod = 'cash',
    Map<String, double> advanceRecoveries = const {},
  }) async {
    // Hold the salary while the money moves: a second person pressing Pay
    // at the same time is stopped here instead of paying it twice.
    final ref = _salaryPayments.doc(paymentId);
    final claim = await _claim(
      ref,
      action: 'pay',
      actorName: actorName,
      conflict: (data) {
        if (data == null) return 'Salary record not found';
        final status = SalaryPaymentModel.fromJson(data).status;
        if (status.canPay) return null;
        return status == SalaryPaymentStatus.pending
            ? 'This salary has not been finalized yet'
            : 'Salary is already ${status.displayName.toLowerCase()}';
      },
    );
    try {
      return await _payClaimedSalary(
        paymentId: paymentId,
        fundAccountId: fundAccountId,
        actorName: actorName,
        actorUserId: actorUserId,
        paymentMethod: paymentMethod,
        advanceRecoveries: advanceRecoveries,
      );
    } finally {
      await _release(ref, claim);
    }
  }

  /// [paySalary] once the salary row is claimed.
  Future<SalaryPaymentModel> _payClaimedSalary({
    required String paymentId,
    required String fundAccountId,
    required String actorName,
    String? actorUserId,
    required String paymentMethod,
    required Map<String, double> advanceRecoveries,
  }) async {
    final snap = await _salaryPayments.doc(paymentId).get();
    if (!snap.exists || snap.data() == null) {
      throw StateError('Salary record not found');
    }
    final payment = SalaryPaymentModel.fromJson(snap.data()!);
    if (!payment.status.canPay) {
      throw StateError(
        payment.status == SalaryPaymentStatus.pending
            ? 'This salary has not been finalized yet'
            : 'Salary is already ${payment.status.displayName.toLowerCase()}',
      );
    }
    // The finalizer chose the account; the payer cannot switch it.
    final finalizedAccountId = payment.fundAccountId;
    if (finalizedAccountId != null &&
        finalizedAccountId.isNotEmpty &&
        finalizedAccountId != fundAccountId) {
      throw StateError(
        'This salary was finalized to be paid from '
        '${payment.fundAccountName ?? 'another account'}',
      );
    }

    final accSnap = await _accounts.doc(fundAccountId).get();
    if (!accSnap.exists || accSnap.data() == null) {
      throw StateError('Fund account not found');
    }
    final account = FundAccountModel.fromJson(accSnap.data()!);
    if (!account.isActive) {
      throw StateError('Fund account is inactive');
    }
    if (account.currency != payment.currency) {
      throw StateError(
        'Account currency ${account.currency} does not match salary currency '
        '${payment.currency}',
      );
    }

    final now = DateTime.now();

    // ── Petty cash rules ───────────────────────────────────────
    // Same gates an expense payment goes through: the day must not be locked
    // by a verified session, and a petty cash wallet must have a session open.
    await _throwIfDayLocked(fundAccountId, now);
    await _requireOpenSessionIfPetty(account, 'pay salary from');

    // ── Advance recovery ───────────────────────────────────────
    // Validate every advance before any money moves, so a bad entry cannot
    // leave a half-applied payment behind.
    final recoveries = <String, double>{};
    var totalRecovery = 0.0;
    for (final entry in advanceRecoveries.entries) {
      final amount = (entry.value * 100).round() / 100.0;
      if (amount <= 0) continue;
      final advSnap = await _advances.doc(entry.key).get();
      if (!advSnap.exists || advSnap.data() == null) {
        throw StateError('Cash advance ${entry.key} not found');
      }
      final advance = CashAdvanceModel.fromJson(advSnap.data()!);
      if (advance.employeeId != payment.employeeId) {
        throw StateError(
          'Advance ${advance.id} belongs to ${advance.employeeName}, '
          'not ${payment.employeeName}',
        );
      }
      if (!advance.isOpen) {
        throw StateError(
          'Advance for ${advance.employeeName} is already '
          '${advance.status.displayName.toLowerCase()}',
        );
      }
      if (amount > advance.outstanding + 1e-9) {
        throw StateError(
          'Recovery ${amount.toStringAsFixed(2)} exceeds the outstanding '
          '${advance.outstanding.toStringAsFixed(2)} on this advance',
        );
      }
      recoveries[entry.key] = amount;
      totalRecovery += amount;
    }

    // The finalizer fixed how much is recovered; only how it spreads over the
    // employee's advances is worked out now.
    if ((totalRecovery - payment.advanceRecovery).abs() > 0.005) {
      throw StateError(
        'Advance recovery ${totalRecovery.toStringAsFixed(2)} does not match '
        'the finalized ${payment.advanceRecovery.toStringAsFixed(2)}. '
        'Ask the finalizer to reopen this salary.',
      );
    }

    // Hold the advances being recovered too, before any money moves, so
    // nobody settles them in the middle of this payment.
    final advanceClaims = <String, String>{};
    try {
      for (final entry in recoveries.entries) {
        advanceClaims[entry.key] = await _claim(
          _advances.doc(entry.key),
          action: 'salary recovery',
          actorName: actorName,
          conflict: (data) {
            if (data == null) return 'Cash advance ${entry.key} not found';
            final current = CashAdvanceModel.fromJson(data);
            if (current.isOpen &&
                entry.value <= current.outstanding + 1e-9) {
              return null;
            }
            return 'The advance for ${current.employeeName} changed '
                'meanwhile (now ${current.status.displayName.toLowerCase()}, '
                '${current.outstanding.toStringAsFixed(2)} outstanding). '
                'Ask the finalizer to reopen this salary.';
          },
        );
      }

      // Net (and the leave deduction feeding it) is always recomputed here —
      // never trusted from the UI.
      final totals = _computeSalaryNet(payment, totalRecovery);
      final leaveDeduction = totals.leaveDeduction;
      final net = totals.net;
      final payable = payment.copyWith(
        leaveDays: payment.isTripSettlement ? 0 : payment.leaveDays,
        leaveDeduction: leaveDeduction,
      );

      final netMinor = (net * 100).round();
      FundTransactionModel? tx;
      String? expenseId;

      // Net can legitimately be zero when the whole salary goes to repaying an
      // advance — then no cash moves and there is nothing to post.
      if (netMinor > 0) {
        final bucket = _resolvePaymentBucket(
          paymentMethod: paymentMethod,
          cashBalance: account.cashBalance,
          stcPayBalance: account.stcPayBalance,
        );
        if (account.currentBalanceMinor - netMinor < 0) {
          throw StateError(
            'Insufficient fund balance '
            '(have ${account.currentBalance.toStringAsFixed(2)}, '
            'need ${net.toStringAsFixed(2)} ${payment.currency})',
          );
        }
        if (bucket == FundBucket.cash && account.cashBalance + 1e-9 < net) {
          throw StateError(
            'Insufficient cash balance '
            '(have ${account.cashBalance.toStringAsFixed(2)}, '
            'need ${net.toStringAsFixed(2)}). '
            'Deposit cash into this wallet first, or pay by STC Pay.',
          );
        }
        if (bucket == FundBucket.stcPay && account.stcPayBalance + 1e-9 < net) {
          throw StateError(
            'Insufficient STC Pay balance '
            '(have ${account.stcPayBalance.toStringAsFixed(2)}, '
            'need ${net.toStringAsFixed(2)}). '
            'Top up STC Pay first, or pay in cash.',
          );
        }

        tx = await postFundMovement(
          PostFundRequest(
            fundAccountId: fundAccountId,
            type: FundTransactionType.expensePayment,
            amountMajor: net,
            currency: payment.currency,
            description: _salaryLabel(payment),
            performedBy: actorName,
            performedByUserId: actorUserId,
            bucket: bucket,
            credit: false,
            date: now,
            auditNote: 'salary:${payment.id}',
          ),
        );

        // Mirror the salary into `expenses` so payroll shows up in the expense
        // list, category reports and petty cash session sheets. The shared
        // ledgerEntryId is what stops it being counted twice.
        expenseId = _uuid.v4();
        final expense = ExpenseModel(
          id: expenseId,
          referenceNumber: await generateReferenceNumber(),
          date: now,
          createdAt: now,
          submittedBy: actorName,
          submittedByRole: 'ADMIN',
          submittedByUserId: actorUserId,
          expenseCategory: salaryExpenseCategory,
          expenseType: payment.isTripSettlement
              ? driverTripExpenseType
              : salaryExpenseType,
          description: _salaryLabel(payment),
          paymentMethod: paymentMethod,
          amount: net,
          currency: payment.currency,
          amountMinor: netMinor,
          fundAccountId: fundAccountId,
          fundAccountName: account.name,
          status: ExpenseStatus.paid,
          employeeId: payment.employeeId,
          employeeName: payment.employeeName,
          // The finalizer approved the amount; the payer handed it over.
          approvedBy: payment.finalizedBy ?? actorName,
          approvedByUserId: payment.finalizedByUserId ?? actorUserId,
          approvedAt: payment.finalizedAt ?? now,
          ledgerEntryId: tx.id,
          paidBy: actorName,
          paidByUserId: actorUserId,
          paidAt: now,
          balanceAfter: tx.balanceAfter,
          balanceAfterMinor: (tx.balanceAfter * 100).round(),
          notes: _salaryBreakdownNote(payable, totalRecovery),
          salaryPaymentId: payment.id,
        );
        await _expenses.doc(expenseId).set(_stripNulls(expense.toJson()));
      }

      // Settle the advances only after the money side succeeded.
      for (final entry in recoveries.entries) {
        // This payment already holds the advance (claimed above).
        await _settleClaimedAdvance(
          advanceId: entry.key,
          settleAmountMajor: entry.value,
          spentExpenses: const [],
          spentTotal: 0,
          total: entry.value,
          actorName: actorName,
          actorUserId: actorUserId ?? '',
          // The cash never left the fund — it was withheld from this salary —
          // so no deposit is posted back.
          returnToFund: false,
          fromSalary: payment,
        );
      }

      final updated = SalaryPaymentModel.fromEntity(
        payable.copyWith(
          status: SalaryPaymentStatus.paid,
          advanceRecovery: totalRecovery,
          advanceRecoveries: recoveries,
          netAmount: net,
          netAmountMinor: netMinor,
          fundAccountId: fundAccountId,
          fundAccountName: account.name,
          paymentMethod: paymentMethod,
          expenseId: expenseId,
          paidAt: now,
          paidBy: actorName,
          paidByUserId: actorUserId,
          ledgerEntryId: tx?.id,
        ),
      );
      await _salaryPayments.doc(paymentId).set(
            _stripNulls(updated.toJson()),
            SetOptions(merge: true),
          );
      await _writeAudit(
        action: 'salary.pay',
        entityType: 'salary_payment',
        entityId: paymentId,
        actorUserId: actorUserId,
        actorName: actorName,
        detail:
            '${payment.kind.name} ${payment.employeeName} net=$net ${payment.currency} '
            'advanceRecovery=$totalRecovery from ${account.name} ($paymentMethod)',
      );
      return updated;
    } finally {
      for (final claim in advanceClaims.entries) {
        await _release(_advances.doc(claim.key), claim.value);
      }
    }
  }

  @override
  Future<SalaryPaymentModel> voidSalaryPayment({
    required String paymentId,
    required String reason,
    required String actorName,
    String? actorUserId,
  }) async {
    final trimmed = reason.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Void reason is required');
    }
    // Hold the salary while the reversal posts, so it is reversed once.
    final ref = _salaryPayments.doc(paymentId);
    final claim = await _claim(
      ref,
      action: 'void',
      actorName: actorName,
      conflict: _salaryStill((s) => s.canVoid),
    );
    try {
      return await _voidClaimedSalary(
        paymentId: paymentId,
        trimmed: trimmed,
        actorName: actorName,
        actorUserId: actorUserId,
      );
    } finally {
      await _release(ref, claim);
    }
  }

  /// [voidSalaryPayment] once the salary row is claimed.
  Future<SalaryPaymentModel> _voidClaimedSalary({
    required String paymentId,
    required String trimmed,
    required String actorName,
    String? actorUserId,
  }) async {
    final snap = await _salaryPayments.doc(paymentId).get();
    if (!snap.exists || snap.data() == null) {
      throw StateError('Salary record not found');
    }
    final payment = SalaryPaymentModel.fromJson(snap.data()!);
    if (!payment.status.canVoid) {
      throw StateError('Only paid salaries can be voided');
    }

    final now = DateTime.now();
    String? reverseId;

    if (payment.ledgerEntryId != null &&
        payment.fundAccountId != null &&
        payment.fundAccountId!.isNotEmpty &&
        payment.netAmount > 0) {
      final tx = await postFundMovement(
        PostFundRequest(
          fundAccountId: payment.fundAccountId!,
          type: FundTransactionType.reversal,
          amountMajor: payment.netAmount,
          currency: payment.currency,
          description: 'Void ${_salaryLabel(payment)}: $trimmed',
          performedBy: actorName,
          performedByUserId: actorUserId,
          reversesTransactionId: payment.ledgerEntryId,
          bucket: _bucketFromPaymentMethod(payment.paymentMethod),
          credit: true,
          date: now,
          auditNote: 'salary_void:${payment.id}',
        ),
      );
      reverseId = tx.id;
    }

    // Put any recovered amounts back on the advances they came off.
    // Read and written in one transaction, so a settlement landing at the
    // same moment is not overwritten.
    for (final entry in payment.advanceRecoveries.entries) {
      final advRef = _advances.doc(entry.key);
      await firestore.runTransaction<String>((txn) async {
        final advSnap = await txn.get(advRef);
        if (!advSnap.exists || advSnap.data() == null) return '';
        final advance = CashAdvanceModel.fromJson(advSnap.data()!);
        final restored = advance.settledAmount - entry.value;
        final newSettled = restored < 0 ? 0.0 : restored;
        final newStatus = newSettled <= 1e-9
            ? CashAdvanceStatus.open
            : (newSettled + 1e-9 >= advance.amount
                ? CashAdvanceStatus.settled
                : CashAdvanceStatus.partiallySettled);
        // This salary no longer paid any of it back.
        final settlements = advance.settlements
            .where((x) => x.salaryPaymentId != payment.id)
            .map(CashAdvanceModel.settlementToJson)
            .toList();
        txn.update(advRef, {
          'settledAmount': newSettled,
          'status': newStatus.name,
          'settlements': settlements,
          if (newStatus != CashAdvanceStatus.settled)
            'settledAt': FieldValue.delete(),
        });
        return '';
      });
    }

    // Void the mirrored expense so the expense list agrees with payroll.
    if (payment.expenseId != null && payment.expenseId!.isNotEmpty) {
      await _expenses.doc(payment.expenseId!).set(
        _stripNulls({
          'status': ExpenseStatus.voided.name,
          'voidedBy': actorName,
          'voidedByUserId': actorUserId,
          'voidedAt': now.toIso8601String(),
          'voidReason': trimmed,
          'reverseLedgerEntryId': reverseId,
        }),
        SetOptions(merge: true),
      );
    }

    final updated = SalaryPaymentModel.fromEntity(
      payment.copyWith(
        status: SalaryPaymentStatus.voided,
        voidedAt: now,
        voidedBy: actorName,
        voidReason: trimmed,
        reverseLedgerEntryId: reverseId,
      ),
    );
    await _salaryPayments.doc(paymentId).set(
          _stripNulls(updated.toJson()),
          SetOptions(merge: true),
        );
    await _writeAudit(
      action: 'salary.void',
      entityType: 'salary_payment',
      entityId: paymentId,
      actorUserId: actorUserId,
      actorName: actorName,
      detail: '${payment.employeeName} reason=$trimmed',
    );
    return updated;
  }

  static const _monthNames = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  /// "Salary Sep 2026 — Ahmed Ali" (or "Trip Payment …" for an external
  /// driver), falling back to the raw period.
  String _salaryLabel(SalaryPaymentEntity payment) {
    final prefix = payment.kind.displayName;
    final parts = payment.period.split('-');
    if (parts.length == 2) {
      final month = int.tryParse(parts[1]);
      if (month != null && month >= 1 && month <= 12) {
        return '$prefix ${_monthNames[month - 1]} ${parts[0]} — '
            '${payment.employeeName}';
      }
    }
    return '$prefix ${payment.period} — ${payment.employeeName}';
  }

  String _salaryBreakdownNote(
    SalaryPaymentEntity payment,
    double advanceRecovery,
  ) {
    final parts = payment.isTripSettlement
        ? <String>[
            'Trip earnings ${payment.basicSalary.toStringAsFixed(2)}'
                '${payment.tripCount != null ? ' (${payment.tripCount} trips)' : ''}',
          ]
        : <String>[
            'Basic ${payment.basicSalary.toStringAsFixed(2)}',
            'Allowances ${payment.allowances.toStringAsFixed(2)}',
          ];
    if (payment.extraAllowance > 0) {
      parts.add(
        '${payment.isTripSettlement ? 'Extra' : 'Extra allowance'} '
        '${payment.extraAllowance.toStringAsFixed(2)}'
        '${payment.extraAllowanceNote != null ? ' (${payment.extraAllowanceNote})' : ''}',
      );
    }
    if (payment.leaveDeduction > 0) {
      parts.add(
        'Leave ${payment.leaveDays} '
        '${payment.leaveDays == 1 ? 'day' : 'days'} '
        '-${payment.leaveDeduction.toStringAsFixed(2)}',
      );
    }
    if (payment.deductions > 0) {
      parts.add(
        'Deductions -${payment.deductions.toStringAsFixed(2)}'
        '${payment.deductionNote != null ? ' (${payment.deductionNote})' : ''}',
      );
    }
    if (advanceRecovery > 0) {
      parts.add('Advance recovery -${advanceRecovery.toStringAsFixed(2)}');
    }
    return parts.join(' · ');
  }

  // ─── Policy (with 5-minute memory cache) ───────────────────

  FinancePolicyEntity? _cachedPolicy;
  DateTime? _policyCachedAt;
  static const _policyCacheDuration = Duration(minutes: 5);

  @override
  Future<FinancePolicyEntity> getFinancePolicy() async {
    if (_cachedPolicy != null &&
        _policyCachedAt != null &&
        DateTime.now().difference(_policyCachedAt!) < _policyCacheDuration) {
      return _cachedPolicy!;
    }
    final snap = await _policyDoc.get();
    if (!snap.exists) {
      _cachedPolicy = const FinancePolicyEntity();
    } else {
      _cachedPolicy = FinancePolicyEntity.fromJson(snap.data());
    }
    _policyCachedAt = DateTime.now();
    return _cachedPolicy!;
  }

  @override
  Future<void> saveFinancePolicy(FinancePolicyEntity policy) async {
    _cachedPolicy = policy;
    _policyCachedAt = DateTime.now();
    await _policyDoc.set(policy.toJson(), SetOptions(merge: true));
  }

  @override
  Future<String> uploadClosingSheet(XFile file, String sessionId) async {
    final ext = file.name.split('.').last;
    final ref = storage.ref('petty_cash/$sessionId/closing_sheet.$ext');
    final bytes = await file.readAsBytes();
    final metadata = SettableMetadata(contentType: _getMimeType(ext));
    await trackUpload(ref.putData(bytes, metadata), label: 'closing sheet');
    return ref.getDownloadURL();
  }

  // ─── Categories ─────────────────────────────────────────────

  @override
  Future<List<ExpenseCategoryModel>> getExpenseCategories() async {
    final snapshot =
        await firestore.collection('expense_categories').orderBy('name').get();
    return snapshot.docs
        .map((d) => ExpenseCategoryModel.fromJson(d.data()))
        .toList();
  }

  @override
  Future<void> insertExpenseCategory(ExpenseCategoryModel category) async {
    await firestore
        .collection('expense_categories')
        .doc(category.id)
        .set(category.toJson());
  }

  @override
  Future<void> updateExpenseCategory(ExpenseCategoryModel category) async {
    await firestore
        .collection('expense_categories')
        .doc(category.id)
        .update(category.toJson());
  }

  @override
  Future<void> deleteExpenseCategory(String id) async {
    await firestore.collection('expense_categories').doc(id).delete();
  }

  @override
  Future<int> countExpensesUsing({
    required String category,
    String? type,
  }) async {
    // Expenses keep the name as typed at the time, so older rows may differ
    // in case or spacing from the master record.
    List<String> variants(String s) {
      final t = s.trim();
      return {s, t, t.toUpperCase(), t.toLowerCase()}
          .where((v) => v.isNotEmpty)
          .toList();
    }

    if (type == null) {
      final agg = await _expenses
          .where('expenseCategory', whereIn: variants(category))
          .count()
          .get();
      return agg.count ?? 0;
    }
    // A type name can repeat across categories, so match the category here.
    final snap =
        await _expenses.where('expenseType', whereIn: variants(type)).get();
    final cat = category.trim().toLowerCase();
    return snap.docs
        .where((d) =>
            ((d.data()['expenseCategory'] as String?) ?? '')
                .trim()
                .toLowerCase() ==
            cat)
        .length;
  }

  // ─── Account Types ──────────────────────────────────────────

  @override
  Future<List<FundAccountTypeModel>> getFundAccountTypes() async {
    final snapshot = await firestore
        .collection('fund_account_types')
        .orderBy('createdAt')
        .get();

    if (snapshot.docs.isEmpty) {
      // Auto-seed default types (Bank, Petty Cash, STC Pay)
      final defaults = FundAccountTypeEntity.defaultTypes
          .map((e) => FundAccountTypeModel.fromEntity(e))
          .toList();
      for (final d in defaults) {
        await firestore
            .collection('fund_account_types')
            .doc(d.id)
            .set(d.toJson());
      }
      return defaults;
    }

    final loaded = snapshot.docs
        .map((d) => FundAccountTypeModel.fromJson(d.data()))
        .toList();

    // Ensure all system default types exist if not present in collection
    final loadedIds = loaded.map((e) => e.id).toSet();
    final missingDefaults = FundAccountTypeEntity.defaultTypes
        .where((d) => !loadedIds.contains(d.id))
        .map((e) => FundAccountTypeModel.fromEntity(e))
        .toList();

    for (final d in missingDefaults) {
      await firestore
          .collection('fund_account_types')
          .doc(d.id)
          .set(d.toJson());
      loaded.add(d);
    }

    return loaded;
  }

  @override
  Future<void> insertFundAccountType(FundAccountTypeModel type) async {
    await firestore
        .collection('fund_account_types')
        .doc(type.id)
        .set(type.toJson());
  }

  @override
  Future<void> updateFundAccountType(FundAccountTypeModel type) async {
    await firestore
        .collection('fund_account_types')
        .doc(type.id)
        .update(type.toJson());
  }

  @override
  Future<void> deleteFundAccountType(String id) async {
    await firestore.collection('fund_account_types').doc(id).delete();
  }

  // ─── Helpers ────────────────────────────────────────────────

  FundBucket _bucketFromPaymentMethod(String method) {
    final m = method.toLowerCase();
    if (m == 'cash') return FundBucket.cash;
    if (m.contains('stc')) return FundBucket.stcPay;
    return FundBucket.total;
  }

  /// Prefer cash/STC split when those buckets are funded; otherwise total-only.
  /// Avoids approve failing when deposits only raised [currentBalance].
  FundBucket _resolvePaymentBucket({
    required String paymentMethod,
    required double cashBalance,
    required double stcPayBalance,
  }) {
    final preferred = _bucketFromPaymentMethod(paymentMethod);
    final usesSplit = cashBalance > 1e-9 || stcPayBalance > 1e-9;
    if (!usesSplit) return FundBucket.total;
    return preferred;
  }

  /// Firestore [update] rejects null field values (especially on web).
  Map<String, dynamic> _stripNulls(Map<String, dynamic> data) {
    final out = <String, dynamic>{};
    data.forEach((key, value) {
      if (value != null) out[key] = value;
    });
    return out;
  }

  String _unwrapFirebaseError(Object e) {
    final s = e.toString();
    // Flutter web wraps real errors in this opaque message.
    if (s.contains('Dart exception thrown from converted Future') ||
        s.contains('Stacktrace: null')) {
      try {
        // ignore: avoid_dynamic_calls
        final dynamic d = e;
        final inner = d.error;
        if (inner != null) return inner.toString();
      } catch (_) {}
    }
    if (s.contains('permission-denied')) {
      return 'Permission denied. Check you are logged in and your '
          'allowed_users role can update expenses/fund_accounts.';
    }
    if (s.contains('failed-precondition')) {
      return 'Firestore precondition failed (often a missing index or '
          'stale transaction). Retry once. Details: $s';
    }
    return s
        .replaceFirst('StateError: ', '')
        .replaceFirst('Exception: ', '')
        .replaceFirst('Bad state: ', '');
  }

  Future<FundAccountModel> _getFundAccountOrThrow(String accountId) async {
    final snap = await _accounts.doc(accountId).get();
    if (!snap.exists || snap.data() == null) {
      throw StateError('Fund account not found');
    }
    return FundAccountModel.fromJson(snap.data()!);
  }

  /// Petty cash wallets only move cash while a session is open, so every
  /// drawer movement lands in a day's count. Returns that session, or null
  /// for any other account type. [action] reads like "pay salary from".
  Future<PettyCashSessionModel?> _requireOpenSessionIfPetty(
    FundAccountEntity account,
    String action,
  ) async {
    if (!account.isPettyCash) return null;
    final session = await getOpenSession(account.id);
    if (session == null) {
      throw StateError(
        'Cannot $action Petty Cash account "${account.name}" because no '
        'petty cash session is currently open. Open today\'s session in the '
        'Petty Cash tab first.',
      );
    }
    return session;
  }

  Future<void> _throwIfDayLocked(String fundAccountId, DateTime day) async {
    if (await isDayLocked(fundAccountId, day)) {
      final key = DayLockEntity.dayKeyFrom(day);
      throw StateError(
        'Day $key is locked for this fund account after petty cash verification. '
        'No new money posts allowed.',
      );
    }
  }

  /// Reads the paying account's receipt setting; unknown accounts keep the
  /// default rule (receipt required).
  Future<bool> _accountRequiresReceipt(String fundAccountId) async {
    if (fundAccountId.isEmpty) return true;
    final snap = await _accounts.doc(fundAccountId).get();
    return snap.data()?['receiptRequired'] as bool? ?? true;
  }

  void _assertExpensePolicy(
    ExpenseEntity expense,
    FinancePolicyEntity policy, {
    bool accountRequiresReceipt = true,
  }) {
    if (policy.requiresReceipt(
          expense.amount,
          accountRequiresReceipt: accountRequiresReceipt,
        ) &&
        expense.receiptUrls.isEmpty) {
      throw StateError(
        'Receipt required for amounts >= ${policy.receiptRequiredAbove}',
      );
    }
    final type = expense.expenseType.toUpperCase();
    if (policy.requireVehicleForFuel &&
        type.contains('FUEL') &&
        (expense.vehicleId == null || expense.vehicleId!.isEmpty)) {
      throw StateError('Vehicle is required for fuel expenses');
    }
    if (policy.requireEmployeeForSalary &&
        (type.contains('SALARY') || type.contains('PAYROLL')) &&
        (expense.employeeId == null || expense.employeeId!.isEmpty)) {
      throw StateError('Employee is required for salary expenses');
    }
  }

  @override
  Future<void> resetFinanceModuleData() async {
    final collections = [
      _expenses,
      _txs,
      _accounts,
      _advances,
      _dayLocks,
      firestore.collection('petty_cash_sessions'),
      _audit,
      _salaryPayments,
      _salaryStructures,
    ];

    for (final col in collections) {
      final snap = await col.get();
      for (var i = 0; i < snap.docs.length; i += 400) {
        final chunk = snap.docs.sublist(
          i,
          i + 400 > snap.docs.length ? snap.docs.length : i + 400,
        );
        final batch = firestore.batch();
        for (final doc in chunk) {
          batch.delete(doc.reference);
        }
        await batch.commit();
      }
    }
    _cachedPolicy = null;
    _policyCachedAt = null;
  }

  Future<void> _writeAudit({
    required String action,
    required String entityType,
    required String entityId,
    String? actorUserId,
    String? actorName,
    String? detail,
  }) async {
    try {
      await _audit.add({
        'action': action,
        'entityType': entityType,
        'entityId': entityId,
        'actorUserId': actorUserId,
        'actorName': actorName,
        'detail': detail,
        'createdAt': DateTime.now().toIso8601String(),
      });
    } catch (_) {
      // Audit must not block money ops.
    }
  }

  String _getMimeType(String ext) {
    switch (ext.toLowerCase().replaceAll('.', '')) {
      case 'pdf':
        return 'application/pdf';
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      default:
        return 'application/octet-stream';
    }
  }
}
