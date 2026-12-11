import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/features/finance/data/datasources/finance_remote_data_source.dart';
import 'package:xloop_invoice/features/finance/data/datasources/firestore_finance_change_feed.dart';
import 'package:xloop_invoice/features/finance/data/datasources/live_sync_finance_data_source.dart';
import 'package:xloop_invoice/features/finance/data/models/expense_model.dart';
import 'package:xloop_invoice/features/finance/domain/services/finance_change_feed.dart';
import 'package:xloop_invoice/features/finance/presentation/providers/quiet_refresh.dart';

/// Records what is announced instead of writing to Firestore.
class _RecordingFeed implements FinanceChangeFeed {
  final announced = <Set<FinanceArea>>[];

  @override
  Future<void> markChanged(Set<FinanceArea> areas) async =>
      announced.add(areas);

  @override
  Stream<Set<FinanceArea>> changes() => const Stream.empty();
}

/// Data source whose writes succeed, except [deleteExpense].
class _FakeSource implements FinanceRemoteDataSource {
  @override
  Future<void> insertExpense(ExpenseModel expense) async {}

  @override
  Future<void> deleteExpense(String id) async =>
      throw StateError('Someone else just changed this expense');

  @override
  Future<List<ExpenseModel>> getAllExpenses() async => [];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

ExpenseModel _expense() => ExpenseModel.fromJson({
      'id': 'e1',
      'referenceNumber': 'EXP-1',
      'date': DateTime(2026, 12, 11).toIso8601String(),
      'createdAt': DateTime(2026, 12, 11).toIso8601String(),
      'submittedBy': 'Tester',
      'submittedByRole': 'ADMIN',
      'expenseCategory': 'Office',
      'expenseType': 'Supplies',
      'amount': 10,
      'status': 'pending',
    });

void main() {
  group('change feed counters', () {
    test('the first snapshot is only the starting point', () {
      final now = FirestoreFinanceChangeFeed.countersOf({'expenses': 4});
      expect(FirestoreFinanceChangeFeed.changedAreas(null, now), isEmpty);
    });

    test('reports exactly the areas whose counter moved', () {
      final before = FirestoreFinanceChangeFeed.countersOf({
        'expenses': 4,
        'accounts': 9,
        'salaries': 1,
      });
      final now = FirestoreFinanceChangeFeed.countersOf({
        'expenses': 5,
        'accounts': 10,
        'salaries': 1,
        'changedAt': 'ignored',
      });
      expect(
        FirestoreFinanceChangeFeed.changedAreas(before, now),
        {FinanceArea.expenses, FinanceArea.accounts},
      );
    });

    test('a missing document counts as all zero', () {
      final before = FirestoreFinanceChangeFeed.countersOf(null);
      final now = FirestoreFinanceChangeFeed.countersOf({'advances': 1});
      expect(
        FirestoreFinanceChangeFeed.changedAreas(before, now),
        {FinanceArea.advances},
      );
    });
  });

  group('LiveSyncFinanceDataSource', () {
    late _RecordingFeed feed;
    late LiveSyncFinanceDataSource source;

    setUp(() {
      feed = _RecordingFeed();
      source = LiveSyncFinanceDataSource(inner: _FakeSource(), feed: feed);
    });

    test('announces the areas a successful write touched', () async {
      await source.insertExpense(_expense());
      await Future<void>.delayed(Duration.zero);
      expect(feed.announced, [
        {FinanceArea.expenses},
      ]);
    });

    test('announces nothing when the write fails', () async {
      await expectLater(source.deleteExpense('e1'), throwsStateError);
      await Future<void>.delayed(Duration.zero);
      expect(feed.announced, isEmpty);
    });

    test('reads are never announced', () async {
      await source.getAllExpenses();
      await Future<void>.delayed(Duration.zero);
      expect(feed.announced, isEmpty);
    });
  });

  group('QuietRefresh', () {
    test('a request during a reload runs once more afterwards', () async {
      final refresh = QuietRefresh();
      var runs = 0;
      final gate = Completer<void>();
      Future<void> reload() async {
        runs++;
        if (runs == 1) await gate.future;
      }

      final first = refresh.run(reload);
      // Three changes arrive while the first reload is still loading.
      await refresh.run(reload);
      await refresh.run(reload);
      await refresh.run(reload);
      expect(runs, 1);
      gate.complete();
      await first;
      expect(runs, 2);
    });

    test('a failing reload keeps going and does not throw', () async {
      final refresh = QuietRefresh();
      await refresh.run(() async => throw StateError('offline'));
      var ran = false;
      await refresh.run(() async => ran = true);
      expect(ran, isTrue);
    });
  });
}
