import 'package:equatable/equatable.dart';

import 'approval_stage_entity.dart';
import 'workflow_permission_config.dart';

/// Configurable finance rules: approval chains, workflow permissions,
/// receipt thresholds, and safety toggles.
///
/// Stored as a single Firestore document (`finance_policy/config`).
/// All workflow permissions are fully configurable — no hardcoded roles.
class FinancePolicyEntity extends Equatable {
  // ─── Legacy: Role-based Approval Limits ─────────────────────
  // Kept for backward compatibility; superseded by [approvalChain]
  // when the chain is non-empty.

  /// Max amount each role can approve alone (major units). Null = unlimited.
  final Map<String, double> approvalLimits;

  // ─── Multi-Level Approval Chain ─────────────────────────────

  /// Whether multi-level approval is enabled. When false, single-step
  /// approval using [approvalLimits] is used.
  final bool multiLevelApprovalEnabled;

  /// Ordered approval stages. Stage 0 runs first.
  /// If the expense amount exceeds stage N's maxAmount, it escalates to N+1.
  final List<ApprovalStageEntity> approvalChain;

  // ─── Receipt & Integrity Rules ──────────────────────────────

  /// Expenses at or above this amount require a receipt URL.
  final double receiptRequiredAbove;

  /// Require vehicle on fuel-type expenses (name contains FUEL).
  final bool requireVehicleForFuel;

  /// Require employee on salary-type expenses.
  final bool requireEmployeeForSalary;

  /// Block self-approval even for admins when false for non-admin...
  /// Admins may still self-approve via flag in use case.
  final bool blockSelfApprove;

  // ─── Workflow Permissions (fully configurable) ──────────────
  //
  // Each action is a WorkflowPermissionConfig with allowedRoles
  // and/or allowedUserIds. Admin/SuperAdmin always bypass.

  /// Who can open a petty cash daily session.
  /// Default: admin, super_admin (account coordinator assigned via account entity).
  final WorkflowPermissionConfig sessionOpen;

  /// Who can close (declare cash count) a petty cash daily session.
  /// Default: coordinator (the person operating the account).
  final WorkflowPermissionConfig sessionClose;

  /// Who can verify & lock a closed session.
  /// Default: admin, super_admin.
  final WorkflowPermissionConfig sessionVerify;

  /// Who can approve pending expenses (combined with approval chain/limits).
  final WorkflowPermissionConfig expenseApproval;

  /// Who can void already-approved expenses.
  final WorkflowPermissionConfig expenseVoid;

  /// Who can submit/create new expenses.
  final WorkflowPermissionConfig expenseSubmit;

  /// Who can deposit/withdraw from fund accounts.
  final WorkflowPermissionConfig fundMovement;

  /// Who can transfer between fund accounts.
  final WorkflowPermissionConfig fundTransfer;

  /// Who can create/edit/delete fund accounts.
  final WorkflowPermissionConfig accountManagement;

  /// Who can manage master data (categories, types, policies).
  final WorkflowPermissionConfig masterDataManagement;

  /// Who can request, issue (hand over the cash) and settle cash advances.
  final WorkflowPermissionConfig cashAdvanceManagement;

  // ─── Cash Advance Approval ──────────────────────────────────

  /// Who can approve or reject advance requests. Nobody approves an advance
  /// they requested or one paid to themselves.
  final WorkflowPermissionConfig advanceApproval;

  /// Advances above this (SAR) need an Admin to approve. 0 = off.
  final double advanceAdminApprovalAbove;

  /// Internal employees: blocked when what they owe (incl. pending requests
  /// and this advance) would go above this (SAR). 0 = no limit.
  final double advanceInternalMaxOwed;

  /// External employees: the approver is warned above this (SAR). 0 = off.
  final double advanceExternalWarnOwed;

  /// External employees: blocked above this (SAR). 0 = no limit.
  final double advanceExternalMaxOwed;

  /// An approved advance not issued within this many days is cancelled.
  /// 0 = never expires.
  final int advanceApprovalExpiryDays;

  /// Who finalizes salaries: puts people on the payroll, sets the monthly
  /// amounts (salary, allowances, leave, deductions, advance recovery), picks
  /// the fund account, and voids paid salaries. Stored under the old
  /// `salaryManagement` key so existing settings carry over.
  final WorkflowPermissionConfig salaryManagement;

  /// Who pays salaries the finalizer has finalized. Payers cannot change any
  /// amount or the fund account.
  final WorkflowPermissionConfig salaryPayment;

  // ─── Payroll Accounts ───────────────────────────────────────

