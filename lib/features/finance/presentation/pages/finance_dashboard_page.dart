import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:xloop_invoice/features/finance/presentation/pages/expense_form_page.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../employee/presentation/providers/employee_provider.dart';
import '../providers/finance_provider.dart';
import '../providers/fund_account_provider.dart';
import '../providers/visible_fund_accounts.dart';
import '../providers/cash_advance_provider.dart';
import '../providers/salary_provider.dart';
import '../providers/finance_live_sync.dart';
import '../providers/finance_report_provider.dart';
import '../providers/petty_cash_provider.dart';
import '../../domain/services/finance_change_feed.dart';
import '../widgets/expense_summary_card.dart';
import '../widgets/finance_dialog_helpers.dart';
import '../widgets/finance_nav_tabs.dart';
import 'expense_list_page.dart';
import 'fund_accounts_page.dart';
import 'petty_cash_page.dart';
import 'cash_advances_page.dart';
import 'salaries_page.dart';
import 'finance_master_data_page.dart';
import 'finance_reports_page.dart';
import '../../domain/entities/expense_entity.dart';
import '../../domain/entities/finance_policy_entity.dart';
import '../../domain/services/finance_permission_service.dart';
import '../../domain/entities/fund_account_entity.dart';

// ── Design tokens for Finance module ─────────────────────────────────────────
class FinDT {
  static const bgPage = Color(0xFFF4F6FB);
  static const bgCard = Colors.white;
  static const brand = Color(0xFF4F46E5);
  static const brandLight = Color(0xFFEEF2FF);
  static const textPrimary = Color(0xFF111827);
  static const textSecondary = Color(0xFF6B7280);
  static const textMuted = Color(0xFF9CA3AF);
  static const border = Color(0xFFE5E7EB);
  static const borderLight = Color(0xFFF3F4F6);
  static const shadow = Color(0x0A000000);
  static const danger = Color(0xFFDC2626);
  static const success = Color(0xFF16A34A);
  static const warning = Color(0xFFD97706);
}

/// The main Finance & Expense Management screen.
///
/// Contains a tabbed interface:
/// - Overview (dashboard summary)
/// - Expenses (list with filters)
/// - Fund Accounts
/// - Petty Cash Sessions
/// - Cash Advances / Salaries
/// - Reports (filtered ledger / income / expense reports, Excel & PDF)
/// - Master Data
class FinanceDashboardPage extends StatefulWidget {
  const FinanceDashboardPage({super.key});

  @override
  State<FinanceDashboardPage> createState() => _FinanceDashboardPageState();
}

