import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../domain/entities/fund_account_entity.dart';
import '../pages/finance_dashboard_page.dart';

/// Physical Cash vs STC Pay picker for a petty cash account. Petty cash
/// drawers track the two separately, so every screen that moves money in or
/// out of one asks which bucket it is. [selected] and [onChanged] use the
/// payment-method ids the server understands: 'cash' or 'stcPay'.
class PettyBucketSelector extends StatelessWidget {
  final FundAccountEntity account;
  final String selected;
  final ValueChanged<String> onChanged;
  final bool enabled;
  final String label;

  const PettyBucketSelector({
    super.key,
    required this.account,
    required this.selected,
    required this.onChanged,
    this.enabled = true,
    this.label = 'Paid From *',
  });

  /// The balance a payment by [method] can spend from [account]. Mirrors the
  /// server: a drawer whose cash and STC buckets are both empty spends from
  /// the total balance.
  static double availableFor(FundAccountEntity account, String method) {
    final usesSplit = account.cashBalance > 0 || account.stcPayBalance > 0;
    if (!usesSplit) return account.currentBalance;
    return method == 'stcPay' ? account.stcPayBalance : account.cashBalance;
  }

  static String labelFor(String method) =>
      method == 'stcPay' ? 'STC Pay' : 'Physical Cash';

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat('#,##0.00', 'en_US');

    Widget option(String value, IconData icon, double balance) {
      final isSelected = selected == value;
      return Expanded(
        child: InkWell(
          onTap: enabled ? () => onChanged(value) : null,
          borderRadius: BorderRadius.circular(10.r),
          child: Container(
            padding: EdgeInsets.symmetric(vertical: 10.h, horizontal: 12.w),
            decoration: BoxDecoration(
              color: isSelected ? FinDT.brandLight : FinDT.bgPage,
              borderRadius: BorderRadius.circular(10.r),
              border: Border.all(
                color: isSelected ? FinDT.brand : FinDT.border,
                width: isSelected ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 16.sp,
                  color: isSelected ? FinDT.brand : FinDT.textSecondary,
                ),
                SizedBox(width: 8.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        labelFor(value),
                        style: GoogleFonts.inter(
                          fontSize: 12.sp,
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w500,
                          color: isSelected ? FinDT.brand : FinDT.textPrimary,
                        ),
                      ),
                      Text(
                        '${fmt.format(balance)} ${account.currency}',
                        style: GoogleFonts.inter(
                          fontSize: 10.sp,
                          color: FinDT.textMuted,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 11.sp,
            fontWeight: FontWeight.w600,
            color: FinDT.textSecondary,
          ),
        ),
        SizedBox(height: 6.h),
        Row(
          children: [
            option('cash', Icons.payments_outlined, account.cashBalance),
            SizedBox(width: 8.w),
            option('stcPay', Icons.phone_iphone_outlined,
                account.stcPayBalance),
          ],
        ),
      ],
    );
  }
}
