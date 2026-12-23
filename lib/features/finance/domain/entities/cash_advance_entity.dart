import 'package:equatable/equatable.dart';

/// Life of an advance: requested → approved → issued (open) → settled.
///
/// [requested] and [approved] advances have not left any fund account yet, so
/// they are never owed: [CashAdvanceEntity.isOpen] and
/// [CashAdvanceEntity.outstanding] ignore them. [rejected] and [cancelled]
/// end a request before any money moved.
enum CashAdvanceStatus {
  requested,
  approved,
  rejected,
  cancelled,
  open,
  partiallySettled,
  settled,
  writtenOff;

  String get displayName {
    switch (this) {
      case CashAdvanceStatus.requested:
        return 'Pending approval';
      case CashAdvanceStatus.approved:
        return 'Approved – to issue';
      case CashAdvanceStatus.rejected:
        return 'Rejected';
      case CashAdvanceStatus.cancelled:
        return 'Cancelled';
      case CashAdvanceStatus.open:
        return 'Open';
      case CashAdvanceStatus.partiallySettled:
        return 'Partially settled';
      case CashAdvanceStatus.settled:
        return 'Settled';
      case CashAdvanceStatus.writtenOff:
        return 'Written off';
    }
  }

  /// Money has left a fund account for this advance.
  bool get isIssued =>
      this == CashAdvanceStatus.open ||
      this == CashAdvanceStatus.partiallySettled ||
      this == CashAdvanceStatus.settled ||
      this == CashAdvanceStatus.writtenOff;

  /// Still waiting on approval or on the cashier: counts towards what the
  /// employee will owe once it is issued.
  bool get isInWorkflow =>
      this == CashAdvanceStatus.requested ||
      this == CashAdvanceStatus.approved;
}

/// How part of an advance was paid back.
enum AdvanceSettlementMethod {
  /// The employee handed cash back.
  cashReturned,

  /// The employee spent it and brought receipts (tracking-only expenses).
  spent,

  /// Withheld from a salary or external staff payment.
  salary;

  /// Cash handed back or receipts: settled directly, not through payroll.
  bool get isDirect => this != AdvanceSettlementMethod.salary;
}

/// One settlement of an advance: a direct return or receipts, or a salary
/// deduction. A settle with both cash and receipts records two.
class AdvanceSettlement extends Equatable {
  final AdvanceSettlementMethod method;
  final double amount;
  final DateTime at;
  final String by;

  /// [AdvanceSettlementMethod.cashReturned]: the account the cash went back
  /// into.
  final String? accountName;

  /// [AdvanceSettlementMethod.spent]: reference numbers of the expenses.
  final List<String> expenseRefs;

  /// [AdvanceSettlementMethod.salary]: the payment it was withheld from,
  /// its payroll month (`yyyy-MM`) and whether it was an external staff
  /// payment rather than a salary.
  final String? salaryPaymentId;
  final String? salaryPeriod;
  final bool isTripPayment;

  const AdvanceSettlement({
    required this.method,
    required this.amount,
    required this.at,
    required this.by,
    this.accountName,
    this.expenseRefs = const [],
    this.salaryPaymentId,
    this.salaryPeriod,
    this.isTripPayment = false,
  });

  @override
  List<Object?> get props =>
      [method, amount, at, by, accountName, salaryPaymentId, salaryPeriod];
}

/// Float / advance given to a staff member from a fund account.
class CashAdvanceEntity extends Equatable {
  final String id;

  /// The account the money is paid from. It is chosen on the request and
  /// approved with it; the cashier issues from this account, never another.
  final String fundAccountId;
  final String? fundAccountName;
  final String employeeId;
  final String employeeName;
  final double amount;
  final int? amountMinor;
  final double settledAmount;
  final String currency;
  final String purpose;
  final CashAdvanceStatus status;

  /// Who handed over the cash. Empty until the advance is issued.
  final String issuedBy;
  final String? issuedByUserId;

  /// When the cash was handed over. Before that, the date it was requested,
  /// so lists keep sorting by date.
  final DateTime issuedAt;
  final String? issueLedgerEntryId;
  final DateTime? settledAt;
  final String? notes;
  final DateTime createdAt;

  /// Petty cash only: which drawer bucket the advance was paid out of,
  /// 'cash' or 'stcPay'. Null on other accounts and on older advances.
  final String? paymentMethod;

  // ─── Approval workflow ────────────────────────────────────────
  // All null on advances issued before the workflow existed, and on
  // petty cash shortages charged to an employee (those skip approval).

  final String? requestedBy;
  final String? requestedByUserId;
  final DateTime? requestedAt;

  final String? approvedBy;
  final String? approvedByUserId;
  final DateTime? approvedAt;

  final String? rejectedBy;
  final String? rejectedByUserId;
  final DateTime? rejectedAt;
  final String? rejectionReason;