  /// Fund accounts staff salaries may be paid from. Empty = any active account.
  final List<String> salaryAccountIds;

  /// Fund accounts external drivers' trip payments may be paid from.
  /// Empty = any active account.
  final List<String> tripPaymentAccountIds;

  // ─── Petty Cash Closing Rules ───────────────────────────────

  /// When Cash or STC Pay is off by more than this (SAR) at closing, the
  /// closer must count again before the register can close.
  final double pettyCashRecountAbove;

  /// When the total difference at closing is more than this (SAR), only
  /// someone allowed to verify sessions can close the register.
  /// 0 = off.
  final double pettyCashAdminCloseAbove;

  const FinancePolicyEntity({
    // Legacy approval limits
    this.approvalLimits = const {
      'manager': 5000,
      'finance': 50000,
      'admin': 999999999,
      'coordinator': 0,
      'driver': 0,
      'viewer': 0,
    },
    // Multi-level approval
    this.multiLevelApprovalEnabled = false,
    this.approvalChain = const [],
    // Receipt & integrity
    this.receiptRequiredAbove = 100,
    this.requireVehicleForFuel = true,
    this.requireEmployeeForSalary = true,
    this.blockSelfApprove = true,
    // Workflow permissions — sensible defaults
    this.sessionOpen = const WorkflowPermissionConfig(
      allowedRoles: ['admin', 'super_admin'],
    ),
    this.sessionClose = const WorkflowPermissionConfig(
      allowedRoles: ['coordinator', 'admin', 'super_admin'],
    ),
    this.sessionVerify = const WorkflowPermissionConfig(
      allowedRoles: ['admin', 'super_admin'],
    ),
    this.expenseApproval = const WorkflowPermissionConfig(
      allowedRoles: ['manager', 'finance', 'admin', 'super_admin'],
    ),
    this.expenseVoid = const WorkflowPermissionConfig(
      allowedRoles: ['finance', 'admin', 'super_admin'],
    ),
    this.expenseSubmit = const WorkflowPermissionConfig(
      allowedRoles: [
        'driver',
        'coordinator',
        'manager',
        'finance',
        'admin',
        'super_admin',
      ],
    ),
    this.fundMovement = const WorkflowPermissionConfig(
      allowedRoles: ['coordinator', 'finance', 'admin', 'super_admin'],
    ),
    this.fundTransfer = const WorkflowPermissionConfig(
      allowedRoles: ['finance', 'admin', 'super_admin'],
    ),
    this.accountManagement = const WorkflowPermissionConfig(
      allowedRoles: ['finance', 'admin', 'super_admin'],
    ),
    this.masterDataManagement = const WorkflowPermissionConfig(
      allowedRoles: ['admin', 'super_admin'],
    ),
    this.cashAdvanceManagement = const WorkflowPermissionConfig(
      allowedRoles: ['coordinator', 'finance', 'admin', 'super_admin'],
    ),
    this.advanceApproval = const WorkflowPermissionConfig(
      allowedRoles: ['manager', 'finance', 'admin', 'super_admin'],
    ),
    this.advanceAdminApprovalAbove = 0,
    // No limits unless an Admin sets them in Workflow Policy.
    this.advanceInternalMaxOwed = 0,
    this.advanceExternalWarnOwed = 0,
    this.advanceExternalMaxOwed = 0,
    this.advanceApprovalExpiryDays = 7,
    this.salaryManagement = const WorkflowPermissionConfig(
      allowedRoles: ['finance', 'admin', 'super_admin'],
    ),
    this.salaryPayment = const WorkflowPermissionConfig(
      allowedRoles: ['coordinator', 'admin', 'super_admin'],
    ),
    this.salaryAccountIds = const [],
    this.tripPaymentAccountIds = const [],
    this.pettyCashRecountAbove = 5,
    this.pettyCashAdminCloseAbove = 500,
  });

  // ─── Query Helpers ──────────────────────────────────────────

  double? limitForRole(String roleName) {
    final key = roleName.toLowerCase();
    return approvalLimits[key];
  }

  /// Whether an expense of [amount] must carry a receipt. Accounts can opt
  /// out in their settings (`FundAccountEntity.receiptRequired`), so callers
  /// pass that flag for the account the expense is paid from.
  bool requiresReceipt(double amount, {bool accountRequiresReceipt = true}) =>
      accountRequiresReceipt && amount >= receiptRequiredAbove;

  bool canApproveAmount(String roleName, double amount) {
    final limit = limitForRole(roleName);
    if (limit == null) return true;
    return amount <= limit + 1e-9;
  }