class _FinanceDashboardPageState extends State<FinanceDashboardPage>
    with SingleTickerProviderStateMixin {
  FinanceTab _selectedTab = FinanceTab.overview;
  late AnimationController _animController;
  late Animation<double> _fadeIn;
  bool _dataFetched = false;

  /// Reloads what other devices change while finance is open.
  late final FinanceLiveSync _liveSync;

  @override
  void initState() {
    super.initState();
    _liveSync = FinanceLiveSync(
      feed: context.read<FinanceChangeFeed>(),
      finance: context.read<FinanceProvider>(),
      accounts: context.read<FundAccountProvider>(),
      pettyCash: context.read<PettyCashProvider>(),
      advances: context.read<CashAdvanceProvider>(),
      salaries: context.read<SalaryProvider>(),
      reports: context.read<FinanceReportProvider>(),
      reportsVisible: () => mounted && _selectedTab == FinanceTab.reports,
    )..start();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _fadeIn = CurvedAnimation(parent: _animController, curve: Curves.easeOut);

    // Defer data fetching to avoid setState-during-build errors.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_dataFetched) {
        _dataFetched = true;
        _loadData();
      }
    });
  }

  Future<void> _loadData() async {
    final financeProvider = context.read<FinanceProvider>();
    final accountProvider = context.read<FundAccountProvider>();
    final advanceProvider = context.read<CashAdvanceProvider>();
    final salaryProvider = context.read<SalaryProvider>();

    await Future.wait([
      financeProvider.fetchAllExpenses(),
      financeProvider.fetchCategories(),
      financeProvider.fetchFinancePolicy(),
      accountProvider.fetchAllAccounts(),
      accountProvider.fetchAccountTypes(),
      advanceProvider.load(),
      salaryProvider.load(),
    ]);

    if (mounted) {
      _animController.forward();
    }
  }

  @override
  void dispose() {
    _liveSync.dispose();
    _animController.dispose();
    super.dispose();
  }

  /// Last scope handed to [FinanceProvider.setExpenseScope], so it is only
  /// recomputed when the user, the accounts or the employees change.
  String? _scopeKey;

  /// Limits the expenses every tab shows to the accounts the user may see.
  /// Admins see every expense.
  void _syncExpenseScope(String key) {
    if (key == _scopeKey) return;
    _scopeKey = key;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final user = context.read<AuthProvider>().user;
      final finance = context.read<FinanceProvider>();
      if (user?.isAdmin ?? false) {
        finance.setExpenseScope(null);
        return;
      }
      final ids = context
          .visibleFundAccounts(includeInactive: true)
          .map((a) => a.id)
          .toSet();
      finance.setExpenseScope(ids, userId: user?.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = context.select<AuthProvider, Object?>((p) => p.user);
    final isAdmin = context.select<AuthProvider, bool>(
      (p) => p.user?.isAdmin ?? false,
    );
    _syncExpenseScope([
      user.hashCode,
      context.select<FundAccountProvider, int>(
        (p) => Object.hashAll(p.accounts),
      ),
      context.select<EmployeeProvider, int>((p) => p.employees.length),
    ].join('|'));

    final tabs = FinanceTab.visibleTo(isAdmin: isAdmin);

    // Advances waiting on this user: requests to approve, approved ones to
    // hand over.
    final policy = context.select<FinanceProvider, FinancePolicyEntity>(
      (p) => p.policy,
    );
    final authUser = context.read<AuthProvider>().user;
    final advancesWaiting = context.select<CashAdvanceProvider, int>(
      (p) =>
          (FinancePermissionService.canApproveAdvances(
                user: authUser,
                policy: policy,
              )
              ? p.pendingApprovalCount
              : 0) +
          (FinancePermissionService.canManageCashAdvances(
                user: authUser,
                policy: policy,
              )
              ? p.awaitingIssueCount
              : 0),
    );
    // Expenses not paid yet on the accounts this user sees: the same figure
    // as the "All Accounts · N pending" tab of the expense list.
    final visibleAccountIds =
        context.visibleFundAccounts().map((a) => a.id).toSet();
    final expensesPending = context.select<FinanceProvider, int>(
      (p) => p.walletCommitments
          .where((e) => visibleAccountIds.contains(e.fundAccountId))
          .length,
    );
    // Salaries and trip settlements due and still pending: last month's
    // always, this month's only from the 25th.
    final salariesPending = context.select<SalaryProvider, int>(
      (p) => p.duePendingCount,
    );
    // A tab the user can no longer see (e.g. after a role change) falls
    // back to Overview.
    final selectedTab =
        tabs.contains(_selectedTab) ? _selectedTab : FinanceTab.overview;

    return Scaffold(
      backgroundColor: FinDT.bgPage,
      body: FadeTransition(
        opacity: _fadeIn,
        child: RefreshIndicator(
          color: FinDT.brand,
          onRefresh: _loadData,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              // ── Header ──────────────────────────────────────
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(28.w, 28.h, 28.w, 0),
                  child: _buildHeader(),
                ),
              ),

              // ── Tab Navigation ──────────────────────────────
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(28.w, 20.h, 28.w, 0),
                  child: FinanceNavTabs(
                    tabs: tabs,
                    badges: {
                      FinanceTab.expenses: expensesPending,
                      FinanceTab.advances: advancesWaiting,
                      FinanceTab.salaries: salariesPending,
                    },
                    selected: selectedTab,
                    onChanged: (tab) {
                      setState(() => _selectedTab = tab);
                    },
                  ),
                ),
              ),

              // ── Tab Content ─────────────────────────────────
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(28.w, 20.h, 28.w, 28.h),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: _buildTabContent(selectedTab),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool get _isDevMode {
    const env = String.fromEnvironment('ENV', defaultValue: 'prod');
    return env == 'dev' || kDebugMode;
  }

  Future<void> _confirmResetDevData() async {
    final confirmed = await showFinConfirmationDialog(
      context: context,
      title: 'Reset All Finance Test Data',
      icon: Icons.delete_sweep_rounded,
      iconColor: FinDT.danger,
      message:
          'This will PERMANENTLY wipe all test data in the DEV environment across:\n'
          '• Expenses & receipts\n'
          '• Fund accounts & balances\n'
          '• Ledger transaction history\n'
          '• Petty cash sessions & day locks\n'
          '• Cash advances\n'
          '• Salary payments & payroll setup\n\n'
          'Are you sure you want to wipe all finance test data and start fresh?',
      confirmLabel: 'Wipe & Reset All',
      confirmColor: FinDT.danger,
    );

    if (confirmed != true || !mounted) return;

    final finProv = context.read<FinanceProvider>();
    final fundProv = context.read<FundAccountProvider>();
    final advanceProv = context.read<CashAdvanceProvider>();
    final salaryProv = context.read<SalaryProvider>();

    try {
      await finProv.resetFinanceData();
      await Future.wait([
        finProv.fetchAllExpenses(),
        finProv.fetchCategories(),
        fundProv.fetchAllAccounts(),
        advanceProv.load(),
        salaryProv.load(),
      ]);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'All finance module test data has been successfully reset.',
            ),
            backgroundColor: FinDT.success,
            duration: Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to reset test data: $e'),
            backgroundColor: FinDT.danger,
          ),
        );
      }
    }
  }

  Widget _buildHeader() {
    final now = DateTime.now();
    final dateStr = DateFormat('EEEE, MMMM d, y').format(now);

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Finance & Expenses',
                style: GoogleFonts.inter(
                  fontSize: 26.sp,
                  fontWeight: FontWeight.w800,
                  color: FinDT.textPrimary,
                  letterSpacing: -0.5,
                ),
              ),
              SizedBox(height: 4.h),
              Text(
                dateStr,
                style: GoogleFonts.inter(
                  fontSize: 13.sp,
                  fontWeight: FontWeight.w400,
                  color: FinDT.textSecondary,
                ),
              ),
            ],
          ),
        ),
        if (_isDevMode) ...[
          _buildActionButton(
            icon: Icons.delete_sweep_rounded,
            label: 'Reset Dev Data',
            isPrimary: false,
            isDanger: true,
            onTap: _confirmResetDevData,
          ),
          SizedBox(width: 10.w),
        ],
        _buildActionButton(
          icon: Icons.add_rounded,
          label: 'New Expense',
          onTap: () => _navigateToExpenseForm(),
        ),
        SizedBox(width: 10.w),
        _buildActionButton(
          icon: Icons.refresh_rounded,
          label: 'Refresh',
          isPrimary: false,
          onTap: _loadData,
        ),
      ],
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool isPrimary = true,
    bool isDanger = false,
  }) {
    final bgColor = isDanger
        ? const Color(0xFFFEF2F2)
        : isPrimary
            ? FinDT.brand
            : Colors.white;
    final fgColor = isDanger
        ? FinDT.danger
        : isPrimary
            ? Colors.white
            : FinDT.textPrimary;
    final borderColor = isDanger
        ? const Color(0xFFFECACA)
        : isPrimary
            ? null
            : FinDT.border;
    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(12.r),
      elevation: isPrimary ? 0 : 0,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12.r),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 10.h),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12.r),
            border: borderColor != null ? Border.all(color: borderColor) : null,
            boxShadow: isPrimary
                ? [
                    BoxShadow(
                      color: FinDT.brand.withValues(alpha: 0.3),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 16.sp,
                color: fgColor,
              ),
              SizedBox(width: 6.w),
              Text(
                label,
                style: GoogleFonts.inter(
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w600,
                  color: fgColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTabContent(FinanceTab tab) {
    switch (tab) {
      case FinanceTab.overview:
        return _OverviewTab(key: const ValueKey('overview'));
      case FinanceTab.expenses:
        return const ExpenseListPage(key: ValueKey('expenses'));
      case FinanceTab.accounts:
        return const FundAccountsPage(key: ValueKey('accounts'));
      case FinanceTab.pettyCash:
        return const PettyCashPage(key: ValueKey('petty'));
      case FinanceTab.advances:
        return const CashAdvancesPage(key: ValueKey('advances'));
      case FinanceTab.salaries:
        return const SalariesPage(key: ValueKey('salaries'));
      case FinanceTab.reports:
        return const FinanceReportsPage(key: ValueKey('reports'));
      case FinanceTab.masterData:
        return const FinanceMasterDataPage(key: ValueKey('master_data'));
    }
  }

  void _navigateToExpenseForm() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ExpenseFormPage()),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// OVERVIEW TAB
// ═══════════════════════════════════════════════════════════════════════════════

class _OverviewTab extends StatelessWidget {
  const _OverviewTab({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer2<FinanceProvider, FundAccountProvider>(
      builder: (context, finProv, accProv, _) {
        if (finProv.isLoading || accProv.isLoading) {
          return _buildLoadingState();
        }

        final formatter = NumberFormat('#,##0.00', 'en_US');
        // Only the expenses and accounts this user may see; admins see all.
        final expenses = finProv.scopedExpenses;
        final accounts = context.visibleFundAccounts();
        final totalBalance =
            accounts.fold(0.0, (sum, a) => sum + a.currentBalance);
        final totalExpenses = expenses.fold(0.0, (sum, e) => sum + e.amount);
        final pendingCount = expenses
            .where((e) => e.status == ExpenseStatus.pending)
            .length;
        final thisMonthExpenses = expenses
            .where(
              (e) =>
                  e.date.month == DateTime.now().month &&
                  e.date.year == DateTime.now().year,
            )
            .fold(0.0, (sum, e) => sum + e.amount);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Stat Cards ──────────────────────────────────
            GridView.count(
              crossAxisCount: 4,
              mainAxisSpacing: 16.h,
              crossAxisSpacing: 16.w,
              childAspectRatio: 1.6,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                ExpenseSummaryCard(
                  label: 'Total Expenses',
                  value: '${formatter.format(totalExpenses)} SAR',
                  icon: Icons.payments_outlined,
                  startColor: const Color(0xFF4F46E5),
                  endColor: const Color(0xFF7C3AED),
                  subtitle: '${expenses.length} records',
                ),
                ExpenseSummaryCard(
                  label: 'This Month',
                  value: '${formatter.format(thisMonthExpenses)} SAR',
                  icon: Icons.calendar_month_outlined,
                  startColor: const Color(0xFF0891B2),
                  endColor: const Color(0xFF06B6D4),
                  subtitle: DateFormat('MMMM y').format(DateTime.now()),
                ),
                ExpenseSummaryCard(
                  label: 'Pending Approval',
                  value: '$pendingCount',
                  icon: Icons.pending_actions_outlined,
                  startColor: const Color(0xFFD97706),
                  endColor: const Color(0xFFF59E0B),
                  subtitle: 'Requires review',
                ),
                ExpenseSummaryCard(
                  label: 'Total Accounts',
                  value: '${formatter.format(totalBalance)} SAR',
                  icon: Icons.account_balance_wallet_outlined,
                  startColor: const Color(0xFF16A34A),
                  endColor: const Color(0xFF22C55E),
                  subtitle: '${accounts.length} active',
                ),
              ],
            ),

            SizedBox(height: 24.h),

            // ── Recent Expenses ─────────────────────────────
            _SectionCard(
              title: 'Recent Expenses',
              subtitle:
                  'Last ${expenses.length > 10 ? 10 : expenses.length} records',
              actionLabel: 'View All',
              onAction: () {},
              child: expenses.isEmpty
                  ? _buildEmptyState(
                      'No expenses recorded yet',
                      'Start by adding your first expense record',
                      Icons.receipt_long_outlined,
                    )
                  : _RecentExpensesList(
                      expenses: expenses.take(10).toList(),
                      accounts: accProv.accounts,
                    ),
            ),

            SizedBox(height: 16.h),

            // ── Fund Account Summary ────────────────────────
            _SectionCard(
              title: 'Fund Accounts',
              subtitle: '${accounts.length} active accounts',
              actionLabel: 'Manage',
              onAction: () {},
              child: accounts.isEmpty
                  ? (accProv.activeAccounts.isEmpty
                      ? _buildEmptyState(
                          'No fund accounts yet',
                          'Create your first virtual account to start tracking',
                          Icons.account_balance_outlined,
                        )
                      : _buildEmptyState(
                          'No accounts assigned to you',
                          'Ask an admin to assign you a fund account',
                          Icons.account_balance_outlined,
                        ))
                  : _FundAccountsSummary(accounts: accounts),
            ),
          ],
        );
      },
    );
  }

  Widget _buildLoadingState() {
    return Column(
      children: [
        GridView.count(
          crossAxisCount: 4,
          mainAxisSpacing: 16.h,
          crossAxisSpacing: 16.w,
          childAspectRatio: 1.6,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: List.generate(
            4,
            (_) => Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16.r),
              ),
              child: Center(
                child: SizedBox(
                  width: 24.w,
                  height: 24.w,
                  child: const CircularProgressIndicator(
                    strokeWidth: 2,
                    color: FinDT.brand,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState(String title, String subtitle, IconData icon) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 40.h),
      child: Center(
        child: Column(
          children: [
            Container(
              padding: EdgeInsets.all(16.w),
              decoration: BoxDecoration(
                color: FinDT.brandLight,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 32.sp, color: FinDT.brand),
            ),
            SizedBox(height: 16.h),
            Text(
              title,
              style: GoogleFonts.inter(
                fontSize: 14.sp,
                fontWeight: FontWeight.w600,
                color: FinDT.textPrimary,
              ),
            ),
            SizedBox(height: 4.h),
            Text(
              subtitle,
              style: GoogleFonts.inter(
                fontSize: 12.sp,
                color: FinDT.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// SECTION CARD WRAPPER
// ═══════════════════════════════════════════════════════════════════════════════

class _SectionCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget child;

  const _SectionCard({
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: FinDT.border),
        boxShadow: [
          BoxShadow(
            color: FinDT.shadow,
            blurRadius: 12,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.all(20.w),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: GoogleFonts.inter(
                          fontSize: 15.sp,
                          fontWeight: FontWeight.w700,
                          color: FinDT.textPrimary,
                        ),
                      ),
                      if (subtitle != null) ...[
                        SizedBox(height: 2.h),
                        Text(
                          subtitle!,
                          style: GoogleFonts.inter(
                            fontSize: 12.sp,
                            color: FinDT.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (actionLabel != null && onAction != null)
                  TextButton(
                    onPressed: onAction,
                    style: TextButton.styleFrom(
                      foregroundColor: FinDT.brand,
                      padding: EdgeInsets.symmetric(
                        horizontal: 12.w,
                        vertical: 6.h,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8.r),
                      ),
                    ),
                    child: Text(
                      actionLabel!,
                      style: GoogleFonts.inter(
                        fontSize: 12.sp,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Divider(height: 1, color: FinDT.borderLight),
          child,
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// RECENT EXPENSES LIST
// ═══════════════════════════════════════════════════════════════════════════════

class _RecentExpensesList extends StatelessWidget {
  final List<ExpenseEntity> expenses;
  final List<FundAccountEntity> accounts;

  const _RecentExpensesList({
    required this.expenses,
    required this.accounts,
  });

  String _resolveAccountName(ExpenseEntity expense) {
    if (expense.fundAccountName != null &&
        expense.fundAccountName!.trim().isNotEmpty) {
      return expense.fundAccountName!;
    }
    try {
      return accounts
          .firstWhere((a) => a.id == expense.fundAccountId)
          .name;
    } catch (_) {
      return expense.fundAccountId.isEmpty ? '—' : expense.fundAccountId;
    }
  }

  @override
  Widget build(BuildContext context) {
    final formatter = NumberFormat('#,##0.00', 'en_US');
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: expenses.length,
      separatorBuilder: (_, __) => Divider(height: 1, color: FinDT.borderLight),
      itemBuilder: (context, index) {
        final expense = expenses[index];
        final statusColor = _statusColor(expense.status);
        final accountName = _resolveAccountName(expense);

        return Padding(
          padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 14.h),
          child: Row(
            children: [
              // Type icon
              Container(
                padding: EdgeInsets.all(10.w),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10.r),
                ),
                child: Icon(
                  _categoryIcon(expense.expenseCategory),
                  color: statusColor,
                  size: 18.sp,
                ),
              ),
              SizedBox(width: 14.w),
              // Details
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            expense.expenseType,
                            style: GoogleFonts.inter(
                              fontSize: 13.sp,
                              fontWeight: FontWeight.w600,
                              color: FinDT.textPrimary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        SizedBox(width: 8.w),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 6.w,
                            vertical: 2.h,
                          ),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(4.r),
                          ),
                          child: Text(
                            expense.status.displayName,
                            style: GoogleFonts.inter(
                              fontSize: 9.sp,
                              fontWeight: FontWeight.w600,
                              color: statusColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 3.h),
                    Text(
                      '${expense.referenceNumber} • ${expense.submittedBy} • ${DateFormat('dd MMM yyyy').format(expense.date)}',
                      style: GoogleFonts.inter(
                        fontSize: 11.sp,
                        color: FinDT.textMuted,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    SizedBox(height: 4.h),
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 6.w,
                        vertical: 2.h,
                      ),
                      decoration: BoxDecoration(
                        color: FinDT.brandLight,
                        borderRadius: BorderRadius.circular(4.r),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.account_balance_wallet_outlined,
                            size: 10.sp,
                            color: FinDT.brand,
                          ),
                          SizedBox(width: 4.w),
                          Flexible(
                            child: Text(
                              accountName,
                              style: GoogleFonts.inter(
                                fontSize: 9.sp,
                                fontWeight: FontWeight.w600,
                                color: FinDT.brand,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // Amount
              Text(
                '${formatter.format(expense.amount)} ${expense.currency}',
                style: GoogleFonts.inter(
                  fontSize: 14.sp,
                  fontWeight: FontWeight.w700,
                  color: FinDT.textPrimary,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Color _statusColor(ExpenseStatus status) {
    switch (status) {
      case ExpenseStatus.draft:
        return FinDT.textSecondary;
      case ExpenseStatus.pending:
        return FinDT.warning;
      case ExpenseStatus.approved:
        return const Color(0xFF059669);
      case ExpenseStatus.paid:
        return FinDT.success;
      case ExpenseStatus.rejected:
        return FinDT.danger;
      case ExpenseStatus.voided:
        return const Color(0xFF7C3AED);
      case ExpenseStatus.closed:
        return FinDT.textSecondary;
    }
  }

  IconData _categoryIcon(String category) {
    switch (category.toUpperCase()) {
      case 'COMPANY':
        return Icons.business_outlined;
      case 'EMPLOYEES':
        return Icons.badge_outlined;
      case 'VEHICLES':
        return Icons.directions_car_outlined;
      default:
        return Icons.receipt_outlined;
    }
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// FUND ACCOUNTS SUMMARY
// ═══════════════════════════════════════════════════════════════════════════════

class _FundAccountsSummary extends StatelessWidget {
  final List accounts;

  const _FundAccountsSummary({required this.accounts});

  @override
  Widget build(BuildContext context) {
    final formatter = NumberFormat('#,##0.00', 'en_US');
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: accounts.length,
      separatorBuilder: (_, __) => Divider(height: 1, color: FinDT.borderLight),
      itemBuilder: (context, index) {
        final account = accounts[index];
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 14.h),
          child: Row(
            children: [
              Container(
                padding: EdgeInsets.all(10.w),
                decoration: BoxDecoration(
                  color: FinDT.brand.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10.r),
                ),
                child: Icon(
                  Icons.account_balance_wallet_outlined,
                  color: FinDT.brand,
                  size: 18.sp,
                ),
              ),
              SizedBox(width: 14.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      account.name,
                      style: GoogleFonts.inter(
                        fontSize: 13.sp,
                        fontWeight: FontWeight.w600,
                        color: FinDT.textPrimary,
                      ),
                    ),
                    SizedBox(height: 2.h),
                    Text(
                      account.code,
                      style: GoogleFonts.inter(
                        fontSize: 11.sp,
                        color: FinDT.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '${formatter.format(account.currentBalance)} ${account.currency}',
                style: GoogleFonts.inter(
                  fontSize: 14.sp,
                  fontWeight: FontWeight.w700,
                  color: account.currentBalance >= 0
                      ? FinDT.textPrimary
                      : FinDT.danger,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
