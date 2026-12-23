import '../../domain/entities/cash_advance_entity.dart';

class CashAdvanceModel extends CashAdvanceEntity {
  const CashAdvanceModel({
    required super.id,
    required super.fundAccountId,
    super.fundAccountName,
    required super.employeeId,
    required super.employeeName,
    required super.amount,
    super.amountMinor,
    super.settledAmount = 0,
    required super.currency,
    required super.purpose,
    super.status = CashAdvanceStatus.open,
    required super.issuedBy,
    super.issuedByUserId,
    required super.issuedAt,
    super.issueLedgerEntryId,
    super.settledAt,
    super.notes,
    required super.createdAt,
    super.paymentMethod,
    super.requestedBy,
    super.requestedByUserId,
    super.requestedAt,
    super.approvedBy,
    super.approvedByUserId,
    super.approvedAt,
    super.rejectedBy,
    super.rejectedByUserId,
    super.rejectedAt,
    super.rejectionReason,
    super.cancelledBy,
    super.cancelledByUserId,
    super.cancelledAt,
    super.cancelReason,
    super.writeOffRequestedBy,
    super.writeOffRequestedByUserId,
    super.writeOffRequestedAt,
    super.writeOffReason,
    super.settlements,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'fundAccountId': fundAccountId,
        'fundAccountName': fundAccountName,
        'employeeId': employeeId,
        'employeeName': employeeName,
        'amount': amount,
        'amountMinor': amountMinor ?? (amount * 100).round(),
        'settledAmount': settledAmount,
        'currency': currency,
        'purpose': purpose,
        'status': status.name,
        'issuedBy': issuedBy,
        'issuedByUserId': issuedByUserId,
        'issuedAt': issuedAt.toIso8601String(),
        'issueLedgerEntryId': issueLedgerEntryId,
        'settledAt': settledAt?.toIso8601String(),
        'notes': notes,
        'createdAt': createdAt.toIso8601String(),
        'paymentMethod': paymentMethod,
        'requestedBy': requestedBy,
        'requestedByUserId': requestedByUserId,
        'requestedAt': requestedAt?.toIso8601String(),
        'approvedBy': approvedBy,
        'approvedByUserId': approvedByUserId,
        'approvedAt': approvedAt?.toIso8601String(),
        'rejectedBy': rejectedBy,
        'rejectedByUserId': rejectedByUserId,
        'rejectedAt': rejectedAt?.toIso8601String(),
        'rejectionReason': rejectionReason,
        'cancelledBy': cancelledBy,
        'cancelledByUserId': cancelledByUserId,
        'cancelledAt': cancelledAt?.toIso8601String(),
        'cancelReason': cancelReason,
        'writeOffRequestedBy': writeOffRequestedBy,
        'writeOffRequestedByUserId': writeOffRequestedByUserId,
        'writeOffRequestedAt': writeOffRequestedAt?.toIso8601String(),
        'writeOffReason': writeOffReason,
        'settlements': settlements.map(settlementToJson).toList(),
      };

  static Map<String, dynamic> settlementToJson(AdvanceSettlement s) => {
        'method': s.method.name,
        'amount': s.amount,
        'at': s.at.toIso8601String(),
        'by': s.by,
        if (s.accountName != null) 'accountName': s.accountName,
        if (s.expenseRefs.isNotEmpty) 'expenseRefs': s.expenseRefs,
        if (s.salaryPaymentId != null) 'salaryPaymentId': s.salaryPaymentId,
        if (s.salaryPeriod != null) 'salaryPeriod': s.salaryPeriod,
        if (s.isTripPayment) 'isTripPayment': true,
      };

  static List<AdvanceSettlement> _settlementsFromJson(Object? v) {
    if (v is! List) return const [];
    final out = <AdvanceSettlement>[];
    for (final raw in v) {
      if (raw is! Map) continue;
      final m = Map<String, dynamic>.from(raw);
      final method = AdvanceSettlementMethod.values
          .where((e) => e.name == m['method'])
          .firstOrNull;
      final amount = (m['amount'] as num?)?.toDouble() ?? 0;
      if (method == null || amount <= 0) continue;
      out.add(AdvanceSettlement(
        method: method,
        amount: amount,
        at: _date(m['at']) ?? DateTime.fromMillisecondsSinceEpoch(0),
        by: m['by'] as String? ?? '',
        accountName: m['accountName'] as String?,
        expenseRefs: (m['expenseRefs'] as List?)
                ?.whereType<String>()
                .toList() ??
            const [],
        salaryPaymentId: m['salaryPaymentId'] as String?,
        salaryPeriod: m['salaryPeriod'] as String?,
        isTripPayment: m['isTripPayment'] == true,
      ));
    }
    return out;
  }

  static DateTime? _date(Object? v) =>
      v is String && v.isNotEmpty ? DateTime.tryParse(v) : null;

  factory CashAdvanceModel.fromJson(Map<String, dynamic> json) {
    final amount = (json['amount'] as num?)?.toDouble() ?? 0;
    return CashAdvanceModel(
      id: json['id'] as String,
      fundAccountId: json['fundAccountId'] as String? ?? '',
      fundAccountName: json['fundAccountName'] as String?,
      employeeId: json['employeeId'] as String? ?? '',
      employeeName: json['employeeName'] as String? ?? '',
      amount: amount,
      amountMinor:
          (json['amountMinor'] as num?)?.toInt() ?? (amount * 100).round(),
      settledAmount: (json['settledAmount'] as num?)?.toDouble() ?? 0,
      currency: json['currency'] as String? ?? 'SAR',
      purpose: json['purpose'] as String? ?? '',
      status: CashAdvanceStatus.values.firstWhere(
        (e) => e.name == json['status'],
        orElse: () => CashAdvanceStatus.open,
      ),
      issuedBy: json['issuedBy'] as String? ?? '',
      issuedByUserId: json['issuedByUserId'] as String?,
      issuedAt: json['issuedAt'] != null
          ? DateTime.parse(json['issuedAt'] as String)
          : DateTime.now(),
      issueLedgerEntryId: json['issueLedgerEntryId'] as String?,
      settledAt: json['settledAt'] != null
          ? DateTime.parse(json['settledAt'] as String)
          : null,
      notes: json['notes'] as String?,
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'] as String)
          : DateTime.now(),
      paymentMethod: json['paymentMethod'] as String?,
      requestedBy: json['requestedBy'] as String?,
      requestedByUserId: json['requestedByUserId'] as String?,
      requestedAt: _date(json['requestedAt']),
      approvedBy: json['approvedBy'] as String?,
      approvedByUserId: json['approvedByUserId'] as String?,
      approvedAt: _date(json['approvedAt']),
      rejectedBy: json['rejectedBy'] as String?,
      rejectedByUserId: json['rejectedByUserId'] as String?,
      rejectedAt: _date(json['rejectedAt']),
      rejectionReason: json['rejectionReason'] as String?,
      cancelledBy: json['cancelledBy'] as String?,
      cancelledByUserId: json['cancelledByUserId'] as String?,
      cancelledAt: _date(json['cancelledAt']),
      cancelReason: json['cancelReason'] as String?,
      writeOffRequestedBy: json['writeOffRequestedBy'] as String?,
      writeOffRequestedByUserId: json['writeOffRequestedByUserId'] as String?,
      writeOffRequestedAt: _date(json['writeOffRequestedAt']),
      writeOffReason: json['writeOffReason'] as String?,
      settlements: _settlementsFromJson(json['settlements']),
    );
  }

  factory CashAdvanceModel.fromEntity(CashAdvanceEntity e) => CashAdvanceModel(
        id: e.id,
        fundAccountId: e.fundAccountId,
        fundAccountName: e.fundAccountName,
        employeeId: e.employeeId,
        employeeName: e.employeeName,
        amount: e.amount,
        amountMinor: e.amountMinor,
        settledAmount: e.settledAmount,
        currency: e.currency,
        purpose: e.purpose,
        status: e.status,
        issuedBy: e.issuedBy,
        issuedByUserId: e.issuedByUserId,
        issuedAt: e.issuedAt,
        issueLedgerEntryId: e.issueLedgerEntryId,
        settledAt: e.settledAt,
        notes: e.notes,
        createdAt: e.createdAt,
        paymentMethod: e.paymentMethod,
        requestedBy: e.requestedBy,
        requestedByUserId: e.requestedByUserId,
        requestedAt: e.requestedAt,
        approvedBy: e.approvedBy,
        approvedByUserId: e.approvedByUserId,
        approvedAt: e.approvedAt,
        rejectedBy: e.rejectedBy,
        rejectedByUserId: e.rejectedByUserId,
        rejectedAt: e.rejectedAt,
        rejectionReason: e.rejectionReason,
        cancelledBy: e.cancelledBy,
        cancelledByUserId: e.cancelledByUserId,
        cancelledAt: e.cancelledAt,
        cancelReason: e.cancelReason,
        writeOffRequestedBy: e.writeOffRequestedBy,
        writeOffRequestedByUserId: e.writeOffRequestedByUserId,
        writeOffRequestedAt: e.writeOffRequestedAt,
        writeOffReason: e.writeOffReason,
        settlements: e.settlements,
      );
}