  /// The (block, warn) limits on what an employee may owe in advances, for
  /// their employment type ('internal' / 'external'). 0 = off.
  ({double blockAbove, double warnAbove}) advanceOwedLimits(
    String employmentType,
  ) =>
      employmentType == 'external'
          ? (
              blockAbove: advanceExternalMaxOwed,
              warnAbove: advanceExternalWarnOwed,
            )
          : (blockAbove: advanceInternalMaxOwed, warnAbove: 0);

  /// Whether an advance of [amount] needs an Admin to approve it.
  bool advanceNeedsAdmin(double amount) =>
      advanceAdminApprovalAbove > 0 &&
      amount > advanceAdminApprovalAbove + 1e-9;

  /// Find the appropriate approval stage for a given amount.
  /// Returns null if multi-level is disabled or no stage matches.
  ApprovalStageEntity? stageForAmount(double amount) {
    if (!multiLevelApprovalEnabled || approvalChain.isEmpty) return null;
    final sorted = [...approvalChain]..sort((a, b) => a.order.compareTo(b.order));
    for (final stage in sorted) {
      if (stage.canApproveAmount(amount)) return stage;
    }
    // Return last stage (should be unlimited) as fallback
    return sorted.last;
  }

  // ─── Copy / Serialization ──────────────────────────────────

  FinancePolicyEntity copyWith({
    Map<String, double>? approvalLimits,
    bool? multiLevelApprovalEnabled,
    List<ApprovalStageEntity>? approvalChain,
    double? receiptRequiredAbove,
    bool? requireVehicleForFuel,
    bool? requireEmployeeForSalary,
    bool? blockSelfApprove,
    WorkflowPermissionConfig? sessionOpen,
    WorkflowPermissionConfig? sessionClose,
    WorkflowPermissionConfig? sessionVerify,
    WorkflowPermissionConfig? expenseApproval,
    WorkflowPermissionConfig? expenseVoid,
    WorkflowPermissionConfig? expenseSubmit,
    WorkflowPermissionConfig? fundMovement,
    WorkflowPermissionConfig? fundTransfer,
    WorkflowPermissionConfig? accountManagement,
    WorkflowPermissionConfig? masterDataManagement,
    WorkflowPermissionConfig? cashAdvanceManagement,
    WorkflowPermissionConfig? advanceApproval,
    double? advanceAdminApprovalAbove,
    double? advanceInternalMaxOwed,
    double? advanceExternalWarnOwed,
    double? advanceExternalMaxOwed,
    int? advanceApprovalExpiryDays,
    WorkflowPermissionConfig? salaryManagement,
    WorkflowPermissionConfig? salaryPayment,
    List<String>? salaryAccountIds,
    List<String>? tripPaymentAccountIds,
    double? pettyCashRecountAbove,
    double? pettyCashAdminCloseAbove,
  }) {
    return FinancePolicyEntity(
      approvalLimits: approvalLimits ?? this.approvalLimits,
      multiLevelApprovalEnabled:
          multiLevelApprovalEnabled ?? this.multiLevelApprovalEnabled,
      approvalChain: approvalChain ?? this.approvalChain,
      receiptRequiredAbove: receiptRequiredAbove ?? this.receiptRequiredAbove,
      requireVehicleForFuel:
          requireVehicleForFuel ?? this.requireVehicleForFuel,
      requireEmployeeForSalary:
          requireEmployeeForSalary ?? this.requireEmployeeForSalary,
      blockSelfApprove: blockSelfApprove ?? this.blockSelfApprove,
      sessionOpen: sessionOpen ?? this.sessionOpen,
      sessionClose: sessionClose ?? this.sessionClose,
      sessionVerify: sessionVerify ?? this.sessionVerify,
      expenseApproval: expenseApproval ?? this.expenseApproval,
      expenseVoid: expenseVoid ?? this.expenseVoid,
      expenseSubmit: expenseSubmit ?? this.expenseSubmit,
      fundMovement: fundMovement ?? this.fundMovement,
      fundTransfer: fundTransfer ?? this.fundTransfer,
      accountManagement: accountManagement ?? this.accountManagement,
      masterDataManagement: masterDataManagement ?? this.masterDataManagement,
      cashAdvanceManagement:
          cashAdvanceManagement ?? this.cashAdvanceManagement,
      advanceApproval: advanceApproval ?? this.advanceApproval,
      advanceAdminApprovalAbove:
          advanceAdminApprovalAbove ?? this.advanceAdminApprovalAbove,
      advanceInternalMaxOwed:
          advanceInternalMaxOwed ?? this.advanceInternalMaxOwed,
      advanceExternalWarnOwed:
          advanceExternalWarnOwed ?? this.advanceExternalWarnOwed,
      advanceExternalMaxOwed:
          advanceExternalMaxOwed ?? this.advanceExternalMaxOwed,
      advanceApprovalExpiryDays:
          advanceApprovalExpiryDays ?? this.advanceApprovalExpiryDays,
      salaryManagement: salaryManagement ?? this.salaryManagement,
      salaryPayment: salaryPayment ?? this.salaryPayment,
      salaryAccountIds: salaryAccountIds ?? this.salaryAccountIds,
      tripPaymentAccountIds:
          tripPaymentAccountIds ?? this.tripPaymentAccountIds,
      pettyCashRecountAbove:
          pettyCashRecountAbove ?? this.pettyCashRecountAbove,
      pettyCashAdminCloseAbove:
          pettyCashAdminCloseAbove ?? this.pettyCashAdminCloseAbove,
    );
  }

