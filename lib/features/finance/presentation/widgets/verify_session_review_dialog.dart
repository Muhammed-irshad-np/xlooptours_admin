import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../domain/entities/fund_transaction_entity.dart';
import '../../domain/entities/petty_cash_session_entity.dart';
import '../../domain/entities/session_expense_item.dart';
import '../pages/finance_dashboard_page.dart';
import 'expense_review_dialog.dart';
import 'finance_dialog_helpers.dart';

/// What the verifier chose on the review screen.
enum VerifyReviewOutcome {
  /// The day was verified and locked from this screen.
  verified,

  /// The counted closing differs; the caller continues to the resolution flow.
  resolveDiscrepancy,
}

/// Review screen behind "Verify & Lock Day": every expense of the session
/// with totals, shown whether the day balanced or not, so the verifier sees
/// what they are locking.
///
/// A balanced day is verified from here through [onVerify]. With a
/// discrepancy the screen returns [VerifyReviewOutcome.resolveDiscrepancy]
/// and the caller opens the resolution dialog.
Future<VerifyReviewOutcome?> showVerifySessionReviewDialog({
  required BuildContext context,
  required PettyCashSessionEntity session,
  required String accountName,
  required Future<List<SessionExpenseItem>> items,
  required Future<void> Function() onVerify,
}) {
  return showDialog<VerifyReviewOutcome>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _VerifySessionReviewDialog(
      session: session,
      accountName: accountName,
      items: items,
      onVerify: onVerify,
    ),
  );
}

class _VerifySessionReviewDialog extends StatefulWidget {
  final PettyCashSessionEntity session;
  final String accountName;
  final Future<List<SessionExpenseItem>> items;
  final Future<void> Function() onVerify;

  const _VerifySessionReviewDialog({
    required this.session,
    required this.accountName,
    required this.items,
    required this.onVerify,
  });

  @override
  State<_VerifySessionReviewDialog> createState() =>
      _VerifySessionReviewDialogState();
}