  final String? cancelledBy;
  final String? cancelledByUserId;
  final DateTime? cancelledAt;
  final String? cancelReason;

  /// A write-off waiting for an Admin. The advance stays open until then.
  final String? writeOffRequestedBy;
  final String? writeOffRequestedByUserId;
  final DateTime? writeOffRequestedAt;
  final String? writeOffReason;

  /// How the settled part was paid back, oldest first. Empty on advances
  /// settled before this was recorded; see [unrecordedSettled].
  final List<AdvanceSettlement> settlements;

  const CashAdvanceEntity({
    required this.id,
    required this.fundAccountId,
    this.fundAccountName,
    required this.employeeId,
    required this.employeeName,
    required this.amount,
    this.amountMinor,
    this.settledAmount = 0,
    required this.currency,
    required this.purpose,
    this.status = CashAdvanceStatus.open,
    required this.issuedBy,
    this.issuedByUserId,
    required this.issuedAt,
    this.issueLedgerEntryId,
    this.settledAt,
    this.notes,
    required this.createdAt,
    this.paymentMethod,
    this.requestedBy,
    this.requestedByUserId,
    this.requestedAt,
    this.approvedBy,
    this.approvedByUserId,
    this.approvedAt,
    this.rejectedBy,
    this.rejectedByUserId,
    this.rejectedAt,
    this.rejectionReason,
    this.cancelledBy,
    this.cancelledByUserId,
    this.cancelledAt,
    this.cancelReason,
    this.writeOffRequestedBy,
    this.writeOffRequestedByUserId,
    this.writeOffRequestedAt,
    this.writeOffReason,
    this.settlements = const [],
  });

  double _settledBy(bool Function(AdvanceSettlement) test) =>
      settlements.where(test).fold(0.0, (sum, s) => sum + s.amount);

  /// Paid back directly: cash handed back or receipts.
  double get settledDirect => _settledBy((s) => s.method.isDirect);

  /// Withheld from salaries or external staff payments.
  double get settledBySalary =>
      _settledBy((s) => s.method == AdvanceSettlementMethod.salary);

  /// Settled before the method was recorded, so how is unknown.
  double get unrecordedSettled {
    final gap = settledAmount - settledDirect - settledBySalary;
    return gap > 0.005 ? gap : 0;
  }

  int get resolvedAmountMinor => amountMinor ?? (amount * 100).round();

  /// What the employee still owes. Zero until the cash is handed over.
  double get outstanding => status.isIssued ? amount - settledAmount : 0;

  bool get isOpen =>
      status == CashAdvanceStatus.open ||
      status == CashAdvanceStatus.partiallySettled;

  bool get isIssued => status.isIssued;
  bool get isAwaitingApproval => status == CashAdvanceStatus.requested;
  bool get isAwaitingIssue => status == CashAdvanceStatus.approved;

  /// An open advance with a write-off waiting for an Admin.
  bool get hasPendingWriteOff => isOpen && writeOffRequestedAt != null;

  /// When an approved advance that nobody collected stops being valid.
  DateTime? approvalExpiresAt(int days) =>
      approvedAt?.add(Duration(days: days));

  bool isApprovalExpired(int days, {DateTime? now}) {
    if (status != CashAdvanceStatus.approved || days <= 0) return false;
    final expires = approvalExpiresAt(days);
    return expires != null && (now ?? DateTime.now()).isAfter(expires);
  }

  /// Sentinel so [copyWith] can clear a nullable field.
  static const Object _keep = Object();

