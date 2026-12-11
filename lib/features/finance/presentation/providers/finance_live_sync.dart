import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../domain/services/finance_change_feed.dart';
import 'cash_advance_provider.dart';
import 'finance_provider.dart';
import 'finance_report_provider.dart';
import 'fund_account_provider.dart';
import 'petty_cash_provider.dart';
import 'salary_provider.dart';

/// Keeps the finance screens current while the finance module is open:
/// when anyone, on any device, changes finance data, the providers showing
/// that data reload it in the background, without a spinner.
///
/// Owned by the finance dashboard: [start] when it opens, [dispose] when it
/// closes, so nothing listens or reloads while finance is not on screen.
class FinanceLiveSync {
  FinanceLiveSync({
    required this.feed,
    required this.finance,
    required this.accounts,
    required this.pettyCash,
    required this.advances,
    required this.salaries,
    required this.reports,
    required this.reportsVisible,
  });

  final FinanceChangeFeed feed;
  final FinanceProvider finance;
  final FundAccountProvider accounts;
  final PettyCashProvider pettyCash;
  final CashAdvanceProvider advances;
  final SalaryProvider salaries;
  final FinanceReportProvider reports;

  /// Whether the Reports tab is showing. Its data is large, so it reloads
  /// only while someone is looking at it (opening the tab loads it anyway).
  final bool Function() reportsVisible;

  /// Changes arriving within this window reload once, not once each.
  static const _settle = Duration(milliseconds: 400);

  StreamSubscription<Set<FinanceArea>>? _subscription;
  Timer? _timer;
  final _changed = <FinanceArea>{};

  void start() {
    _subscription ??= feed.changes().listen(
      (areas) {
        _changed.addAll(areas);
        _timer?.cancel();
        _timer = Timer(_settle, _reload);
      },
      onError: (Object e) => debugPrint('Finance live sync stopped: $e'),
    );
  }

  void _reload() {
    final areas = {..._changed};
    _changed.clear();
    bool any(Iterable<FinanceArea> wanted) => wanted.any(areas.contains);

    if (any([FinanceArea.expenses])) finance.refreshExpensesQuietly();
    if (any([FinanceArea.settings])) finance.refreshSettingsQuietly();
    if (any([FinanceArea.accounts, FinanceArea.pettyCash, FinanceArea.settings])) {
      accounts.refreshQuietly();
    }
    // Any money movement changes the register's live balance and day totals.
    if (any([FinanceArea.accounts, FinanceArea.pettyCash])) {
      pettyCash.refreshQuietly();
    }
    if (any([FinanceArea.advances])) advances.refreshQuietly();
    if (any([FinanceArea.salaries])) salaries.refreshQuietly();
    if (reportsVisible() && any([FinanceArea.expenses, FinanceArea.accounts])) {
      reports.refreshQuietly();
    }
  }

  void dispose() {
    _timer?.cancel();
    _subscription?.cancel();
    _subscription = null;
  }
}