class _VerifySessionReviewDialogState
    extends State<_VerifySessionReviewDialog> {
  static final _fmt = NumberFormat('#,##0.00', 'en_US');
  bool _busy = false;

  PettyCashSessionEntity get _s => widget.session;
  double get _discrepancy => _s.discrepancy ?? 0.0;
  bool get _isBalanced => _discrepancy.abs() < 0.01;

  Future<void> _verify() async {
    setState(() => _busy = true);
    try {
      await widget.onVerify();
      if (mounted) Navigator.pop(context, VerifyReviewOutcome.verified);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: FinDT.danger),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final width = (size.width * 0.78).clamp(440.0, 920.0);
    final height = (size.height * 0.85).clamp(480.0, 780.0);

    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: finDialogShape,
      insetPadding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 20.h),
      child: SizedBox(
        width: width,
        height: height,
        child: Column(
          children: [
            _buildHeader(),
            _buildFigures(),
            Divider(height: 1, color: FinDT.borderLight),
            Expanded(
              child: FutureBuilder<List<SessionExpenseItem>>(
                future: widget.items,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snap.hasError) {
                    return _centerNote(
                      'Could not load the expenses: ${snap.error}',
                      FinDT.danger,
                    );
                  }
                  return _buildList(snap.data ?? const []);
                },
              ),
            ),
            Divider(height: 1, color: FinDT.borderLight),
            _buildFooter(),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final color = _isBalanced ? FinDT.success : const Color(0xFFD97706);
    return Padding(
      padding: EdgeInsets.fromLTRB(20.w, 16.h, 12.w, 12.h),
      child: Row(
        children: [
          Container(
            padding: EdgeInsets.all(10.w),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10.r),
            ),
            child: Icon(
              _isBalanced ? Icons.verified_user_outlined : Icons.gavel_rounded,
              color: color,
              size: 22.sp,
            ),
          ),
          SizedBox(width: 14.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Verify & Lock Day',
                  style: GoogleFonts.inter(
                    fontSize: 16.sp,
                    fontWeight: FontWeight.w700,
                    color: FinDT.textPrimary,
                  ),
                ),
                SizedBox(height: 2.h),
                Text(
                  '${DateFormat('EEEE, dd MMMM yyyy').format(_s.date)} • '
                  '${widget.accountName}'
                  '${_s.closedBy != null ? ' • Closed by ${_s.closedBy}' : ''}',
                  style: GoogleFonts.inter(
                    fontSize: 12.sp,
                    color: FinDT.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Close',
            onPressed: _busy ? null : () => Navigator.pop(context),
            icon: Icon(Icons.close_rounded, size: 20.sp),
          ),
        ],
      ),
    );
  }

  /// Opening → in → out → expected vs counted, so the list below can be
  /// checked against the closing figure.
  Widget _buildFigures() {
    final diffColor = _isBalanced ? FinDT.success : FinDT.danger;
    final diffText = _isBalanced
        ? 'Balanced'
        : '${_discrepancy > 0 ? '+' : '−'}'
              '${_fmt.format(_discrepancy.abs())}';
    final tiles = [
      _figure('OPENING', _fmt.format(_s.openingBalance), FinDT.textPrimary),
      _figure('MONEY IN', _fmt.format(_s.deposits), FinDT.success),
      _figure('EXPENSES', _fmt.format(_s.totalExpenses), FinDT.danger),
      _figure(
        'EXPECTED',
        _fmt.format(_s.expectedClosingBalance),
        FinDT.textPrimary,
      ),
      _figure('COUNTED', _fmt.format(_s.closingBalance), FinDT.brand),
      _figure('DIFFERENCE', diffText, diffColor),
    ];
    return Container(
      width: double.infinity,
      color: FinDT.bgPage,
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
      child: Wrap(spacing: 8.w, runSpacing: 8.h, children: tiles),
    );
  }

  Widget _figure(String label, String value, Color color) {
    return Container(
      constraints: BoxConstraints(minWidth: 120.w),
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8.r),
        border: Border.all(color: FinDT.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 9.5.sp,
              fontWeight: FontWeight.w700,
              color: FinDT.textMuted,
              letterSpacing: 0.4,
            ),
          ),
          SizedBox(height: 2.h),
          Text(
            value,
            style: GoogleFonts.inter(
              fontSize: 13.sp,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(List<SessionExpenseItem> items) {
    if (items.isEmpty) {
      return _centerNote(
        'No expenses were paid from this drawer during the session.',
        FinDT.textSecondary,
      );
    }
    final sorted = [...items]..sort((a, b) => a.date.compareTo(b.date));
    double cash = 0, stc = 0;
    for (final it in sorted) {
      if (it.bucket == FundBucket.stcPay) {
        stc += it.amount;
      } else {
        cash += it.amount;
      }
    }

    return Column(
      children: [
        _row(
          header: true,
          ref: 'REFERENCE',
          what: 'CATEGORY • TYPE',
          who: 'PAID BY / FOR',
          from: 'FROM',
          amount: 'AMOUNT (SAR)',
        ),
        Divider(height: 1, color: FinDT.borderLight),
        Expanded(
          child: ListView.separated(
            itemCount: sorted.length,
            separatorBuilder: (_, __) =>
                Divider(height: 1, color: FinDT.borderLight),
            itemBuilder: (_, i) => _itemRow(sorted[i]),
          ),
        ),
        Divider(height: 1, color: FinDT.border),
        Container(
          color: FinDT.bgPage,
          padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 10.h),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${sorted.length} expense${sorted.length == 1 ? '' : 's'}'
                  '  •  Cash ${_fmt.format(cash)}'
                  '  •  STC Pay ${_fmt.format(stc)}',
                  style: GoogleFonts.inter(
                    fontSize: 11.sp,
                    color: FinDT.textSecondary,
                  ),
                ),
              ),
              Text(
                'Total ${_fmt.format(cash + stc)} SAR',
                style: GoogleFonts.inter(
                  fontSize: 13.sp,
                  fontWeight: FontWeight.w700,
                  color: FinDT.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _itemRow(SessionExpenseItem it) {
    final status = it.status.trim();
    final unusual =
        status.isNotEmpty &&
        !const {'paid', 'approved', 'posted'}.contains(status.toLowerCase());
    final what = [
      it.category,
      it.expenseType,
    ].where((s) => s.trim().isNotEmpty).join(' • ');
    final who = (it.employeeName ?? '').trim().isNotEmpty
        ? '${it.performedBy} → ${it.employeeName}'
        : it.performedBy;
    return _row(
      ref: it.referenceNumber,
      refSub: DateFormat('h:mm a').format(it.date),
      what: what.isEmpty ? it.title : what,
      whatSub: what.isEmpty ? null : it.title,
      who: who,
      from: it.bucket == FundBucket.stcPay ? 'STC Pay' : 'Cash',
      amount: _fmt.format(it.amount),
      status: unusual ? status : null,
      receipt: _receiptButton(it),
    );
  }

  Widget? _receiptButton(SessionExpenseItem it) {
    final expense = it.originalExpense;
    if (expense == null && it.receiptUrls.isEmpty) return null;
    return IconButton(
      tooltip: expense != null ? 'Open expense & receipt' : 'View receipt',
      visualDensity: VisualDensity.compact,
      onPressed: () {
        if (expense != null) {
          showExpenseReviewDialog(
            context: context,
            expense: expense,
            accountName: widget.accountName,
            readOnly: true,
          );
        } else {
          launchUrl(
            Uri.parse(it.receiptUrls.first),
            mode: LaunchMode.externalApplication,
          );
        }
      },
      icon: Icon(
        it.receiptUrls.isEmpty
            ? Icons.open_in_new_rounded
            : Icons.receipt_long_outlined,
        size: 16.sp,
        color: FinDT.brand,
      ),
    );
  }

  Widget _row({
    bool header = false,
    required String ref,
    String? refSub,
    required String what,
    String? whatSub,
    required String who,
    required String from,
    required String amount,
    String? status,
    Widget? receipt,
  }) {
    TextStyle main([Color? c]) => GoogleFonts.inter(
      fontSize: header ? 9.5.sp : 12.sp,
      fontWeight: header ? FontWeight.w700 : FontWeight.w600,
      color: c ?? (header ? FinDT.textMuted : FinDT.textPrimary),
      letterSpacing: header ? 0.4 : null,
    );
    final sub = GoogleFonts.inter(fontSize: 10.sp, color: FinDT.textMuted);
    Widget cell(String text, String? subText, {TextAlign? align}) => Column(
      crossAxisAlignment: align == TextAlign.right
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          text,
          style: main(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: align,
        ),
        if (subText != null && subText.isNotEmpty)
          Text(
            subText,
            style: sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: align,
          ),
      ],
    );

    return Container(
      color: header ? FinDT.bgPage : null,
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
      child: Row(
        children: [
          Expanded(flex: 3, child: cell(ref, refSub)),
          Expanded(flex: 5, child: cell(what, whatSub)),
          Expanded(flex: 4, child: cell(who, null)),
          Expanded(flex: 2, child: cell(from, null)),
          Expanded(
            flex: 3,
            child: cell(amount, status, align: TextAlign.right),
          ),
          SizedBox(width: 40.w, child: receipt),
        ],
      ),
    );
  }

  Widget _centerNote(String text, Color color) => Center(
    child: Padding(
      padding: EdgeInsets.all(24.w),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: GoogleFonts.inter(fontSize: 12.sp, color: color),
      ),
    ),
  );

  Widget _buildFooter() {
    final splitNote =
        _s.varianceCorrected &&
            (_s.cashDiscrepancy.abs() >= 0.005 ||
                _s.stcPayDiscrepancy.abs() >= 0.005)
        ? ' The total matched; Cash and STC Pay were re-split to the count '
              '(Cash ${_s.cashDiscrepancy >= 0 ? '+' : ''}${_s.cashDiscrepancy.toStringAsFixed(2)}, '
              'STC Pay ${_s.stcPayDiscrepancy >= 0 ? '+' : ''}${_s.stcPayDiscrepancy.toStringAsFixed(2)}).'
        : '';
    final note = _isBalanced
        ? 'Verifying LOCKS the day — no further deposits, withdrawals or '
              'expense payments can be posted to this fund for this date.'
              '$splitNote'
        : 'The counted closing differs from the expected balance. '
              'Resolve the difference next; the day is locked once it is settled.';

    return Padding(
      padding: EdgeInsets.fromLTRB(16.w, 10.h, 16.w, 12.h),
      child: Row(
        children: [
          Icon(
            _isBalanced ? Icons.lock_outline_rounded : Icons.info_outline,
            size: 15.sp,
            color: FinDT.textSecondary,
          ),
          SizedBox(width: 8.w),
          Expanded(
            child: Text(
              note,
              style: GoogleFonts.inter(
                fontSize: 11.sp,
                color: FinDT.textSecondary,
                height: 1.35,
              ),
            ),
          ),
          SizedBox(width: 12.w),
          finDialogCancelButton(
            context,
            onPressed: _busy ? () {} : () => Navigator.pop(context),
          ),
          SizedBox(width: 8.w),
          if (_isBalanced)
            finDialogActionButton(
              onPressed: _verify,
              label: 'Verify & Lock',
              backgroundColor: FinDT.success,
              icon: Icons.verified_user_outlined,
              isLoading: _busy,
            )
          else
            finDialogActionButton(
              onPressed: () => Navigator.pop(
                context,
                VerifyReviewOutcome.resolveDiscrepancy,
              ),
              label: 'Resolve Discrepancy',
              backgroundColor: const Color(0xFFD97706),
              icon: Icons.gavel_rounded,
            ),
        ],
      ),
    );
  }
}