  Map<String, dynamic> toJson() => {
        'approvalLimits': approvalLimits,
        'multiLevelApprovalEnabled': multiLevelApprovalEnabled,
        'approvalChain': approvalChain.map((s) => s.toJson()).toList(),
        'receiptRequiredAbove': receiptRequiredAbove,
        'requireVehicleForFuel': requireVehicleForFuel,
        'requireEmployeeForSalary': requireEmployeeForSalary,
        'blockSelfApprove': blockSelfApprove,
        'sessionOpen': sessionOpen.toJson(),
        'sessionClose': sessionClose.toJson(),
        'sessionVerify': sessionVerify.toJson(),
        'expenseApproval': expenseApproval.toJson(),
        'expenseVoid': expenseVoid.toJson(),
        'expenseSubmit': expenseSubmit.toJson(),
        'fundMovement': fundMovement.toJson(),
        'fundTransfer': fundTransfer.toJson(),
        'accountManagement': accountManagement.toJson(),
        'masterDataManagement': masterDataManagement.toJson(),
        'cashAdvanceManagement': cashAdvanceManagement.toJson(),
        'advanceApproval': advanceApproval.toJson(),
        'advanceAdminApprovalAbove': advanceAdminApprovalAbove,
        'advanceInternalMaxOwed': advanceInternalMaxOwed,
        'advanceExternalWarnOwed': advanceExternalWarnOwed,
        'advanceExternalMaxOwed': advanceExternalMaxOwed,
        'advanceApprovalExpiryDays': advanceApprovalExpiryDays,
        'salaryManagement': salaryManagement.toJson(),
        'salaryPayment': salaryPayment.toJson(),
        'salaryAccountIds': salaryAccountIds,
        'tripPaymentAccountIds': tripPaymentAccountIds,
        'pettyCashRecountAbove': pettyCashRecountAbove,
        'pettyCashAdminCloseAbove': pettyCashAdminCloseAbove,
      };

  factory FinancePolicyEntity.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const FinancePolicyEntity();

    // Parse legacy approval limits
    final rawLimits = json['approvalLimits'];
    final limits = <String, double>{};
    if (rawLimits is Map) {
      rawLimits.forEach((k, v) {
        limits[k.toString()] = (v as num).toDouble();
      });
    }

