import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import '../../../../core/utils/activity_logger.dart';
import '../../../auth/domain/entities/user_entity.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../employee/domain/entities/employee_entity.dart';
import '../../../employee/presentation/providers/employee_provider.dart';
import '../../../../widgets/searchable_dropdown.dart';
import '../../domain/entities/cash_advance_entity.dart';
import '../../domain/entities/finance_policy_entity.dart';
import '../../domain/entities/fund_account_entity.dart';
import '../../domain/services/finance_export_service.dart';
import '../../domain/services/finance_permission_service.dart';
import '../providers/cash_advance_provider.dart';
import '../providers/salary_provider.dart';
import '../providers/fund_account_provider.dart';
import '../providers/finance_provider.dart';
import '../providers/visible_fund_accounts.dart';
import '../widgets/finance_dialog_helpers.dart';
import '../widgets/petty_bucket_selector.dart';
import '../widgets/settle_advance_dialog.dart';
import 'finance_dashboard_page.dart';
import 'package:xloop_invoice/core/widgets/app_dropdown.dart';
import '../widgets/fin_horizontal_scroll.dart';

/// Issue, monitor, and settle staff cash advances / operational floats.
class CashAdvancesPage extends StatefulWidget {
  const CashAdvancesPage({super.key});

  @override
  State<CashAdvancesPage> createState() => _CashAdvancesPageState();
}

