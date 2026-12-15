import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/features/finance/domain/entities/fund_transaction_entity.dart';
import 'package:xloop_invoice/features/finance/domain/entities/session_expense_item.dart';
import 'package:xloop_invoice/features/finance/domain/services/session_ledger_classifier.dart';

FundTransactionEntity tx(
  String id,
  FundTransactionType type,
  double before,
  double after, {
  FundBucket bucket = FundBucket.cash,
  String? reverses,
  bool isReversed = false,
  String? auditNote,
}) {
  final t = DateTime(2026, 12, 1, 10);
  return FundTransactionEntity(
    id: id,
    fundAccountId: 'acc',
    type: type,
    amount: (after - before).abs(),
    currency: 'SAR',
    description: id,
    performedBy: 'x',
    date: t,
    createdAt: t,
    balanceBefore: before,
    balanceAfter: after,
    bucket: bucket,
    reversesTransactionId: reverses,
    isReversed: isReversed,
    auditNote: auditNote,
  );
}

Map<String, SessionMoneyDirection> run(List<FundTransactionEntity> txs) => {
      for (final (t, d) in SessionLedgerClassifier.classify(txs)) t.id: d,
    };

void main() {
  test('deposits are in, payments and withdrawals are out', () {
    final r = run([
      tx('dep', FundTransactionType.deposit, 0, 100),
      tx('pay', FundTransactionType.expensePayment, 100, 60),
      tx('adv', FundTransactionType.withdrawal, 60, 50),
    ]);
    expect(r, {
      'dep': SessionMoneyDirection.moneyIn,
      'pay': SessionMoneyDirection.moneyOut,
      'adv': SessionMoneyDirection.moneyOut,
    });
  });

  test('transfers and adjustments go by balance movement', () {
    final r = run([
      tx('tin', FundTransactionType.transfer, 0, 100),
      tx('tout', FundTransactionType.transfer, 100, 40),
      tx('adjUp', FundTransactionType.adjustment, 40, 45),
      tx('adjDown', FundTransactionType.adjustment, 45, 44),
      tx('rebalance', FundTransactionType.adjustment, 44, 44),
    ]);
    expect(r['tin'], SessionMoneyDirection.moneyIn);
    expect(r['tout'], SessionMoneyDirection.moneyOut);
    expect(r['adjUp'], SessionMoneyDirection.moneyIn);
    expect(r['adjDown'], SessionMoneyDirection.moneyOut);
    expect(r['rebalance'], SessionMoneyDirection.internal);
  });

  test('a payment voided in the same window cancels out', () {
    final r = run([
      tx('pay', FundTransactionType.expensePayment, 100, 60, isReversed: true),
      tx('void', FundTransactionType.reversal, 60, 100, reverses: 'pay'),
    ]);
    expect(r, isEmpty);
  });

  test('the void of an earlier payment is money in', () {
    // Dev 2026-11-25: two payments from the 22 Nov register were voided.
    final r = run([
      tx('void1', FundTransactionType.reversal, 3742, 3792, reverses: 'old1'),
      tx('void2', FundTransactionType.reversal, 3792, 3832,
          bucket: FundBucket.stcPay, reverses: 'old2'),
    ]);
    expect(r['void1'], SessionMoneyDirection.moneyIn);
    expect(r['void2'], SessionMoneyDirection.moneyIn);
  });

  test('a payment voided after the window still counts as out', () {
    final r = run([
      tx('pay', FundTransactionType.expensePayment, 100, 60, isReversed: true),
    ]);
    expect(r['pay'], SessionMoneyDirection.moneyOut);
  });

  test('register closing lines are left out', () {
    final r = run([
      tx('var', FundTransactionType.adjustment, 100, 68,
          auditNote: 'petty_cash_close_variance:s1'),
      tx('xfer', FundTransactionType.adjustment, 68, 68,
          auditNote: 'petty_cash_close_transfer:s1'),
    ]);
    expect(r, isEmpty);
  });

  test('opening + in − out equals the closing balance', () {
    final txs = [
      tx('dep', FundTransactionType.deposit, 500, 800),
      tx('pay', FundTransactionType.expensePayment, 800, 700),
      tx('pay2', FundTransactionType.expensePayment, 700, 650,
          isReversed: true),
      tx('void2', FundTransactionType.reversal, 650, 700, reverses: 'pay2'),
      tx('voidOld', FundTransactionType.reversal, 700, 730, reverses: 'old'),
      tx('rebalance', FundTransactionType.adjustment, 730, 730),
      tx('adj', FundTransactionType.adjustment, 730, 725),
    ];
    var inSum = 0.0, outSum = 0.0;
    for (final (t, d) in SessionLedgerClassifier.classify(txs)) {
      if (d == SessionMoneyDirection.moneyIn) inSum += t.amount;
      if (d == SessionMoneyDirection.moneyOut) outSum += t.amount;
    }
    expect(500 + inSum - outSum, closeTo(725, 0.001));
  });
}