    // Parse approval chain
    final rawChain = json['approvalChain'] as List<dynamic>?;
    final chain = rawChain
            ?.map((e) =>
                ApprovalStageEntity.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [];

    return FinancePolicyEntity(
      approvalLimits: limits.isEmpty
          ? const FinancePolicyEntity().approvalLimits
          : limits,
      multiLevelApprovalEnabled:
          json['multiLevelApprovalEnabled'] as bool? ?? false,
      approvalChain: chain,
      receiptRequiredAbove:
          (json['receiptRequiredAbove'] as num?)?.toDouble() ?? 100,
      requireVehicleForFuel: json['requireVehicleForFuel'] as bool? ?? true,
      requireEmployeeForSalary:
          json['requireEmployeeForSalary'] as bool? ?? true,
      blockSelfApprove: json['blockSelfApprove'] as bool? ?? true,
      // Workflow permissions — backward compatible (missing → defaults)
      sessionOpen: json['sessionOpen'] != null
          ? WorkflowPermissionConfig.fromJson(
              json['sessionOpen'] as Map<String, dynamic>?)
          : const FinancePolicyEntity().sessionOpen,
      sessionClose: json['sessionClose'] != null
          ? WorkflowPermissionConfig.fromJson(
              json['sessionClose'] as Map<String, dynamic>?)
          : const FinancePolicyEntity().sessionClose,
      sessionVerify: json['sessionVerify'] != null
          ? WorkflowPermissionConfig.fromJson(
              json['sessionVerify'] as Map<String, dynamic>?)
          : const FinancePolicyEntity().sessionVerify,
      expenseApproval: json['expenseApproval'] != null
          ? WorkflowPermissionConfig.fromJson(
              json['expenseApproval'] as Map<String, dynamic>?)
          : const FinancePolicyEntity().expenseApproval,
      expenseVoid: json['expenseVoid'] != null
          ? WorkflowPermissionConfig.fromJson(
              json['expenseVoid'] as Map<String, dynamic>?)
          : const FinancePolicyEntity().expenseVoid,
      expenseSubmit: json['expenseSubmit'] != null
          ? WorkflowPermissionConfig.fromJson(
              json['expenseSubmit'] as Map<String, dynamic>?)
          : const FinancePolicyEntity().expenseSubmit,
      fundMovement: json['fundMovement'] != null
          ? WorkflowPermissionConfig.fromJson(
              json['fundMovement'] as Map<String, dynamic>?)
          : const FinancePolicyEntity().fundMovement,
      fundTransfer: json['fundTransfer'] != null
          ? WorkflowPermissionConfig.fromJson(
              json['fundTransfer'] as Map<String, dynamic>?)
          : const FinancePolicyEntity().fundTransfer,
      accountManagement: json['accountManagement'] != null
          ? WorkflowPermissionConfig.fromJson(
              json['accountManagement'] as Map<String, dynamic>?)
          : const FinancePolicyEntity().accountManagement,
      masterDataManagement: json['masterDataManagement'] != null
          ? WorkflowPermissionConfig.fromJson(
              json['masterDataManagement'] as Map<String, dynamic>?)
          : const FinancePolicyEntity().masterDataManagement,
      cashAdvanceManagement: json['cashAdvanceManagement'] != null
          ? WorkflowPermissionConfig.fromJson(
              json['cashAdvanceManagement'] as Map<String, dynamic>?)
          : const FinancePolicyEntity().cashAdvanceManagement,
      advanceApproval: json['advanceApproval'] != null
          ? WorkflowPermissionConfig.fromJson(
              json['advanceApproval'] as Map<String, dynamic>?)
          : const FinancePolicyEntity().advanceApproval,
      advanceAdminApprovalAbove:
          (json['advanceAdminApprovalAbove'] as num?)?.toDouble() ?? 0,
      advanceInternalMaxOwed:
          (json['advanceInternalMaxOwed'] as num?)?.toDouble() ?? 0,
      advanceExternalWarnOwed:
          (json['advanceExternalWarnOwed'] as num?)?.toDouble() ?? 0,
      advanceExternalMaxOwed:
          (json['advanceExternalMaxOwed'] as num?)?.toDouble() ?? 0,
      advanceApprovalExpiryDays:
          (json['advanceApprovalExpiryDays'] as num?)?.toInt() ?? 7,
      salaryManagement: json['salaryManagement'] != null
          ? WorkflowPermissionConfig.fromJson(
              json['salaryManagement'] as Map<String, dynamic>?)
          : const FinancePolicyEntity().salaryManagement,
      salaryPayment: json['salaryPayment'] != null
          ? WorkflowPermissionConfig.fromJson(
              json['salaryPayment'] as Map<String, dynamic>?)
          : const FinancePolicyEntity().salaryPayment,
      salaryAccountIds: (json['salaryAccountIds'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      tripPaymentAccountIds: (json['tripPaymentAccountIds'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      pettyCashRecountAbove:
          (json['pettyCashRecountAbove'] as num?)?.toDouble() ?? 5,
      pettyCashAdminCloseAbove:
          (json['pettyCashAdminCloseAbove'] as num?)?.toDouble() ?? 500,
    );
  }

  @override
  List<Object?> get props => [
        approvalLimits,
        multiLevelApprovalEnabled,
        approvalChain,
        receiptRequiredAbove,
        requireVehicleForFuel,
        requireEmployeeForSalary,
        blockSelfApprove,
        sessionOpen,
        sessionClose,
        sessionVerify,
        expenseApproval,
        expenseVoid,
        expenseSubmit,
        fundMovement,
        fundTransfer,
        accountManagement,
        masterDataManagement,
        cashAdvanceManagement,
        advanceApproval,
        advanceAdminApprovalAbove,
        advanceInternalMaxOwed,
        advanceExternalWarnOwed,
        advanceExternalMaxOwed,
        advanceApprovalExpiryDays,
        salaryManagement,
        salaryPayment,
        salaryAccountIds,
        tripPaymentAccountIds,
        pettyCashRecountAbove,
        pettyCashAdminCloseAbove,
      ];
}
