import 'package:xloop_invoice/core/rbac/rbac_manager.dart';
import 'package:xloop_invoice/features/auth/domain/entities/user_entity.dart';
import 'package:xloop_invoice/features/finance/domain/entities/cash_advance_entity.dart';
import 'package:xloop_invoice/features/finance/domain/entities/finance_policy_entity.dart';
import 'package:xloop_invoice/features/finance/domain/entities/fund_account_entity.dart';
import 'package:xloop_invoice/features/finance/domain/entities/workflow_permission_config.dart';

/// Centralized permission gate for all finance module actions.
///
/// **No hardcoded roles.** Every check delegates to [FinancePolicyEntity]
/// which stores configurable [WorkflowPermissionConfig] per action.
///
/// Admin / Super Admin always bypass all checks.
class FinancePermissionService {
  FinancePermissionService._();

  // ─── Core Check ──────────────────────────────────────────────

  /// Generic check: is [user] authorized by [config]?
  static bool _check(UserEntity? user, WorkflowPermissionConfig config) {
    if (user == null) return false;
    // Admin / Super Admin always pass
    if (user.isAdmin) return true;
    final roleId = RbacManager.normalizeRoleId(user.roleId);
    return config.isAuthorized(roleId, user.id);
  }

  // ─── Petty Cash Session ──────────────────────────────────────

  /// Can [user] open a petty cash session on [account]?
  ///
  /// Only policy.sessionOpen decides. Being assigned to the account lets a
  /// user see it and record expenses on it, nothing more.
  static bool canOpenSession({
    required UserEntity? user,
    required FundAccountEntity account,
    required FinancePolicyEntity policy,
  }) {
    return _check(user, policy.sessionOpen);
  }

  /// Can [user] close (declare cash count) this session?
  ///
  /// Only policy.sessionClose decides; see [canOpenSession].
  static bool canCloseSession({
    required UserEntity? user,
    required FundAccountEntity account,
    required FinancePolicyEntity policy,
  }) {
    return _check(user, policy.sessionClose);
  }

  /// Can [user] verify and lock a closed session?
  static bool canVerifySession({
    required UserEntity? user,
    required FinancePolicyEntity policy,
  }) {
    return _check(user, policy.sessionVerify);
  }

  // ─── Expenses ────────────────────────────────────────────────

  /// Can [user] submit / create a new expense?
  static bool canSubmitExpense({
    required UserEntity? user,
    required FinancePolicyEntity policy,
  }) {
    return _check(user, policy.expenseSubmit);
  }

  /// Can [user] approve an expense of [amount] SAR?
  ///
  /// When multi-level approval is enabled, checks if user is authorized
  /// for the applicable stage. Otherwise uses legacy approval limits.
  static bool canApproveExpense({
    required UserEntity? user,
    required FinancePolicyEntity policy,
    required double amount,
  }) {
    if (user == null) return false;
    if (user.isAdmin) return true;

    // Step 1: Must be in the expenseApproval permission config
    if (!_check(user, policy.expenseApproval)) return false;

    final roleId = RbacManager.normalizeRoleId(user.roleId);

    // Step 2: Check amount limit
    if (policy.multiLevelApprovalEnabled && policy.approvalChain.isNotEmpty) {
      // Multi-level: find the stage this user belongs to
      final sorted = [...policy.approvalChain]
        ..sort((a, b) => a.order.compareTo(b.order));
      for (final stage in sorted) {
        if (stage.isUserAuthorized(roleId, user.id)) {
          return stage.canApproveAmount(amount);
        }
      }
      return false; // User not in any stage
    }

    // Legacy single-step: check role limit
    return policy.canApproveAmount(roleId, amount);
  }

  /// Can [user] void an already-approved expense?
  static bool canVoidExpense({
    required UserEntity? user,
    required FinancePolicyEntity policy,
  }) {
    return _check(user, policy.expenseVoid);
  }

  // ─── Fund Operations ─────────────────────────────────────────

  /// Can [user] deposit/withdraw from [account]?
  ///
  /// Only policy.fundMovement decides; being assigned to the account does not
  /// grant it.
  static bool canMoveFunds({
    required UserEntity? user,
    required FundAccountEntity? account,
    required FinancePolicyEntity policy,
  }) {
    return _check(user, policy.fundMovement);
  }

  /// Can [user] transfer between accounts?
  static bool canTransferFunds({
    required UserEntity? user,
    required FinancePolicyEntity policy,
  }) {
    return _check(user, policy.fundTransfer);
  }

  // ─── Account & Master Data Management ────────────────────────

  /// Can [user] create/edit/delete fund accounts?
  static bool canManageAccounts({
    required UserEntity? user,
    required FinancePolicyEntity policy,
  }) {
    return _check(user, policy.accountManagement);
  }

  /// Can [user] manage master data (categories, types, policies)?
  static bool canManageMasterData({
    required UserEntity? user,
    required FinancePolicyEntity policy,
  }) {
    return _check(user, policy.masterDataManagement);
  }

  /// Can [user] request, issue (hand over) and settle cash advances?
  static bool canManageCashAdvances({
    required UserEntity? user,
    required FinancePolicyEntity policy,
  }) {
    return _check(user, policy.cashAdvanceManagement);
  }

  /// Can [user] approve or reject advance requests in general? Use
  /// [canApproveAdvance] for one particular advance.
  static bool canApproveAdvances({
    required UserEntity? user,
    required FinancePolicyEntity policy,
  }) {
    return _check(user, policy.advanceApproval);
  }

