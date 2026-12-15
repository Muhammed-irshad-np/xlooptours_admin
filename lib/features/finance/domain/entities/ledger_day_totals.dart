/// Money in and out of one fund account over a register window (or one
/// calendar day), per bucket. Counted with [SessionLedgerClassifier], so
/// opening + in − out equals the account balance.
class LedgerDayTotals {
  final double cashDeposits;
  final double stcPayDeposits;
  final double cashExpenses;
  final double stcPayExpenses;

  const LedgerDayTotals({
    this.cashDeposits = 0,
    this.stcPayDeposits = 0,
    this.cashExpenses = 0,
    this.stcPayExpenses = 0,
  });

  double get totalIn => cashDeposits + stcPayDeposits;
  double get totalOut => cashExpenses + stcPayExpenses;
}
