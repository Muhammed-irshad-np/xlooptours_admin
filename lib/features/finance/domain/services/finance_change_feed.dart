/// The parts of the finance module a change can touch. A screen reloads
/// only the parts that changed.
enum FinanceArea {
  /// Expense rows (list, outstanding projection).
  expenses,

  /// Fund accounts, their balances and ledger rows.
  accounts,

  /// Petty cash registers (sessions, day totals).
  pettyCash,

  /// Cash advances and their approval workflow.
  advances,

  /// Salary structures and monthly salary rows.
  salaries,

  /// Finance policy, expense categories, account types.
  settings,
}

/// Tells every open finance screen, on any device, that data changed, so
/// it can reload instead of showing what it loaded earlier.
abstract class FinanceChangeFeed {
  /// Announces that [areas] changed. Never throws: a missed announcement
  /// only delays other screens until their next reload.
  Future<void> markChanged(Set<FinanceArea> areas);

  /// Emits the areas that changed since the previous event, from any
  /// device including this one. The first event after listening is the
  /// starting point and is not emitted.
  Stream<Set<FinanceArea>> changes();
}