  /// Why [user] may not approve [advance], or null when they may. Admins and
  /// Super Admins can always approve, their own requests included. Anyone
  /// else cannot approve an advance they requested or one paid to themselves,
  /// and amounts above the Admin limit need an Admin.
  static String? advanceApprovalBlocker({
    required UserEntity? user,
    required FinancePolicyEntity policy,
    required CashAdvanceEntity advance,
  }) {
    if (user == null) return 'Not signed in';
    if (!canApproveAdvances(user: user, policy: policy)) {
      return 'You are not allowed to approve advances';
    }
    if (user.isAdmin) return null;
    if ((advance.requestedByUserId ?? '').isNotEmpty &&
        advance.requestedByUserId == user.id) {
      return 'You requested this advance, so someone else must approve it';
    }
    if (isAdvanceRecipient(user, advance)) {
      return 'This advance is for you, so someone else must approve it';
    }
    if (policy.advanceNeedsAdmin(advance.amount) && !user.isAdmin) {
      return 'Advances above '
          '${policy.advanceAdminApprovalAbove.toStringAsFixed(2)} SAR '
          'need an Admin';
    }
    return null;
  }

  /// Is [user] the employee [advance] is paid to?
  static bool isAdvanceRecipient(UserEntity? user, CashAdvanceEntity advance) {
    final employeeId = user?.employeeId ?? '';
    return employeeId.isNotEmpty && employeeId == advance.employeeId;
  }

  /// Can [user] approve the pending write-off on [advance]? Any Admin or
  /// Super Admin, including the one who asked for it.
  static bool canApproveAdvanceWriteOff({
    required UserEntity? user,
    required CashAdvanceEntity advance,
  }) {
    return user != null && user.isAdmin;
  }

  /// Can [user] finalize salaries — manage the payroll, set the month's
  /// amounts and fund account, reopen finalized rows and void paid ones?
  static bool canFinalizeSalaries({
    required UserEntity? user,
    required FinancePolicyEntity policy,
  }) {
    return _check(user, policy.salaryManagement);
  }

  /// Can [user] pay salaries that have been finalized?
  static bool canPaySalaries({
    required UserEntity? user,
    required FinancePolicyEntity policy,
  }) {
    return _check(user, policy.salaryPayment);
  }

  // ─── View Access ─────────────────────────────────────────────

  /// Can [user] view the finance module at all?
  /// Anyone with any finance-related permission can view.
  static bool canViewFinance({
    required UserEntity? user,
    required FinancePolicyEntity policy,
  }) {
    if (user == null) return false;
    if (user.isAdmin) return true;

    // If user has ANY workflow permission → can view
    final roleId = RbacManager.normalizeRoleId(user.roleId);
    final configs = [
      policy.sessionOpen,
      policy.sessionClose,
      policy.sessionVerify,
      policy.expenseApproval,
      policy.expenseVoid,
      policy.expenseSubmit,
      policy.fundMovement,
      policy.fundTransfer,
      policy.accountManagement,
      policy.masterDataManagement,
      policy.cashAdvanceManagement,
      policy.advanceApproval,
      policy.salaryManagement,
      policy.salaryPayment,
    ];
    return configs.any((c) => c.isAuthorized(roleId, user.id));
  }

  // ─── Account Visibility ──────────────────────────────────────

  /// Can [user] see [account] and record expenses on it?
  ///
  /// Admin / Super Admin see every account; everyone else only the accounts
  /// assigned to them (see [isAssignedToAccount]). An account with nobody
  /// assigned is visible to admins only.
  static bool canSeeAccount({
    required UserEntity? user,
    required FundAccountEntity account,
    String? employeeName,
  }) {
    if (user == null) return false;
    if (user.isAdmin) return true;
    return isAssignedToAccount(
      user: user,
      account: account,
      employeeName: employeeName,
    );
  }

  /// Is [user] assigned to [account], by name or through their role?
  ///
  /// People are matched by their linked employee id, or by name against the
  /// account's assignees (older accounts only stored the coordinator's
  /// name). Pass the current name of the user's linked employee as
  /// [employeeName] when it is known, so a stale name saved on the login
  /// does not hide their accounts. Very old accounts stored the
  /// coordinator's login id instead; that still matches too.
  static bool isAssignedToAccount({
    required UserEntity? user,
    required FundAccountEntity account,
    String? employeeName,
  }) {
    if (user == null) return false;

    final legacyId = account.assignedToId ?? '';
    if (legacyId.isNotEmpty && legacyId == user.id) return true;

    final employeeId = user.employeeId ?? '';
    if (employeeId.isNotEmpty &&
        account.assignedEmployeeIds.contains(employeeId)) {
      return true;
    }

    final assignees = account.assigneeNames
        .map((n) => n.trim().toLowerCase())
        .where((n) => n.isNotEmpty)
        .toSet();
    if (assignees.isNotEmpty) {
      final names = [employeeName, user.employeeName, user.actorLabel]
          .map((n) => n?.trim().toLowerCase() ?? '')
          .where((n) => n.isNotEmpty);
      if (names.any(assignees.contains)) return true;
    }

    if (account.assignedRoles.isNotEmpty) {
      final roleId = RbacManager.normalizeRoleId(user.roleId);
      if (account.assignedRoles
          .any((r) => RbacManager.normalizeRoleId(r) == roleId)) {
        return true;
      }
    }
    return false;
  }
}