class _CashAdvancesPageState extends State<CashAdvancesPage> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _selectedStatusFilter = 'ALL';
  String? _selectedFundAccountFilter;
  DateTimeRange? _issuedRange;
  // Set from "Pending by Employee"; matches by id so similar names don't mix.
  String? _employeeFilterId;
  String? _employeeFilterName;

  bool get _hasActiveFilters =>
      _selectedStatusFilter != 'ALL' ||
      _selectedFundAccountFilter != null ||
      _issuedRange != null ||
      _employeeFilterId != null ||
      _searchCtrl.text.trim().isNotEmpty;

  void _clearFilters() {
    _searchCtrl.clear();
    setState(() {
      _selectedStatusFilter = 'ALL';
      _selectedFundAccountFilter = null;
      _issuedRange = null;
      _employeeFilterId = null;
      _employeeFilterName = null;
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<CashAdvanceProvider>().load();
      context.read<EmployeeProvider>().fetchAllEmployees();
      context.read<FundAccountProvider>().fetchAllAccounts();
      // Approvers see each employee's monthly pay next to the request.
      final salaries = context.read<SalaryProvider>();
      if (_canApprove && salaries.structures.isEmpty) salaries.load();
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  // ─── Who is acting ───────────────────────────────────────────

  UserEntity? get _user => context.read<AuthProvider>().user;

  /// Admins and Super Admins need nobody else's approval: their requests are
  /// approved as they are raised, they may issue an advance to themselves,
  /// and their write-offs go through straight away.
  bool get _isAdmin => _user?.isAdmin ?? false;
  FinancePolicyEntity get _policy => context.read<FinanceProvider>().policy;
  String get _actorName => _user?.actorLabel ?? 'Admin';
  String get _actorId => _user?.id ?? '';

  /// Requests advances, hands over the cash, settles.
  bool get _canManage => FinancePermissionService.canManageCashAdvances(
        user: _user,
        policy: _policy,
      );

  bool get _canApprove => FinancePermissionService.canApproveAdvances(
        user: _user,
        policy: _policy,
      );

  /// What [employeeId] owes and will owe with [amount] more, against the
  /// limits for their employment type. [excludeId] is the advance being
  /// decided, so it isn't counted twice.
  AdvanceOwedCheck _owedCheck({
    required String employeeId,
    required double amount,
    required String currency,
    String? excludeId,
  }) {
    final employee = context
        .read<EmployeeProvider>()
        .employees
        .where((e) => e.id == employeeId)
        .firstOrNull;
    final limits = _policy.advanceOwedLimits(
      employee?.employmentType ?? EmploymentType.internal,
    );
    // The limits are in SAR, so other currencies are never blocked.
    final sar = currency == 'SAR';
    return AdvanceOwedCheck.compute(
      advances: context.read<CashAdvanceProvider>().advances,
      employeeId: employeeId,
      amount: amount,
      currency: currency,
      blockAbove: sar ? limits.blockAbove : 0,
      warnAbove: sar ? limits.warnAbove : 0,
      excludeId: excludeId,
    );
  }

  /// Posts to the activity feed. Never blocks the action it reports.
  Future<void> _notify(String title, String message, String advanceId) async {
    try {
      await ActivityLogger.log(
        context,
        title: title,
        message: message,
        relatedId: advanceId,
      );
    } catch (_) {}
  }

  void _snack(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? FinDT.danger : FinDT.success,
      ),
    );
  }

  /// "StateError: Bad state: x" → "x".
  static String _errorText(Object e) => e
      .toString()
      .replaceFirst(RegExp(r'^(Bad state|Invalid argument\(s\)|Exception): '), '');

  String _money(double v, String currency) =>
      '${NumberFormat('#,##0.00').format(v)} $currency';

  List<CashAdvanceEntity> _filterAdvances(List<CashAdvanceEntity> advances) {
    return advances.where((a) {
      // Status filter
      if (_selectedStatusFilter == 'REQUESTED' && !a.isAwaitingApproval) {
        return false;
      }
      if (_selectedStatusFilter == 'APPROVED' && !a.isAwaitingIssue) {
        return false;
      }
      if (_selectedStatusFilter == 'CLOSED' &&
          a.status != CashAdvanceStatus.rejected &&
          a.status != CashAdvanceStatus.cancelled) {
        return false;
      }
      if (_selectedStatusFilter == 'OPEN' && a.status != CashAdvanceStatus.open) {
        return false;
      }
      if (_selectedStatusFilter == 'PARTIALLY_SETTLED' &&
          a.status != CashAdvanceStatus.partiallySettled) {
        return false;
      }
      if (_selectedStatusFilter == 'SETTLED' &&
          a.status != CashAdvanceStatus.settled) {
        return false;
      }
      if (_selectedStatusFilter == 'WRITTEN_OFF' &&
          a.status != CashAdvanceStatus.writtenOff) {
        return false;
      }
      if (_selectedStatusFilter == 'ACTIVE' && !a.isOpen) {
        return false;
      }

      // Fund account filter
      if (_selectedFundAccountFilter != null &&
          _selectedFundAccountFilter!.isNotEmpty &&
          a.fundAccountId != _selectedFundAccountFilter) {
        return false;
      }

      if (_employeeFilterId != null && a.employeeId != _employeeFilterId) {
        return false;
      }

      // Issue date range, both ends inclusive
      if (_issuedRange != null) {
        final day = DateUtils.dateOnly(a.issuedAt);
        if (day.isBefore(_issuedRange!.start) ||
            day.isAfter(_issuedRange!.end)) {
          return false;
        }
      }

      // Search matches only the employee who took the advance
      final q = _searchCtrl.text.trim().toLowerCase();
      if (q.isNotEmpty && !a.employeeName.toLowerCase().contains(q)) {
        return false;
      }

      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat('#,##0.00');

    return Consumer2<CashAdvanceProvider, FundAccountProvider>(
      builder: (context, provider, accounts, child) {
        // Non-admins only see advances paid from accounts assigned to them,
        // plus requests waiting on them as approver and ones they raised.
        final visibleIds = context
            .visibleFundAccounts(includeInactive: true)
            .map((a) => a.id)
            .toSet();
        final canApprove = _canApprove;
        final canManage = _canManage;
        final userId = _actorId;
        final allAdvances = context.seesAllFundAccounts
            ? provider.advances
            : provider.advances
                .where((a) =>
                    visibleIds.contains(a.fundAccountId) ||
                    (canApprove && a.status.isInWorkflow) ||
                    (userId.isNotEmpty && a.requestedByUserId == userId))
                .toList();
        final filteredAdvances = _filterAdvances(allAdvances);

        // Money figures count only advances whose cash was handed over.
        final issued = allAdvances.where((a) => a.isIssued);
        final totalIssued = issued.fold(0.0, (sum, a) => sum + a.amount);
        // Only open advances are still owed; a written-off balance is a
        // booked loss, shown on its own card.
        final totalOutstanding = issued
            .where((a) => a.isOpen)
            .fold(0.0, (sum, a) => sum + a.outstanding);
        final writtenOff = issued
            .where((a) => a.status == CashAdvanceStatus.writtenOff)
            .toList();
        final totalWrittenOff =
            writtenOff.fold(0.0, (sum, a) => sum + a.outstanding);
        final totalSettled =
            issued.fold(0.0, (sum, a) => sum + a.settledAmount);
        final activeCount = allAdvances.where((a) => a.isOpen).length;
        final pendingApproval =
            allAdvances.where((a) => a.isAwaitingApproval).length;
        final awaitingIssue =
            allAdvances.where((a) => a.isAwaitingIssue).length;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Top Action & Summary Bar ────────────────────────────
            Container(
              padding: EdgeInsets.all(16.w),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14.r),
                border: Border.all(color: FinDT.border),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.02),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: EdgeInsets.all(8.w),
                        decoration: BoxDecoration(
                          color: FinDT.brand.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10.r),
                        ),
                        child: Icon(
                          Icons.payments_outlined,
                          size: 20.sp,
                          color: FinDT.brand,
                        ),
                      ),
                      SizedBox(width: 12.w),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Cash Advances & Floats',
                            style: GoogleFonts.inter(
                              fontSize: 15.sp,
                              fontWeight: FontWeight.w700,
                              color: FinDT.textPrimary,
                            ),
                          ),
                          SizedBox(height: 2.h),
                          Text(
                            'Request, approve and hand over staff advances, track settlements and outstanding balances',
                            style: GoogleFonts.inter(
                              fontSize: 11.sp,
                              color: FinDT.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: allAdvances.isEmpty
                            ? null
                            : () async {
                                final name =
                                    'advances_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.csv';
                                await FinanceExportService.shareCsv(
                                  fileName: name,
                                  csvContent:
                                      FinanceExportService.advancesToCsv(allAdvances),
                                );
                              },
                        icon: Icon(Icons.download_rounded, size: 15.sp),
                        label: Text(
                          'Export CSV',
                          style: GoogleFonts.inter(
                            fontSize: 12.sp,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: FinDT.brand,
                          side: BorderSide(
                            color: FinDT.brand.withValues(alpha: 0.4),
                          ),
                          padding: EdgeInsets.symmetric(
                            horizontal: 14.w,
                            vertical: 10.h,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10.r),
                          ),
                        ),
                      ),
                      SizedBox(width: 10.w),
                      ElevatedButton.icon(
                        onPressed: canManage
                            ? () => _showRequestDialog(context)
                            : null,
                        icon: Icon(Icons.add_rounded, size: 16.sp),
                        label: Text(
                          'Request Advance',
                          style: GoogleFonts.inter(
                            fontSize: 12.sp,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          foregroundColor: Colors.white,
                          backgroundColor: FinDT.brand,
                          elevation: 0,
                          padding: EdgeInsets.symmetric(
                            horizontal: 16.w,
                            vertical: 10.h,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10.r),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            SizedBox(height: 16.h),

            // ── KPI Summary Cards ───────────────────────────────────
            GridView.count(
              crossAxisCount: 5,
              mainAxisSpacing: 14.h,
              crossAxisSpacing: 14.w,
              childAspectRatio: 1.45,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _buildKpiCard(
                  title: 'Total Advances Issued',
                  value: '${fmt.format(totalIssued)} SAR',
                  subtitle: '${issued.length} advances handed over',
                  icon: Icons.payments_outlined,
                  color: FinDT.brand,
                ),
                _buildKpiCard(
                  title: 'Outstanding Float',
                  value: '${fmt.format(totalOutstanding)} SAR',
                  subtitle: '$activeCount active float(s)',
                  icon: Icons.pending_actions_rounded,
                  color: totalOutstanding > 0 ? FinDT.warning : FinDT.success,
                ),
                _buildKpiCard(
                  title: 'Written Off',
                  value: '${fmt.format(totalWrittenOff)} SAR',
                  subtitle: '${writtenOff.length} advance(s) written off',
                  icon: Icons.money_off_rounded,
                  color: totalWrittenOff > 0
                      ? FinDT.danger
                      : FinDT.textSecondary,
                ),
                _buildKpiCard(
                  title: 'Settled to Date',
                  value: '${fmt.format(totalSettled)} SAR',
                  subtitle: 'Returned / liquidated',
                  icon: Icons.check_circle_outline_rounded,
                  color: FinDT.success,
                ),
                _buildKpiCard(
                  title: 'Pending Approval',
                  value: '$pendingApproval',
                  subtitle: '$awaitingIssue approved, waiting for cash',
                  icon: Icons.hourglass_top_rounded,
                  color: pendingApproval > 0
                      ? _approvalColor
                      : FinDT.textSecondary,
                ),
              ],
            ),
            SizedBox(height: 16.h),

            // ── Search & Filter Controls ────────────────────────────
            Container(
              padding: EdgeInsets.all(14.w),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14.r),
                border: Border.all(color: FinDT.border),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      // Search input
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: _searchCtrl,
                          onChanged: (_) => setState(() {}),
                          style: GoogleFonts.inter(
                            fontSize: 12.sp,
                            color: FinDT.textPrimary,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Search by employee...',
                            hintStyle: GoogleFonts.inter(
                              fontSize: 12.sp,
                              color: FinDT.textMuted,
                            ),
                            prefixIcon: Icon(
                              Icons.search_rounded,
                              size: 18.sp,
                              color: FinDT.textSecondary,
                            ),
                            suffixIcon: _searchCtrl.text.isNotEmpty
                                ? IconButton(
                                    icon: Icon(Icons.clear, size: 16.sp),
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      setState(() {});
                                    },
                                  )
                                : null,
                            filled: true,
                            fillColor: FinDT.bgPage,
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 14.w,
                              vertical: 10.h,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10.r),
                              borderSide: const BorderSide(color: FinDT.border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10.r),
                              borderSide: const BorderSide(color: FinDT.border),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10.r),
                              borderSide: const BorderSide(
                                color: FinDT.brand,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: 12.w),

                      // Fund account filter
                      Consumer<FundAccountProvider>(
                        builder: (context, fundProv, _) {
                          // Closed accounts stay so their history can be
                          // filtered; non-admins get only their own.
                          final accounts = context.visibleFundAccounts(
                            includeInactive: true,
                          );
                          return SizedBox(
                            width: 220.w,
                            child: AppDropdownFormField<String?>(
                              initialValue: _selectedFundAccountFilter,
                              decoration: InputDecoration(
                                hintText: 'All Fund Sources',
                                hintStyle: GoogleFonts.inter(
                                  fontSize: 12.sp,
                                  color: FinDT.textSecondary,
                                ),
                                prefixIcon: Icon(
                                  Icons.account_balance_wallet_outlined,
                                  size: 16.sp,
                                  color: FinDT.brand,
                                ),
                                filled: true,
                                fillColor: FinDT.bgPage,
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 12.w,
                                  vertical: 10.h,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10.r),
                                  borderSide:
                                      const BorderSide(color: FinDT.border),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10.r),
                                  borderSide:
                                      const BorderSide(color: FinDT.border),
                                ),
                              ),
                              style: GoogleFonts.inter(
                                fontSize: 12.sp,
                                color: FinDT.textPrimary,
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('All Fund Sources'),
                                ),
                                ...accounts.map(
                                  (a) => DropdownMenuItem<String?>(
                                    value: a.id,
                                    child: Text(
                                      a.name,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (v) =>
                                  setState(() => _selectedFundAccountFilter = v),
                            ),
                          );
                        },
                      ),
                      SizedBox(width: 12.w),
                      _buildDateRangeButton(context),
                      SizedBox(width: 12.w),
                      OutlinedButton.icon(
                        onPressed: () =>
                            _showPendingByEmployee(context, allAdvances, fmt),
                        icon: Icon(Icons.groups_outlined, size: 15.sp),
                        label: Text(
                          'Pending by Employee',
                          style: GoogleFonts.inter(
                            fontSize: 12.sp,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: FinDT.warning,
                          side: BorderSide(
                            color: FinDT.warning.withValues(alpha: 0.4),
                          ),
                          padding: EdgeInsets.symmetric(
                            horizontal: 14.w,
                            vertical: 12.h,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10.r),
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 12.h),

                  // Status Filter Pills
                  FinHorizontalScroll(
                    child: Row(
                      children: [
                        _buildStatusPill(
                          label: 'All Advances',
                          count: allAdvances.length,
                          value: 'ALL',
                        ),
                        SizedBox(width: 8.w),
                        _buildStatusPill(
                          label: 'Pending Approval',
                          count: pendingApproval,
                          value: 'REQUESTED',
                          color: _approvalColor,
                        ),
                        SizedBox(width: 8.w),
                        _buildStatusPill(
                          label: 'Approved – To Issue',
                          count: awaitingIssue,
                          value: 'APPROVED',
                          color: FinDT.brand,
                        ),
                        SizedBox(width: 8.w),
                        _buildStatusPill(
                          label: 'Active / Open',
                          count: allAdvances.where((a) => a.isOpen).length,
                          value: 'ACTIVE',
                          color: FinDT.warning,
                        ),
                        SizedBox(width: 8.w),
                        _buildStatusPill(
                          label: 'Partially Settled',
                          count: allAdvances
                              .where(
                                (a) =>
                                    a.status ==
                                    CashAdvanceStatus.partiallySettled,
                              )
                              .length,
                          value: 'PARTIALLY_SETTLED',
                          color: const Color(0xFF0891B2),
                        ),
                        SizedBox(width: 8.w),
                        _buildStatusPill(
                          label: 'Fully Settled',
                          count: allAdvances
                              .where(
                                (a) => a.status == CashAdvanceStatus.settled,
                              )
                              .length,
                          value: 'SETTLED',
                          color: FinDT.success,
                        ),
                        SizedBox(width: 8.w),
                        _buildStatusPill(
                          label: 'Written Off',
                          count: allAdvances
                              .where(
                                (a) => a.status == CashAdvanceStatus.writtenOff,
                              )
                              .length,
                          value: 'WRITTEN_OFF',
                          color: FinDT.danger,
                        ),
                        SizedBox(width: 8.w),
                        _buildStatusPill(
                          label: 'Rejected / Cancelled',
                          count: allAdvances
                              .where((a) =>
                                  a.status == CashAdvanceStatus.rejected ||
                                  a.status == CashAdvanceStatus.cancelled)
                              .length,
                          value: 'CLOSED',
                          color: FinDT.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 12.h),

            // ── Totals for whatever the filters currently show ──────
            if (!provider.isLoading && allAdvances.isNotEmpty) ...[
              _buildFilteredSummary(filteredAdvances, fmt),
              SizedBox(height: 12.h),
            ],

            // ── Advances List ───────────────────────────────────────
            if (provider.isLoading)
              Padding(
                padding: EdgeInsets.symmetric(vertical: 40.h),
                child: const Center(
                  child: CircularProgressIndicator(color: FinDT.brand),
                ),
              )
            else if (filteredAdvances.isEmpty)
              Container(
                width: double.infinity,
                padding: EdgeInsets.all(40.w),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16.r),
                  border: Border.all(color: FinDT.border),
                ),
                child: Column(
                  children: [
                    Container(
                      padding: EdgeInsets.all(16.w),
                      decoration: BoxDecoration(
                        color: FinDT.brandLight,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.payments_outlined,
                        size: 32.sp,
                        color: FinDT.brand,
                      ),
                    ),
                    SizedBox(height: 14.h),
                    Text(
                      allAdvances.isEmpty
                          ? 'No cash advances yet'
                          : 'No advances match your filter',
                      style: GoogleFonts.inter(
                        fontSize: 14.sp,
                        fontWeight: FontWeight.w700,
                        color: FinDT.textPrimary,
                      ),
                    ),
                    SizedBox(height: 4.h),
                    Text(
                      allAdvances.isEmpty
                          ? 'Click "Request Advance" to ask for a float for a staff member.'
                          : 'Try resetting your search or selecting a different status filter.',
                      style: GoogleFonts.inter(
                        fontSize: 12.sp,
                        color: FinDT.textSecondary,
                      ),
                    ),
                  ],
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: filteredAdvances.length,
                separatorBuilder: (_, __) => SizedBox(height: 10.h),
                itemBuilder: (context, i) {
                  final a = filteredAdvances[i];
                  return _buildAdvanceCard(context, a, fmt);
                },
              ),
          ],
        );
      },
    );
  }

  /// Sums [pick] per currency, e.g. "1,200.00 SAR · 50.00 BHD".
  String _sumByCurrency(
    Iterable<CashAdvanceEntity> advances,
    double Function(CashAdvanceEntity) pick,
    NumberFormat fmt,
  ) {
    final totals = <String, double>{};
    for (final a in advances) {
      totals[a.currency] = (totals[a.currency] ?? 0) + pick(a);
    }
    if (totals.isEmpty) return '${fmt.format(0)} SAR';
    return totals.entries
        .map((e) => '${fmt.format(e.value)} ${e.key}')
        .join(' · ');
  }

  Widget _buildDateRangeButton(BuildContext context) {
    final range = _issuedRange;
    final label = range == null
        ? 'Issue Date'
        : '${DateFormat('d MMM').format(range.start)} – '
            '${DateFormat('d MMM y').format(range.end)}';
    final color = range == null ? FinDT.textSecondary : FinDT.brand;

    return InkWell(
      onTap: () async {
        final now = DateTime.now();
        final picked = await showDateRangePicker(
          context: context,
          firstDate: DateTime(2024),
          lastDate: DateTime(now.year, now.month, now.day),
          initialDateRange: range,
          builder: (context, child) => Theme(
            data: Theme.of(context).copyWith(
              colorScheme: ColorScheme.light(primary: FinDT.brand),
            ),
            child: child!,
          ),
        );
        if (picked != null) setState(() => _issuedRange = picked);
      },
      borderRadius: BorderRadius.circular(10.r),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 11.h),
        decoration: BoxDecoration(
          color: range == null ? FinDT.bgPage : FinDT.brandLight,
          borderRadius: BorderRadius.circular(10.r),
          border: Border.all(
            color: range == null
                ? FinDT.border
                : FinDT.brand.withValues(alpha: 0.4),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.date_range_rounded, size: 16.sp, color: color),
            SizedBox(width: 6.w),
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 12.sp,
                fontWeight: range == null ? FontWeight.w500 : FontWeight.w600,
                color: color,
              ),
            ),
            if (range != null) ...[
              SizedBox(width: 6.w),
              InkWell(
                onTap: () => setState(() => _issuedRange = null),
                child: Icon(Icons.close, size: 14.sp, color: color),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Issued / settled / pending totals for the advances the filters show.
  Widget _buildFilteredSummary(
    List<CashAdvanceEntity> advances,
    NumberFormat fmt,
  ) {
    final pending = advances.where((a) => a.isOpen);

    Widget figure(String label, String value, {Color? color, bool bold = false}) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: GoogleFonts.inter(fontSize: 10.sp, color: FinDT.textMuted),
          ),
          SizedBox(height: 2.h),
          Text(
            value,
            style: GoogleFonts.inter(
              fontSize: bold ? 14.sp : 12.sp,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: color ?? FinDT.textPrimary,
            ),
          ),
        ],
      );
    }

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
      decoration: BoxDecoration(
        color: FinDT.warning.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: FinDT.warning.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _hasActiveFilters
                      ? 'Showing ${advances.length} filtered advance(s)'
                      : 'Showing all ${advances.length} advance(s)',
                  style: GoogleFonts.inter(
                    fontSize: 12.sp,
                    fontWeight: FontWeight.w700,
                    color: FinDT.textPrimary,
                  ),
                ),
                if (_employeeFilterName != null) ...[
                  SizedBox(height: 6.h),
                  InputChip(
                    label: Text(
                      _employeeFilterName!,
                      style: GoogleFonts.inter(
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w600,
                        color: FinDT.brand,
                      ),
                    ),
                    avatar: Icon(
                      Icons.person_outline,
                      size: 14.sp,
                      color: FinDT.brand,
                    ),
                    backgroundColor: FinDT.brandLight,
                    side: BorderSide(
                      color: FinDT.brand.withValues(alpha: 0.3),
                    ),
                    visualDensity: VisualDensity.compact,
                    onDeleted: () => setState(() {
                      _employeeFilterId = null;
                      _employeeFilterName = null;
                    }),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            flex: 3,
            child: figure(
              'Issued',
              _sumByCurrency(
                advances.where((a) => a.isIssued),
                (a) => a.amount,
                fmt,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: figure(
              'Settled',
              _sumByCurrency(advances, (a) => a.settledAmount, fmt),
              color: FinDT.success,
            ),
          ),
          Expanded(
            flex: 3,
            child: figure(
              'Pending (${pending.length} open)',
              _sumByCurrency(pending, (a) => a.outstanding, fmt),
              color: FinDT.warning,
              bold: true,
            ),
          ),
          if (_hasActiveFilters)
            TextButton.icon(
              onPressed: _clearFilters,
              icon: Icon(Icons.filter_alt_off_outlined, size: 15.sp),
              label: Text(
                'Clear filters',
                style: GoogleFonts.inter(
                  fontSize: 11.sp,
                  fontWeight: FontWeight.w600,
                ),
              ),
              style: TextButton.styleFrom(foregroundColor: FinDT.danger),
            ),
        ],
      ),
    );
  }

  /// Outstanding balance per employee across all open advances, largest
  /// first. Picking a row filters the list down to that employee.
  Future<void> _showPendingByEmployee(
    BuildContext context,
    List<CashAdvanceEntity> advances,
    NumberFormat fmt,
  ) async {
    final groups = <String, _EmployeePending>{};
    for (final a in advances) {
      if (!a.isOpen || a.outstanding <= 0) continue;
      final g = groups.putIfAbsent(
        '${a.employeeId}|${a.currency}',
        () => _EmployeePending(a.employeeId, a.employeeName, a.currency),
      );
      g.outstanding += a.outstanding;
      g.count++;
      if (g.oldest == null || a.issuedAt.isBefore(g.oldest!)) {
        g.oldest = a.issuedAt;
      }
    }
    final rows = groups.values.toList()
      ..sort((a, b) => b.outstanding.compareTo(a.outstanding));
    final grandTotal = <String, double>{};
    for (final r in rows) {
      grandTotal[r.currency] = (grandTotal[r.currency] ?? 0) + r.outstanding;
    }

    final picked = await showDialog<_EmployeePending>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: finDialogShape,
        title: finDialogTitle(
          'Pending Advances by Employee',
          icon: Icons.groups_outlined,
          iconColor: FinDT.warning,
        ),
        content: SizedBox(
          width: 480.w,
          child: rows.isEmpty
              ? Padding(
                  padding: EdgeInsets.symmetric(vertical: 24.h),
                  child: Text(
                    'No employee has an outstanding advance.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(
                      fontSize: 12.sp,
                      color: FinDT.textSecondary,
                    ),
                  ),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.all(12.w),
                      decoration: BoxDecoration(
                        color: FinDT.warning.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10.r),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Total pending · ${rows.length} employee(s)',
                            style: GoogleFonts.inter(
                              fontSize: 11.sp,
                              fontWeight: FontWeight.w600,
                              color: FinDT.textSecondary,
                            ),
                          ),
                          Text(
                            grandTotal.entries
                                .map((e) => '${fmt.format(e.value)} ${e.key}')
                                .join(' · '),
                            style: GoogleFonts.inter(
                              fontSize: 14.sp,
                              fontWeight: FontWeight.w800,
                              color: FinDT.warning,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: 10.h),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: 380.h),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: rows.length,
                        separatorBuilder: (_, __) =>
                            Divider(height: 1, color: FinDT.border),
                        itemBuilder: (_, i) {
                          final r = rows[i];
                          final days =
                              DateTime.now().difference(r.oldest!).inDays;
                          return ListTile(
                            dense: true,
                            onTap: () => Navigator.of(ctx).pop(r),
                            title: Text(
                              r.employeeName,
                              style: GoogleFonts.inter(
                                fontSize: 12.sp,
                                fontWeight: FontWeight.w700,
                                color: FinDT.textPrimary,
                              ),
                            ),
                            subtitle: Text(
                              '${r.count} open advance(s) · oldest '
                              '${DateFormat('d MMM y').format(r.oldest!)} '
                              '($days day${days == 1 ? '' : 's'})',
                              style: GoogleFonts.inter(
                                fontSize: 10.sp,
                                color: FinDT.textMuted,
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${fmt.format(r.outstanding)} ${r.currency}',
                                  style: GoogleFonts.inter(
                                    fontSize: 12.sp,
                                    fontWeight: FontWeight.w700,
                                    color: FinDT.warning,
                                  ),
                                ),
                                SizedBox(width: 4.w),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18.sp,
                                  color: FinDT.textMuted,
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
        ),
        actions: [finDialogCancelButton(ctx, label: 'Close')],
      ),
    );

    if (picked == null || !mounted) return;
    _searchCtrl.clear();
    setState(() {
      _employeeFilterId = picked.employeeId;
      _employeeFilterName = picked.employeeName;
      _selectedStatusFilter = 'ACTIVE';
    });
  }

  Widget _buildKpiCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: EdgeInsets.all(14.w),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: FinDT.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: GoogleFonts.inter(
                  fontSize: 11.sp,
                  fontWeight: FontWeight.w600,
                  color: FinDT.textSecondary,
                ),
              ),
              Container(
                padding: EdgeInsets.all(6.w),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8.r),
                ),
                child: Icon(icon, size: 16.sp, color: color),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: GoogleFonts.inter(
                  fontSize: 17.sp,
                  fontWeight: FontWeight.w800,
                  color: FinDT.textPrimary,
                  letterSpacing: -0.3,
                ),
              ),
              SizedBox(height: 2.h),
              Text(
                subtitle,
                style: GoogleFonts.inter(
                  fontSize: 10.sp,
                  fontWeight: FontWeight.w500,
                  color: FinDT.textMuted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatusPill({
    required String label,
    required int count,
    required String value,
    Color? color,
  }) {
    final isSelected = _selectedStatusFilter == value;
    final activeColor = color ?? FinDT.brand;

    return InkWell(
      onTap: () => setState(() => _selectedStatusFilter = value),
      borderRadius: BorderRadius.circular(8.r),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 6.h),
        decoration: BoxDecoration(
          color: isSelected
              ? activeColor.withValues(alpha: 0.12)
              : FinDT.bgPage,
          borderRadius: BorderRadius.circular(8.r),
          border: Border.all(
            color: isSelected
                ? activeColor.withValues(alpha: 0.5)
                : FinDT.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 11.sp,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? activeColor : FinDT.textSecondary,
              ),
            ),
            SizedBox(width: 6.w),
            Container(
              padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 1.h),
              decoration: BoxDecoration(
                color: isSelected ? activeColor : const Color(0xFFE5E7EB),
                borderRadius: BorderRadius.circular(10.r),
              ),
              child: Text(
                '$count',
                style: GoogleFonts.inter(
                  fontSize: 9.sp,
                  fontWeight: FontWeight.w700,
                  color: isSelected ? Colors.white : FinDT.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Colour of anything waiting on an approver.
  static const Color _approvalColor = Color(0xFF7C3AED);

  Widget _buildAdvanceCard(
    BuildContext context,
    CashAdvanceEntity advance,
    NumberFormat fmt,
  ) {
    final statusColor = _resolveStatusColor(advance.status);
    final isSettled = advance.status == CashAdvanceStatus.settled;
    final isWrittenOff = advance.status == CashAdvanceStatus.writtenOff;
    final closedEarly = advance.status == CashAdvanceStatus.rejected ||
        advance.status == CashAdvanceStatus.cancelled;
    final progress = advance.amount > 0
        ? (advance.settledAmount / advance.amount).clamp(0.0, 1.0)
        : 0.0;
    // Before the cash is handed over, the card shows when it was asked for.
    final shownDate =
        advance.isIssued ? advance.issuedAt : advance.requestedAt ?? advance.issuedAt;
    final byLine = advance.isIssued && advance.issuedBy.isNotEmpty
        ? '• Issued by ${advance.issuedBy}'
        : advance.requestedBy != null
            ? '• Requested by ${advance.requestedBy}'
            : '';
    final expiryDays = _policy.advanceApprovalExpiryDays;
    final expiresAt = advance.approvalExpiresAt(expiryDays);

    String? statusNote;
    Color statusNoteColor = FinDT.textSecondary;
    if (advance.isOpen) {
      statusNote = advance.settledAmount > 0
          ? 'Balance of ${fmt.format(advance.amount)} ${advance.currency} advance'
          : 'Balance outstanding';
    } else if (isSettled) {
      final via = _settledVia(advance);
      statusNote = via == null ? 'Fully Settled' : 'Settled · $via';
      statusNoteColor = FinDT.success;
    } else if (isWrittenOff) {
      statusNote = 'Written Off as Loss';
      statusNoteColor = FinDT.danger;
    } else if (advance.isAwaitingApproval) {
      statusNote = 'Requested · waiting for approval';
      statusNoteColor = _approvalColor;
    } else if (advance.isAwaitingIssue) {
      statusNote = expiryDays > 0 && expiresAt != null
          ? 'Approved · issue by ${DateFormat('d MMM').format(expiresAt)}'
          : 'Approved · waiting for the cashier';
      statusNoteColor = FinDT.brand;
    } else if (closedEarly) {
      statusNote = 'No money moved';
      statusNoteColor = FinDT.textMuted;
    }

    final actions = _actionsFor(context, advance);

    return Container(
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(
          color: advance.isAwaitingApproval
              ? _approvalColor.withValues(alpha: 0.35)
              : FinDT.border,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Staff Avatar Circle
              CircleAvatar(
                radius: 20.r,
                backgroundColor: FinDT.brand.withValues(alpha: 0.1),
                child: Text(
                  advance.employeeName.isNotEmpty
                      ? advance.employeeName.substring(0, 1).toUpperCase()
                      : 'E',
                  style: GoogleFonts.inter(
                    fontSize: 14.sp,
                    fontWeight: FontWeight.w700,
                    color: FinDT.brand,
                  ),
                ),
              ),
              SizedBox(width: 14.w),

              // Staff & Details
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            advance.employeeName,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 14.sp,
                              fontWeight: FontWeight.w700,
                              color: FinDT.textPrimary,
                            ),
                          ),
                        ),
                        SizedBox(width: 8.w),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 7.w,
                            vertical: 2.h,
                          ),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(6.r),
                          ),
                          child: Text(
                            advance.status.displayName,
                            style: GoogleFonts.inter(
                              fontSize: 10.sp,
                              fontWeight: FontWeight.w700,
                              color: statusColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 4.h),
                    Text(
                      advance.purpose,
                      style: GoogleFonts.inter(
                        fontSize: 12.sp,
                        color: FinDT.textSecondary,
                      ),
                    ),
                    SizedBox(height: 6.h),
                    Wrap(
                      spacing: 8.w,
                      runSpacing: 4.h,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 6.w,
                            vertical: 2.h,
                          ),
                          decoration: BoxDecoration(
                            color: FinDT.bgPage,
                            borderRadius: BorderRadius.circular(4.r),
                            border: Border.all(color: FinDT.border),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.account_balance_wallet_outlined,
                                size: 11.sp,
                                color: FinDT.brand,
                              ),
                              SizedBox(width: 4.w),
                              Text(
                                '${advance.fundAccountName ?? advance.fundAccountId}'
                                '${advance.paymentMethod == null ? '' : ' · ${PettyBucketSelector.labelFor(advance.paymentMethod!)}'}',
                                style: GoogleFonts.inter(
                                  fontSize: 10.sp,
                                  fontWeight: FontWeight.w600,
                                  color: FinDT.brand,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.calendar_today_outlined,
                              size: 12.sp,
                              color: FinDT.textMuted,
                            ),
                            SizedBox(width: 4.w),
                            Text(
                              DateFormat('dd MMM yyyy').format(shownDate),
                              style: GoogleFonts.inter(
                                fontSize: 11.sp,
                                color: FinDT.textMuted,
                              ),
                            ),
                          ],
                        ),
                        if (byLine.isNotEmpty)
                          Text(
                            byLine,
                            style: GoogleFonts.inter(
                              fontSize: 11.sp,
                              color: FinDT.textMuted,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),

              // Amount & Actions
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  // An open advance leads with what is still owed, so a
                  // partly settled one shows its balance, not the issue amount.
                  Text(
                    '${fmt.format(advance.isOpen ? advance.outstanding : advance.amount)} ${advance.currency}',
                    style: GoogleFonts.inter(
                      fontSize: 16.sp,
                      fontWeight: FontWeight.w800,
                      color: advance.isOpen
                          ? FinDT.warning
                          : closedEarly
                              ? FinDT.textMuted
                              : FinDT.textPrimary,
                      decoration:
                          closedEarly ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  SizedBox(height: 2.h),
                  if (statusNote != null)
                    Text(
                      statusNote,
                      style: GoogleFonts.inter(
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w600,
                        color: statusNoteColor,
                      ),
                    ),
                  if (actions.isNotEmpty) ...[
                    SizedBox(height: 8.h),
                    Wrap(
                      spacing: 6.w,
                      runSpacing: 6.h,
                      alignment: WrapAlignment.end,
                      children: actions,
                    ),
                  ],
                ],
              ),
            ],
          ),

          // Who asked, who approved, who handed it over.
          if (advance.requestedBy != null) ...[
            SizedBox(height: 10.h),
            _buildWorkflowTrail(advance),
          ],

          // Why a request ended without any money moving.
          if (advance.status == CashAdvanceStatus.rejected &&
              (advance.rejectionReason ?? '').isNotEmpty) ...[
            SizedBox(height: 10.h),
            _noteBox(
              'Rejected by ${advance.rejectedBy ?? 'approver'}: '
              '${advance.rejectionReason}',
              FinDT.danger,
              Icons.block_rounded,
            ),
          ],
          if (advance.status == CashAdvanceStatus.cancelled &&
              (advance.cancelReason ?? '').isNotEmpty) ...[
            SizedBox(height: 10.h),
            _noteBox(
              'Cancelled by ${advance.cancelledBy ?? 'unknown'}: '
              '${advance.cancelReason}',
              FinDT.textSecondary,
              Icons.cancel_outlined,
            ),
          ],

          if (advance.hasPendingWriteOff) ...[
            SizedBox(height: 10.h),
            _buildPendingWriteOff(context, advance),
          ],

          // How the settled part was paid back: directly or from salary.
          if (advance.settledAmount > 0) ...[
            SizedBox(height: 10.h),
            _buildSettlementBreakdown(advance, fmt),
          ],

          // Settlement Progress Bar
          if (advance.settledAmount > 0 && advance.isOpen) ...[
            SizedBox(height: 12.h),
            ClipRRect(
              borderRadius: BorderRadius.circular(4.r),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 5.h,
                backgroundColor: const Color(0xFFF3F4F6),
                valueColor: const AlwaysStoppedAnimation<Color>(FinDT.success),
              ),
            ),
            SizedBox(height: 4.h),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Settled: ${fmt.format(advance.settledAmount)} ${advance.currency} (${(progress * 100).toStringAsFixed(0)}%)',
                  style: GoogleFonts.inter(
                    fontSize: 10.sp,
                    color: FinDT.textSecondary,
                  ),
                ),
                Text(
                  'Balance: ${fmt.format(advance.outstanding)} ${advance.currency}',
                  style: GoogleFonts.inter(
                    fontSize: 10.sp,
                    fontWeight: FontWeight.w600,
                    color: FinDT.warning,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// The buttons an advance offers this user, by status and permission.
  List<Widget> _actionsFor(BuildContext context, CashAdvanceEntity a) {
    final user = _user;
    final isRequester =
        (a.requestedByUserId ?? '').isNotEmpty && a.requestedByUserId == user?.id;
    final buttons = <Widget>[];
    switch (a.status) {
      case CashAdvanceStatus.requested:
        if (_canApprove) {
          final blocker = FinancePermissionService.advanceApprovalBlocker(
            user: user,
            policy: _policy,
            advance: a,
          );
          buttons.add(_actionButton(
            'Approve',
            Icons.check_rounded,
            FinDT.success,
            filled: true,
            tooltip: blocker,
            onPressed:
                blocker == null ? () => _showApproveDialog(context, a) : null,
          ));
          buttons.add(_actionButton(
            'Reject',
            Icons.close_rounded,
            FinDT.danger,
            onPressed: () => _rejectAdvance(context, a),
          ));
        }
        if (_canManage || isRequester) {
          buttons.add(_actionButton(
            'Cancel',
            Icons.undo_rounded,
            FinDT.textSecondary,
            onPressed: () => _cancelAdvance(context, a),
          ));
        }
      case CashAdvanceStatus.approved:
        if (_canManage) {
          final forMe = !_isAdmin &&
              FinancePermissionService.isAdvanceRecipient(user, a);
          buttons.add(_actionButton(
            'Issue Cash',
            Icons.payments_outlined,
            FinDT.brand,
            filled: true,
            tooltip: forMe
                ? 'This advance is for you, so someone else must hand over the cash'
                : null,
            onPressed:
                forMe ? null : () => _showIssueApprovedDialog(context, a),
          ));
        }
        if (_canManage || isRequester) {
          buttons.add(_actionButton(
            'Cancel',
            Icons.undo_rounded,
            FinDT.textSecondary,
            onPressed: () => _cancelAdvance(context, a),
          ));
        }
      case CashAdvanceStatus.open:
      case CashAdvanceStatus.partiallySettled:
        buttons.add(_actionButton(
          'Settle',
          Icons.receipt_long_rounded,
          FinDT.brand,
          filled: true,
          onPressed: () => _showSettleDialog(context, a),
        ));
        if (_canManage && !a.hasPendingWriteOff) {
          buttons.add(_actionButton(
            'Write off',
            Icons.money_off_rounded,
            FinDT.danger,
            onPressed: () => _requestWriteOff(context, a),
          ));
        }
      case CashAdvanceStatus.rejected:
      case CashAdvanceStatus.cancelled:
      case CashAdvanceStatus.settled:
      case CashAdvanceStatus.writtenOff:
        break;
    }
    return buttons;
  }

  Widget _actionButton(
    String label,
    IconData icon,
    Color color, {
    bool filled = false,
    String? tooltip,
    VoidCallback? onPressed,
  }) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8.r),
    );
    final padding = EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h);
    final text = Text(
      label,
      style: GoogleFonts.inter(fontSize: 11.sp, fontWeight: FontWeight.w600),
    );
    final Widget button = filled
        ? ElevatedButton.icon(
            onPressed: onPressed,
            icon: Icon(icon, size: 13.sp),
            label: text,
            style: ElevatedButton.styleFrom(
              foregroundColor: Colors.white,
              backgroundColor: color,
              elevation: 0,
              padding: padding,
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: shape,
            ),
          )
        : OutlinedButton.icon(
            onPressed: onPressed,
            icon: Icon(icon, size: 13.sp),
            label: text,
            style: OutlinedButton.styleFrom(
              foregroundColor: color,
              side: BorderSide(color: color.withValues(alpha: 0.4)),
              padding: padding,
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: shape,
            ),
          );
    return tooltip == null ? button : Tooltip(message: tooltip, child: button);
  }

  Widget _noteBox(String text, Color color, IconData icon) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 8.h),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(8.r),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 14.sp, color: color),
          SizedBox(width: 8.w),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.inter(
                fontSize: 11.sp,
                color: FinDT.textPrimary,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// "Requested by A, 2 Dec → Approved by B, 3 Dec → Issued by C, 3 Dec".
  Widget _buildWorkflowTrail(CashAdvanceEntity a) {
    final df = DateFormat('d MMM, HH:mm');
    final steps = <(String, Color)>[
      if (a.requestedBy != null)
        (
          'Requested by ${a.requestedBy}'
              '${a.requestedAt == null ? '' : ', ${df.format(a.requestedAt!)}'}',
          FinDT.textSecondary,
        ),
      if (a.approvedBy != null)
        (
          'Approved by ${a.approvedBy}'
              '${a.approvedAt == null ? '' : ', ${df.format(a.approvedAt!)}'}',
          FinDT.success,
        ),
      if (a.rejectedBy != null)
        (
          'Rejected by ${a.rejectedBy}'
              '${a.rejectedAt == null ? '' : ', ${df.format(a.rejectedAt!)}'}',
          FinDT.danger,
        ),
      if (a.isIssued && a.issuedBy.isNotEmpty)
        ('Issued by ${a.issuedBy}, ${df.format(a.issuedAt)}', FinDT.brand),
      if (a.cancelledBy != null)
        (
          'Cancelled by ${a.cancelledBy}'
              '${a.cancelledAt == null ? '' : ', ${df.format(a.cancelledAt!)}'}',
          FinDT.textMuted,
        ),
    ];
    final children = <Widget>[];
    for (var i = 0; i < steps.length; i++) {
      if (i > 0) {
        children.add(Icon(
          Icons.arrow_forward_rounded,
          size: 12.sp,
          color: FinDT.textMuted,
        ));
      }
      children.add(Text(
        steps[i].$1,
        style: GoogleFonts.inter(
          fontSize: 10.sp,
          fontWeight: FontWeight.w600,
          color: steps[i].$2,
        ),
      ));
    }
    return Wrap(
      spacing: 6.w,
      runSpacing: 4.h,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: children,
    );
  }

  /// "Direct settlement", "Salary deduction" or "Direct + salary"; null when
  /// nothing about the method was recorded.
  static String? _settledVia(CashAdvanceEntity a) {
    final direct = a.settledDirect > 0;
    final salary = a.settledBySalary > 0;
    if (direct && salary) return 'Direct + salary';
    if (salary) return 'Salary deduction';
    if (direct) return 'Direct settlement';
    return null;
  }

  /// One line per settlement: cash handed back, receipts, or the salary it
  /// was withheld from.
  Widget _buildSettlementBreakdown(CashAdvanceEntity a, NumberFormat fmt) {
    final df = DateFormat('d MMM yyyy');
    String when(AdvanceSettlement s) =>
        ' · ${df.format(s.at)}${s.by.isEmpty ? '' : ', by ${s.by}'}';
    final lines = <(IconData, Color, String, String, double)>[
      for (final s in a.settlements)
        switch (s.method) {
          AdvanceSettlementMethod.cashReturned => (
              Icons.payments_outlined,
              FinDT.brand,
              'Direct settlement',
              '${s.accountName == null ? 'Cash returned' : 'Cash returned to ${s.accountName}'}${when(s)}',
              s.amount,
            ),
          AdvanceSettlementMethod.spent => (
              Icons.receipt_long_outlined,
              FinDT.brand,
              'Direct settlement',
              '${s.expenseRefs.isEmpty ? 'Spent, receipts submitted' : 'Spent, receipts ${s.expenseRefs.join(', ')}'}${when(s)}',
              s.amount,
            ),
          AdvanceSettlementMethod.salary => (
              Icons.badge_outlined,
              FinDT.success,
              'Salary deduction',
              '${s.isTripPayment ? 'Deducted from external staff payment' : 'Deducted from salary'}'
                  '${_periodLabel(s.salaryPeriod)}${when(s)}',
              s.amount,
            ),
        },
      if (a.unrecordedSettled > 0)
        (
          Icons.history_rounded,
          FinDT.textMuted,
          'Earlier settlement',
          'Method not recorded',
          a.unrecordedSettled,
        ),
    ];
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 8.h),
      decoration: BoxDecoration(
        color: FinDT.bgPage,
        borderRadius: BorderRadius.circular(8.r),
        border: Border.all(color: FinDT.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'HOW IT WAS SETTLED',
            style: GoogleFonts.inter(
              fontSize: 9.sp,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: FinDT.textMuted,
            ),
          ),
          for (final l in lines) ...[
            SizedBox(height: 6.h),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(l.$1, size: 14.sp, color: l.$2),
                SizedBox(width: 8.w),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${l.$3}  ',
                          style: GoogleFonts.inter(
                            fontSize: 11.sp,
                            fontWeight: FontWeight.w700,
                            color: l.$2,
                          ),
                        ),
                        TextSpan(
                          text: l.$4,
                          style: GoogleFonts.inter(
                            fontSize: 11.sp,
                            color: FinDT.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(width: 8.w),
                Text(
                  '${fmt.format(l.$5)} ${a.currency}',
                  style: GoogleFonts.inter(
                    fontSize: 11.sp,
                    fontWeight: FontWeight.w700,
                    color: FinDT.textPrimary,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// " for November 2026" from `2026-11`; empty when unknown.
  static String _periodLabel(String? period) {
    final parts = (period ?? '').split('-');
    final y = parts.isNotEmpty ? int.tryParse(parts[0]) : null;
    final m = parts.length > 1 ? int.tryParse(parts[1]) : null;
    if (y == null || m == null || m < 1 || m > 12) return '';
    return ' for ${DateFormat('MMMM y').format(DateTime(y, m))}';
  }

  /// A write-off someone asked for, waiting on an Admin.
  Widget _buildPendingWriteOff(BuildContext context, CashAdvanceEntity a) {
    final user = _user;
    final canDecide = FinancePermissionService.canApproveAdvanceWriteOff(
      user: user,
      advance: a,
    );
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(10.w),
      decoration: BoxDecoration(
        color: FinDT.danger.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(8.r),
        border: Border.all(color: FinDT.danger.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(Icons.hourglass_top_rounded, size: 15.sp, color: FinDT.danger),
          SizedBox(width: 8.w),
          Expanded(
            child: Text(
              'Write-off of ${_money(a.outstanding, a.currency)} waiting for '
              'an Admin · asked by ${a.writeOffRequestedBy ?? 'unknown'}: '
              '${a.writeOffReason ?? ''}',
              style: GoogleFonts.inter(
                fontSize: 11.sp,
                color: FinDT.textPrimary,
                height: 1.4,
              ),
            ),
          ),
          if (canDecide) ...[
            SizedBox(width: 8.w),
            _actionButton(
              'Approve write-off',
              Icons.check_rounded,
              FinDT.danger,
              filled: true,
              onPressed: () => _approveWriteOff(context, a),
            ),
            SizedBox(width: 6.w),
            _actionButton(
              'Reject',
              Icons.close_rounded,
              FinDT.textSecondary,
              onPressed: () => _rejectWriteOff(context, a),
            ),
          ],
        ],
      ),
    );
  }

  Color _resolveStatusColor(CashAdvanceStatus status) {
    switch (status) {
      case CashAdvanceStatus.requested:
        return _approvalColor;
      case CashAdvanceStatus.approved:
        return FinDT.brand;
      case CashAdvanceStatus.rejected:
        return FinDT.danger;
      case CashAdvanceStatus.cancelled:
        return FinDT.textSecondary;
      case CashAdvanceStatus.open:
        return FinDT.warning;
      case CashAdvanceStatus.partiallySettled:
        return const Color(0xFF0891B2);
      case CashAdvanceStatus.settled:
        return FinDT.success;
      case CashAdvanceStatus.writtenOff:
        return FinDT.danger;
    }
  }

  /// What the employee owes, will owe, and whether the limit allows it.
  Widget _owedPanel(AdvanceOwedCheck c, String currency) {
    final color = c.isBlocked
        ? FinDT.danger
        : c.isWarning
            ? FinDT.warning
            : FinDT.textSecondary;
    Widget line(String label, String value, {bool bold = false}) => Padding(
          padding: EdgeInsets.only(top: 3.h),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: GoogleFonts.inter(
                    fontSize: 11.sp,
                    color: FinDT.textSecondary,
                  ),
                ),
              ),
              Text(
                value,
                style: GoogleFonts.inter(
                  fontSize: 11.sp,
                  fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                  color: bold ? color : FinDT.textPrimary,
                ),
              ),
            ],
          ),
        );
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(10.w),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(8.r),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          line(
            'Owes now (${c.openCount} open advance${c.openCount == 1 ? '' : 's'})',
            _money(c.owedNow, currency),
          ),
          if (c.pending > 0)
            line('Other requests not issued yet', _money(c.pending, currency)),
          line('Will owe with this advance', _money(c.projected, currency),
              bold: true),
          if (c.isBlocked || c.isWarning) ...[
            SizedBox(height: 6.h),
            Text(
              c.isBlocked
                  ? 'Over the limit of ${_money(c.blockAbove, currency)}: this advance cannot go ahead.'
                  : 'Above ${_money(c.warnAbove, currency)}. Check before going ahead.',
              style: GoogleFonts.inter(
                fontSize: 11.sp,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ] else if (c.blockAbove > 0) ...[
            SizedBox(height: 4.h),
            Text(
              'Limit: ${_money(c.blockAbove, currency)}',
              style: GoogleFonts.inter(fontSize: 10.sp, color: FinDT.textMuted),
            ),
          ],
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value) => Padding(
        padding: EdgeInsets.only(bottom: 6.h),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 110.w,
              child: Text(
                label,
                style: GoogleFonts.inter(
                  fontSize: 11.sp,
                  color: FinDT.textMuted,
                ),
              ),
            ),
            Expanded(
              child: Text(
                value,
                style: GoogleFonts.inter(
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w600,
                  color: FinDT.textPrimary,
                ),
              ),
            ),
          ],
        ),
      );

  // ─── Request ─────────────────────────────────────────────────

  Future<void> _showRequestDialog(BuildContext context) async {
    final formKey = GlobalKey<FormState>();
    final amountCtrl = TextEditingController();
    final purposeCtrl = TextEditingController();
    String? accountId;
    EmployeeEntity? employee;
    // Narrows the recipient list to internal or external staff; null = all.
    String? employmentType;
    // Only accounts this user is assigned to (admins: every account).
    final accounts = context.visibleFundAccounts();
    // Inactive employees have left or are suspended, so they can't be given
    // company cash.
    final employees = context
        .read<EmployeeProvider>()
        .employees
        .where((e) => e.isActive)
        .toList();

    if (accounts.isEmpty) {
      _snack(
        'No active fund accounts available. Create or activate an account in the Accounts tab first.',
        error: true,
      );
      return;
    }

    if (employees.isEmpty) {
      _snack(
        'No active employees found. Add or reactivate an employee in the Employee module first.',
        error: true,
      );
      return;
    }

    accountId = accounts.first.id;
    bool isSaving = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setInnerState) {
          final selectedAccount = accounts.firstWhere(
            (a) => a.id == accountId,
            orElse: () => accounts.first,
          );
          final filteredEmployees = employmentType == null
              ? employees
              : employees
                  .where((e) => e.employmentType == employmentType)
                  .toList();
          final amount = double.tryParse(amountCtrl.text.trim()) ?? 0;
          final owed = employee == null
              ? null
              : _owedCheck(
                  employeeId: employee!.id,
                  amount: amount,
                  currency: selectedAccount.currency,
                );

          Widget employmentTypeChip(String? type, String label) {
            final isSelected = employmentType == type;
            final count = type == null
                ? employees.length
                : employees.where((e) => e.employmentType == type).length;
            return ChoiceChip(
              label: Text('$label ($count)'),
              selected: isSelected,
              onSelected: isSaving
                  ? null
                  : (_) => setInnerState(() {
                      employmentType = type;
                      // Drop a recipient the new filter hides.
                      if (employee != null &&
                          type != null &&
                          employee!.employmentType != type) {
                        employee = null;
                      }
                    }),
              labelStyle: GoogleFonts.inter(
                fontSize: 11.sp,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? Colors.white : FinDT.textSecondary,
              ),
              selectedColor: FinDT.brand,
              backgroundColor: Colors.white,
              side: BorderSide(
                color: isSelected ? FinDT.brand : FinDT.border,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20.r),
              ),
              showCheckmark: false,
              padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
            );
          }

          return AlertDialog(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            shape: finDialogShape,
            title: finDialogTitle(
              'Request Cash Advance',
              icon: Icons.payments_outlined,
            ),
            content: SizedBox(
              width: 420.w,
              child: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(height: 8.h),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Wrap(
                          spacing: 8.w,
                          runSpacing: 6.h,
                          children: [
                            employmentTypeChip(null, 'All'),
                            employmentTypeChip(
                              EmploymentType.internal,
                              'Internal',
                            ),
                            employmentTypeChip(
                              EmploymentType.external,
                              'External',
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: 10.h),
                      SearchableDropdown<EmployeeEntity>(
                        // The field keeps its own selection, so rebuild it
                        // when the filter changes to pick up a cleared value.
                        key: ValueKey(employmentType),
                        value: employee,
                        labelText: 'Employee Recipient',
                        searchHint: 'Search employee by name…',
                        decoration: finDialogInputDecoration(
                          label: 'Employee Recipient *',
                          hint: 'Select staff member',
                          prefixIcon: Icons.person_outline,
                        ),
                        style: GoogleFonts.inter(
                          fontSize: 12.sp,
                          color: FinDT.textPrimary,
                        ),
                        items: filteredEmployees,
                        itemToString: (e) => e.fullName,
                        enabled: !isSaving,
                        onChanged: (v) => setInnerState(() => employee = v),
                        validator: (v) => v == null ? 'Required' : null,
                      ),
                      SizedBox(height: 14.h),
                      TextFormField(
                        controller: amountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                            RegExp(r'^\d*\.?\d{0,2}'),
                          ),
                        ],
                        onChanged: (_) => setInnerState(() {}),
                        decoration: finDialogInputDecoration(
                          label: 'Advance Amount *',
                          hint: '0.00',
                          prefixIcon: Icons.payments_outlined,
                          suffixText: selectedAccount.currency,
                        ),
                        style: GoogleFonts.inter(
                          fontSize: 12.sp,
                          color: FinDT.textPrimary,
                        ),
                        validator: (v) {
                          final n = double.tryParse(v ?? '');
                          if (n == null || n <= 0) {
                            return 'Enter a valid positive amount';
                          }
                          if (owed != null && owed.isBlocked) {
                            return 'Over the limit for this employee';
                          }
                          return null;
                        },
                      ),
                      if (owed != null) ...[
                        SizedBox(height: 10.h),
                        _owedPanel(owed, selectedAccount.currency),
                      ],
                      SizedBox(height: 14.h),
                      TextFormField(
                        controller: purposeCtrl,
                        decoration: finDialogInputDecoration(
                          label: 'Purpose *',
                          hint: 'e.g. Fuel float, driver emergency trip expenses',
                          prefixIcon: Icons.description_outlined,
                        ),
                        style: GoogleFonts.inter(
                          fontSize: 12.sp,
                          color: FinDT.textPrimary,
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Purpose required'
                            : null,
                      ),
                      SizedBox(height: 14.h),
                      AppDropdownFormField<String>(
                        initialValue: accountId,
                        decoration: finDialogInputDecoration(
                          label: 'Pay From *',
                          hint: 'Select fund account',
                          prefixIcon: Icons.account_balance_wallet_outlined,
                        ),
                        style: GoogleFonts.inter(
                          fontSize: 12.sp,
                          color: FinDT.textPrimary,
                        ),
                        items: accounts
                            .map(
                              (a) => DropdownMenuItem(
                                value: a.id,
                                child: Text(
                                  '${a.name} (${a.currentBalance.toStringAsFixed(2)} ${a.currency})',
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: isSaving
                            ? null
                            : (v) => setInnerState(() => accountId = v),
                        validator: (v) => v == null ? 'Required' : null,
                      ),
                      SizedBox(height: 12.h),
                      _noteBox(
                        'Nothing leaves the account yet. Someone else approves '
                        'the request, then the cashier hands over the cash '
                        'from this account.',
                        FinDT.brand,
                        Icons.info_outline,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              finDialogCancelButton(
                ctx,
                onPressed: isSaving ? () {} : null,
              ),
              finDialogActionButton(
                onPressed: () async {
                  if (!formKey.currentState!.validate()) return;
                  final acc = accounts.firstWhere((a) => a.id == accountId);
                  final amount = double.parse(amountCtrl.text);
                  final now = DateTime.now();
                  final advance = CashAdvanceEntity(
                    id: const Uuid().v4(),
                    fundAccountId: acc.id,
                    fundAccountName: acc.name,
                    employeeId: employee!.id,
                    employeeName: employee!.fullName,
                    amount: amount,
                    amountMinor: (amount * 100).round(),
                    currency: acc.currency,
                    purpose: purposeCtrl.text.trim(),
                    status: CashAdvanceStatus.requested,
                    issuedBy: '',
                    issuedAt: now,
                    createdAt: now,
                    requestedBy: _actorName,
                    requestedByUserId: _actorId,
                    requestedAt: now,
                  );

                  final advProv = context.read<CashAdvanceProvider>();
                  setInnerState(() => isSaving = true);
                  try {
                    final isAdmin = _isAdmin;
                    final saved = await advProv.request(advance);
                    if (isAdmin) {
                      await advProv.approve(
                        advanceId: saved.id,
                        actorName: _actorName,
                        actorUserId: _actorId,
                        actorEmployeeId: _user?.employeeId,
                        actorIsAdmin: true,
                      );
                    }
                    if (ctx.mounted) finSafePop(ctx);
                    await _notify(
                      isAdmin ? 'Advance approved' : 'Advance requested',
                      '$_actorName ${isAdmin ? 'approved' : 'asked for'} '
                          '${_money(amount, acc.currency)} for '
                          '${advance.employeeName}: ${advance.purpose}',
                      advance.id,
                    );
                    _snack(
                      isAdmin
                          ? 'Approved: ${_money(amount, acc.currency)} for '
                              '${advance.employeeName}. Ready to issue.'
                          : 'Request sent for approval: '
                              '${_money(amount, acc.currency)} for '
                              '${advance.employeeName}',
                    );
                  } catch (e) {
                    if (ctx.mounted) setInnerState(() => isSaving = false);
                    _snack('Could not request advance: ${_errorText(e)}',
                        error: true);
                  }
                },
                label: _isAdmin ? 'Approve Advance' : 'Send for Approval',
                backgroundColor: FinDT.brand,
                isLoading: isSaving,
              ),
            ],
          );
        },
      ),
    );
  }

  // ─── Approve / reject / cancel ───────────────────────────────

  Future<void> _showApproveDialog(
    BuildContext context,
    CashAdvanceEntity a,
  ) async {
    final owed = _owedCheck(
      employeeId: a.employeeId,
      amount: a.amount,
      currency: a.currency,
      excludeId: a.id,
    );
    final employee = context
        .read<EmployeeProvider>()
        .employees
        .where((e) => e.id == a.employeeId)
        .firstOrNull;
    final structure = context
        .read<SalaryProvider>()
        .structures
        .where((s) => s.employeeId == a.employeeId)
        .firstOrNull;
    final kind = employee == null
        ? ''
        : employee.isExternal
            ? ' (External)'
            : ' (Internal)';
    var isSaving = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setInner) => AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: finDialogShape,
          title: finDialogTitle(
            'Approve Advance?',
            icon: Icons.verified_outlined,
            iconColor: FinDT.success,
          ),
          content: SizedBox(
            width: 440.w,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _summaryRow('Employee', '${a.employeeName}$kind'),
                  _summaryRow('Amount', _money(a.amount, a.currency)),
                  _summaryRow('Purpose', a.purpose),
                  _summaryRow(
                    'Requested by',
                    '${a.requestedBy ?? 'unknown'}'
                        '${a.requestedAt == null ? '' : ', ${DateFormat('d MMM y').format(a.requestedAt!)}'}',
                  ),
                  _summaryRow(
                    'Pay from',
                    a.fundAccountName ?? a.fundAccountId,
                  ),
                  _summaryRow(
                    'Monthly salary',
                    structure == null
                        ? 'No salary set up'
                        : _money(structure.grossSalary, a.currency),
                  ),
                  SizedBox(height: 6.h),
                  _owedPanel(owed, a.currency),
                  SizedBox(height: 10.h),
                  Text(
                    'No money moves yet. The cashier issues the cash after '
                    'approval${_policy.advanceApprovalExpiryDays > 0 ? ', within ${_policy.advanceApprovalExpiryDays} days' : ''}.',
                    style: GoogleFonts.inter(
                      fontSize: 11.sp,
                      color: FinDT.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            finDialogCancelButton(ctx, onPressed: isSaving ? () {} : null),
            finDialogActionButton(
              onPressed: owed.isBlocked
                  ? () => _snack('Over the limit: this advance cannot be approved',
                      error: true)
                  : () async {
                      setInner(() => isSaving = true);
                      try {
                        await context.read<CashAdvanceProvider>().approve(
                              advanceId: a.id,
                              actorName: _actorName,
                              actorUserId: _actorId,
                              actorEmployeeId: _user?.employeeId,
                              actorIsAdmin: _user?.isAdmin ?? false,
                            );
                        if (ctx.mounted) finSafePop(ctx);
                        await _notify(
                          'Advance approved',
                          '$_actorName approved ${_money(a.amount, a.currency)} '
                              'for ${a.employeeName}. Waiting for the cashier.',
                          a.id,
                        );
                        _snack('Approved. The cashier can now issue the cash.');
                      } catch (e) {
                        if (ctx.mounted) setInner(() => isSaving = false);
                        _snack('Could not approve: ${_errorText(e)}',
                            error: true);
                      }
                    },
              label: 'Approve',
              backgroundColor: owed.isBlocked ? FinDT.textMuted : FinDT.success,
              isLoading: isSaving,
            ),
          ],
        ),
      ),
    );
  }

  /// Asks for a reason. Null when the user backs out.
  Future<String?> _askReason({
    required String title,
    required String message,
    required String label,
    required String hint,
    required String confirmLabel,
    required Color color,
    required IconData icon,
  }) async {
    final ctrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: finDialogShape,
        title: finDialogTitle(title, icon: icon, iconColor: color),
        content: SizedBox(
          width: 420.w,
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message,
                  style: GoogleFonts.inter(
                    fontSize: 12.sp,
                    color: FinDT.textSecondary,
                    height: 1.5,
                  ),
                ),
                SizedBox(height: 12.h),
                TextFormField(
                  controller: ctrl,
                  autofocus: true,
                  maxLines: 2,
                  decoration: finDialogInputDecoration(
                    label: label,
                    hint: hint,
                    prefixIcon: Icons.edit_note_rounded,
                  ),
                  style: GoogleFonts.inter(
                    fontSize: 12.sp,
                    color: FinDT.textPrimary,
                  ),
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'A reason is required' : null,
                ),
              ],
            ),
          ),
        ),
        actions: [
          finDialogCancelButton(ctx),
          finDialogActionButton(
            onPressed: () {
              if (formKey.currentState!.validate()) finSafePop(ctx, true);
            },
            label: confirmLabel,
            backgroundColor: color,
          ),
        ],
      ),
    );
    final reason = ctrl.text.trim();
    ctrl.dispose();
    return ok == true && reason.isNotEmpty ? reason : null;
  }

  Future<void> _rejectAdvance(BuildContext context, CashAdvanceEntity a) async {
    final reason = await _askReason(
      title: 'Reject Advance Request?',
      message:
          '${_money(a.amount, a.currency)} for ${a.employeeName}. The requester '
          'sees your reason. No money moves.',
      label: 'Reason for rejecting *',
      hint: 'e.g. Already owes too much, not an approved purpose',
      confirmLabel: 'Reject',
      color: FinDT.danger,
      icon: Icons.block_rounded,
    );
    if (reason == null || !context.mounted) return;
    try {
      await context.read<CashAdvanceProvider>().reject(
            advanceId: a.id,
            reason: reason,
            actorName: _actorName,
            actorUserId: _actorId,
          );
      await _notify(
        'Advance rejected',
        '$_actorName rejected ${_money(a.amount, a.currency)} for '
            '${a.employeeName}: $reason',
        a.id,
      );
      _snack('Request rejected');
    } catch (e) {
      _snack('Could not reject: ${_errorText(e)}', error: true);
    }
  }

  Future<void> _cancelAdvance(BuildContext context, CashAdvanceEntity a) async {
    final reason = await _askReason(
      title: 'Cancel This Advance?',
      message: a.isAwaitingIssue
          ? 'The approval for ${_money(a.amount, a.currency)} to '
              '${a.employeeName} will be withdrawn. No money has moved.'
          : 'The request for ${_money(a.amount, a.currency)} to '
              '${a.employeeName} will be withdrawn. No money has moved.',
      label: 'Reason for cancelling *',
      hint: 'e.g. No longer needed, wrong amount',
      confirmLabel: 'Cancel Advance',
      color: FinDT.textSecondary,
      icon: Icons.undo_rounded,
    );
    if (reason == null || !context.mounted) return;
    try {
      await context.read<CashAdvanceProvider>().cancel(
            advanceId: a.id,
            reason: reason,
            actorName: _actorName,
            actorUserId: _actorId,
          );
      await _notify(
        'Advance cancelled',
        '$_actorName cancelled ${_money(a.amount, a.currency)} for '
            '${a.employeeName}: $reason',
        a.id,
      );
      _snack('Advance cancelled');
    } catch (e) {
      _snack('Could not cancel: ${_errorText(e)}', error: true);
    }
  }

  // ─── Issue (the cashier hands over the cash) ─────────────────

  Future<void> _showIssueApprovedDialog(
    BuildContext context,
    CashAdvanceEntity a,
  ) async {
    // The account was chosen when the advance was requested and approved
    // with it, so the cashier pays from that account and cannot switch.
    final accountName = a.fundAccountName ?? a.fundAccountId;
    final matches = context
        .visibleFundAccounts()
        .where((acc) => acc.id == a.fundAccountId);
    if (matches.isEmpty) {
      _snack(
        'This advance is paid from $accountName, which is closed or not '
        'assigned to you. Someone assigned to it must issue it.',
        error: true,
      );
      return;
    }
    final FundAccountEntity account = matches.first;
    if (account.currency != a.currency) {
      _snack(
        '${account.name} holds ${account.currency}, but the advance is in '
        '${a.currency}.',
        error: true,
      );
      return;
    }
    var paymentMethod = 'cash';
    final today = DateUtils.dateOnly(DateTime.now());
    final earliest = DateUtils.dateOnly(a.approvedAt ?? today);
    var issueDate = today;
    var isSaving = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setInner) {
          final isPetty = account.isPettyCash;
          final available = isPetty
              ? PettyBucketSelector.availableFor(account, paymentMethod)
              : account.currentBalance;
          final short = a.amount > available + 1e-9;

          return AlertDialog(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            shape: finDialogShape,
            title: finDialogTitle(
              'Issue Cash Advance',
              icon: Icons.payments_outlined,
            ),
            content: SizedBox(
              width: 440.w,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _summaryRow('Employee', a.employeeName),
                    _summaryRow('Amount', _money(a.amount, a.currency)),
                    _summaryRow('Purpose', a.purpose),
                    _summaryRow(
                      'Approved by',
                      '${a.approvedBy ?? 'unknown'}'
                          '${a.approvedAt == null ? '' : ', ${DateFormat('d MMM y').format(a.approvedAt!)}'}',
                    ),
                    _summaryRow(
                      'Pay From',
                      '${account.name} '
                          '(${_money(account.currentBalance, account.currency)})',
                    ),
                    if (isPetty) ...[
                      SizedBox(height: 12.h),
                      PettyBucketSelector(
                        account: account,
                        selected: paymentMethod,
                        enabled: !isSaving,
                        onChanged: (m) => setInner(() => paymentMethod = m),
                      ),
                    ],
                    SizedBox(height: 14.h),
                    InkWell(
                      onTap: isSaving || !earliest.isBefore(today)
                          ? null
                          : () async {
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate: issueDate,
                                firstDate: earliest,
                                lastDate: today,
                                builder: (context, child) => Theme(
                                  data: Theme.of(context).copyWith(
                                    colorScheme: ColorScheme.light(
                                      primary: FinDT.brand,
                                    ),
                                  ),
                                  child: child!,
                                ),
                              );
                              if (picked != null) {
                                setInner(() => issueDate = picked);
                              }
                            },
                      borderRadius: BorderRadius.circular(10.r),
                      child: InputDecorator(
                        decoration: finDialogInputDecoration(
                          label: 'Handed Over On *',
                          hint: 'Select date',
                          prefixIcon: Icons.calendar_today_rounded,
                        ),
                        child: Text(
                          DateFormat('dd MMM yyyy').format(issueDate),
                          style: GoogleFonts.inter(
                            fontSize: 12.sp,
                            color: FinDT.textPrimary,
                          ),
                        ),
                      ),
                    ),
                    if (short) ...[
                      SizedBox(height: 10.h),
                      _noteBox(
                        'Not enough in '
                        '${isPetty ? PettyBucketSelector.labelFor(paymentMethod) : account.name}: '
                        '${_money(available, account.currency)} available. '
                        'Top up ${account.name}, or cancel this advance and '
                        'request it again from another account.',
                        FinDT.danger,
                        Icons.error_outline,
                      ),
                    ],
                    if (isPetty) ...[
                      SizedBox(height: 10.h),
                      _noteBox(
                        'Petty cash rules apply: a session must be open for '
                        'this account, and the date cannot be before that '
                        'session\'s date.',
                        FinDT.brand,
                        Icons.info_outline,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              finDialogCancelButton(ctx, onPressed: isSaving ? () {} : null),
              finDialogActionButton(
                onPressed: short
                    ? () => _snack('Not enough balance to issue this advance',
                        error: true)
                    : () async {
                        final now = DateTime.now();
                        // Keep the time of day so same-day advances still
                        // sort in the order they were handed over.
                        final issuedAt = DateUtils.isSameDay(issueDate, now)
                            ? now
                            : DateTime(issueDate.year, issueDate.month,
                                issueDate.day, now.hour, now.minute, now.second);
                        final advProv = context.read<CashAdvanceProvider>();
                        final fundProv = context.read<FundAccountProvider>();
                        setInner(() => isSaving = true);
                        try {
                          await advProv.issueApproved(
                            advanceId: a.id,
                            fundAccountId: account.id,
                            paymentMethod: isPetty ? paymentMethod : null,
                            issuedAt: issuedAt,
                            actorName: _actorName,
                            actorUserId: _actorId,
                            // Admins may hand an advance to themselves.
                            actorEmployeeId:
                                _isAdmin ? null : _user?.employeeId,
                          );
                          await fundProv.fetchAllAccounts();
                          if (ctx.mounted) finSafePop(ctx);
                          await _notify(
                            'Advance issued',
                            '$_actorName handed ${_money(a.amount, a.currency)} '
                                'to ${a.employeeName} from ${account.name}',
                            a.id,
                          );
                          _snack(
                            'Issued ${_money(a.amount, a.currency)} to ${a.employeeName}',
                          );
                        } catch (e) {
                          if (ctx.mounted) setInner(() => isSaving = false);
                          // An expired approval was just closed: show it.
                          await advProv.load();
                          _snack('Could not issue: ${_errorText(e)}',
                              error: true);
                        }
                      },
                label: 'Hand Over Cash',
                backgroundColor: short ? FinDT.textMuted : FinDT.brand,
                isLoading: isSaving,
              ),
            ],
          );
        },
      ),
    );
  }

  // ─── Write-off: asked for by the cashier, approved by an Admin ─

  Future<void> _requestWriteOff(
    BuildContext context,
    CashAdvanceEntity a,
  ) async {
    final isAdmin = _isAdmin;
    final reason = await _askReason(
      title: isAdmin ? 'Write Off Advance?' : 'Ask to Write Off?',
      message: isAdmin
          ? 'The remaining ${_money(a.outstanding, a.currency)} for '
              '${a.employeeName} will be recorded as a loss and the advance '
              'closed. Cash does NOT return to the fund account.'
          : 'The remaining ${_money(a.outstanding, a.currency)} for '
              '${a.employeeName} would be recorded as a loss. An Admin must '
              'approve it; until then the advance stays open.',
      label: 'Reason for writing off *',
      hint: 'e.g. Employee left company, unrecoverable discrepancy',
      confirmLabel: isAdmin ? 'Write Off as Loss' : 'Send to Admin',
      color: FinDT.danger,
      icon: Icons.warning_amber_rounded,
    );
    if (reason == null || !context.mounted) return;
    try {
      final advProv = context.read<CashAdvanceProvider>();
      await advProv.requestWriteOff(
        advanceId: a.id,
        reason: reason,
        actorName: _actorName,
        actorUserId: _actorId,
      );
      if (isAdmin) {
        await advProv.approveWriteOff(
          advanceId: a.id,
          actorName: _actorName,
          actorUserId: _actorId,
        );
        if (!context.mounted) return;
        context.read<FinanceProvider>().fetchAllExpenses();
        await _notify(
          'Advance written off',
          '$_actorName wrote off ${_money(a.outstanding, a.currency)} '
              'for ${a.employeeName}: $reason',
          a.id,
        );
        _snack('Advance written off');
        return;
      }
      await _notify(
        'Write-off requested',
        '$_actorName asked to write off ${_money(a.outstanding, a.currency)} '
            'for ${a.employeeName}: $reason',
        a.id,
      );
      _snack('Write-off sent to an Admin for approval');
    } catch (e) {
      _snack('Could not request write-off: ${_errorText(e)}', error: true);
    }
  }

  Future<void> _approveWriteOff(
    BuildContext context,
    CashAdvanceEntity a,
  ) async {
    final confirm = await showFinConfirmationDialog(
      context: context,
      title: 'Approve Write-off?',
      message:
          'Write off the remaining ${_money(a.outstanding, a.currency)} for '
          '${a.employeeName} as an unrecoverable loss. Asked by '
          '${a.writeOffRequestedBy ?? 'unknown'}: ${a.writeOffReason ?? ''}',
      highlightNote:
          'Cash does NOT return to the fund account. The amount is recorded as an "Advance Write-off" expense and the advance is permanently closed.',
      confirmLabel: 'Write Off as Loss',
      confirmColor: FinDT.danger,
      icon: Icons.warning_amber_rounded,
      iconColor: FinDT.danger,
    );
    if (confirm != true || !context.mounted) return;
    try {
      await context.read<CashAdvanceProvider>().approveWriteOff(
            advanceId: a.id,
            actorName: _actorName,
            actorUserId: _actorId,
          );
      if (!context.mounted) return;
      context.read<FinanceProvider>().fetchAllExpenses();
      await _notify(
        'Advance written off',
        '$_actorName approved writing off ${_money(a.outstanding, a.currency)} '
            'for ${a.employeeName}',
        a.id,
      );
      _snack('Advance written off');
    } catch (e) {
      _snack('Could not write off: ${_errorText(e)}', error: true);
    }
  }

  Future<void> _rejectWriteOff(
    BuildContext context,
    CashAdvanceEntity a,
  ) async {
    final reason = await _askReason(
      title: 'Reject Write-off?',
      message:
          'The advance stays open and ${a.employeeName} still owes '
          '${_money(a.outstanding, a.currency)}.',
      label: 'Reason for rejecting *',
      hint: 'e.g. Recover it from salary instead',
      confirmLabel: 'Reject Write-off',
      color: FinDT.textSecondary,
      icon: Icons.block_rounded,
    );
    if (reason == null || !context.mounted) return;
    try {
      await context.read<CashAdvanceProvider>().rejectWriteOff(
            advanceId: a.id,
            reason: reason,
            actorName: _actorName,
            actorUserId: _actorId,
          );
      await _notify(
        'Write-off rejected',
        '$_actorName rejected writing off the advance for ${a.employeeName}: '
            '$reason',
        a.id,
      );
      _snack('Write-off rejected; the advance stays open');
    } catch (e) {
      _snack('Could not reject write-off: ${_errorText(e)}', error: true);
    }
  }

  Future<void> _showSettleDialog(
    BuildContext context,
    CashAdvanceEntity advance,
  ) =>
      showSettleAdvanceDialog(context, advance);
}

/// One employee's open advances in one currency, for "Pending by Employee".
class _EmployeePending {
  final String employeeId;
  final String employeeName;
  final String currency;
  double outstanding = 0;
  int count = 0;
  DateTime? oldest;

  _EmployeePending(this.employeeId, this.employeeName, this.currency);
}
