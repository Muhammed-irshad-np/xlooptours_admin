import '../entities/fund_transaction_entity.dart';
import '../entities/session_expense_item.dart';

/// Decides which ledger rows of a register window count as money in or out.
///
/// The closing totals ([LedgerDayTotals]) and the verify review list both
/// use these rules, so the list always adds up to the figures on the
/// session, and opening + in − out equals the account balance:
///
/// * a payment and its void both inside the window cancel out and are left
///   out of both sides;
/// * a void of a payment made before the window is money back in;
/// * a payment voided after the window (after closing) still counts as
///   money out, as it did when the register closed;
/// * the lines the closing itself posts (Cash↔STC transfer, count variance)
///   are not part of the day being reviewed;
/// * a Cash↔STC rebalance moves no money in or out of the account, so it is
///   [SessionMoneyDirection.internal].
class SessionLedgerClassifier {
  const SessionLedgerClassifier._();

  /// Lines written by the register closing (see `closePettyCashSession`).
  static bool isRegisterClosingLine(FundTransactionEntity tx) =>
      (tx.auditNote ?? '').startsWith('petty_cash_close_');

  static SessionMoneyDirection directionOf(FundTransactionEntity tx) {
    switch (tx.type) {
      case FundTransactionType.deposit:
        return SessionMoneyDirection.moneyIn;
      case FundTransactionType.withdrawal:
      case FundTransactionType.expensePayment:
        return SessionMoneyDirection.moneyOut;
      case FundTransactionType.transfer:
      case FundTransactionType.adjustment:
      case FundTransactionType.reversal:
        if (tx.balanceAfter > tx.balanceBefore) {
          return SessionMoneyDirection.moneyIn;
        }
        if (tx.balanceAfter < tx.balanceBefore) {
          return SessionMoneyDirection.moneyOut;
        }
        return SessionMoneyDirection.internal;
    }
  }

  /// [windowTxs] are every row of the account posted inside the window,
  /// reversed or not. Returns the rows that count, in the given order.
  static List<(T, SessionMoneyDirection)>
      classify<T extends FundTransactionEntity>(List<T> windowTxs) {
    final ids = {for (final t in windowTxs) t.id};
    final cancelled = <String>{};
    for (final t in windowTxs) {
      final target = t.reversesTransactionId;
      if (t.type == FundTransactionType.reversal &&
          target != null &&
          ids.contains(target)) {
        cancelled
          ..add(t.id)
          ..add(target);
      }
    }
    return [
      for (final t in windowTxs)
        if (!cancelled.contains(t.id) && !isRegisterClosingLine(t))
          (t, directionOf(t)),
    ];
  }
}