  CashAdvanceEntity copyWith({
    String? fundAccountId,
    Object? fundAccountName = _keep,
    double? settledAmount,
    CashAdvanceStatus? status,
    String? issuedBy,
    Object? issuedByUserId = _keep,
    DateTime? issuedAt,
    Object? issueLedgerEntryId = _keep,
    Object? settledAt = _keep,
    Object? notes = _keep,
    Object? paymentMethod = _keep,
    Object? requestedBy = _keep,
    Object? requestedByUserId = _keep,
    Object? requestedAt = _keep,
    Object? approvedBy = _keep,
    Object? approvedByUserId = _keep,
    Object? approvedAt = _keep,
    Object? rejectedBy = _keep,
    Object? rejectedByUserId = _keep,
    Object? rejectedAt = _keep,
    Object? rejectionReason = _keep,
    Object? cancelledBy = _keep,
    Object? cancelledByUserId = _keep,
    Object? cancelledAt = _keep,
    Object? cancelReason = _keep,
    Object? writeOffRequestedBy = _keep,
    Object? writeOffRequestedByUserId = _keep,
    Object? writeOffRequestedAt = _keep,
    Object? writeOffReason = _keep,
    List<AdvanceSettlement>? settlements,
  }) {
    T? pick<T>(Object? v, T? current) =>
        identical(v, _keep) ? current : v as T?;
    return CashAdvanceEntity(
      id: id,
      fundAccountId: fundAccountId ?? this.fundAccountId,
      fundAccountName: pick(fundAccountName, this.fundAccountName),
      employeeId: employeeId,
      employeeName: employeeName,
      amount: amount,
      amountMinor: amountMinor,
      settledAmount: settledAmount ?? this.settledAmount,
      currency: currency,
      purpose: purpose,
      status: status ?? this.status,
      issuedBy: issuedBy ?? this.issuedBy,
      issuedByUserId: pick(issuedByUserId, this.issuedByUserId),
      issuedAt: issuedAt ?? this.issuedAt,
      issueLedgerEntryId: pick(issueLedgerEntryId, this.issueLedgerEntryId),
      settledAt: pick(settledAt, this.settledAt),
      notes: pick(notes, this.notes),
      createdAt: createdAt,
      paymentMethod: pick(paymentMethod, this.paymentMethod),
      requestedBy: pick(requestedBy, this.requestedBy),
      requestedByUserId: pick(requestedByUserId, this.requestedByUserId),
      requestedAt: pick(requestedAt, this.requestedAt),
      approvedBy: pick(approvedBy, this.approvedBy),
      approvedByUserId: pick(approvedByUserId, this.approvedByUserId),
      approvedAt: pick(approvedAt, this.approvedAt),
      rejectedBy: pick(rejectedBy, this.rejectedBy),
      rejectedByUserId: pick(rejectedByUserId, this.rejectedByUserId),
      rejectedAt: pick(rejectedAt, this.rejectedAt),
      rejectionReason: pick(rejectionReason, this.rejectionReason),
      cancelledBy: pick(cancelledBy, this.cancelledBy),
      cancelledByUserId: pick(cancelledByUserId, this.cancelledByUserId),
      cancelledAt: pick(cancelledAt, this.cancelledAt),
      cancelReason: pick(cancelReason, this.cancelReason),
      writeOffRequestedBy: pick(writeOffRequestedBy, this.writeOffRequestedBy),
      writeOffRequestedByUserId:
          pick(writeOffRequestedByUserId, this.writeOffRequestedByUserId),
      writeOffRequestedAt: pick(writeOffRequestedAt, this.writeOffRequestedAt),
      writeOffReason: pick(writeOffReason, this.writeOffReason),
      settlements: settlements ?? this.settlements,
    );
  }

  @override
  List<Object?> get props => [
        id,
        fundAccountId,
        employeeId,
        amount,
        settledAmount,
        status,
        issueLedgerEntryId,
        approvedAt,
        writeOffRequestedAt,
        settlements,
      ];
}

/// What an employee owes, or will owe once their pending advances are
/// issued, checked against the limits in the finance policy.
class AdvanceOwedCheck {
  /// Outstanding on advances already handed over.
  final double owedNow;

  /// Requested or approved advances not issued yet.
  final double pending;

  /// [owedNow] + [pending] + the advance being decided.
  final double projected;

  /// Open (issued, not settled) advances.
  final int openCount;

  /// Limit that blocks the advance (0 = none), and the one that only warns.
  final double blockAbove;
  final double warnAbove;

  const AdvanceOwedCheck({
    required this.owedNow,
    required this.pending,
    required this.projected,
    required this.openCount,
    required this.blockAbove,
    required this.warnAbove,
  });

  bool get isBlocked => blockAbove > 0 && projected > blockAbove + 1e-9;
  bool get isWarning =>
      !isBlocked && warnAbove > 0 && projected > warnAbove + 1e-9;

  /// Totals [advances] for one employee. [amount] is the advance being
  /// requested, approved or issued; [excludeId] keeps it from being counted
  /// twice when it is already in [advances]. Only advances in [currency]
  /// count: the limits are set in that currency.
  static AdvanceOwedCheck compute({
    required Iterable<CashAdvanceEntity> advances,
    required String employeeId,
    required double amount,
    required String currency,
    required double blockAbove,
    required double warnAbove,
    String? excludeId,
  }) {
    var owedNow = 0.0;
    var pending = 0.0;
    var openCount = 0;
    for (final a in advances) {
      if (a.employeeId != employeeId || a.currency != currency) continue;
      if (excludeId != null && a.id == excludeId) continue;
      if (a.isOpen) {
        owedNow += a.outstanding;
        openCount++;
      } else if (a.status.isInWorkflow) {
        pending += a.amount;
      }
    }
    return AdvanceOwedCheck(
      owedNow: owedNow,
      pending: pending,
      projected: owedNow + pending + amount,
      openCount: openCount,
      blockAbove: blockAbove,
      warnAbove: warnAbove,
    );
  }
}
