import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/core/error/exceptions.dart';
import 'package:xloop_invoice/core/utils/online_write.dart';
import 'package:xloop_invoice/features/company/data/datasources/company_remote_data_source.dart';
import 'package:xloop_invoice/features/company/data/models/company_model.dart';
import 'package:xloop_invoice/features/customer/data/datasources/customer_remote_data_source.dart';
import 'package:xloop_invoice/features/customer/data/models/customer_model.dart';
import 'package:xloop_invoice/features/employee/data/datasources/employee_remote_data_source.dart';
import 'package:xloop_invoice/features/employee/data/models/employee_model.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_entity.dart';

/// Fakes just enough of Firestore. A plain `set`, `update` or `delete` on a
/// document is not implemented, so any write that could be queued offline
/// fails the test with an UnimplementedError.
class _Firestore implements FirebaseFirestore {
  _Firestore({
    this.error,
    this.failures = 1 << 30,
    this.readError,
    this.connection,
  });

  final Object? error;

  /// How many saves fail with [error] before one goes through.
  final int failures;
  int tries = 0;
  int _saves = 0;

  /// Requests are held until this completes and are then delivered, as the
  /// network does when the connection was lost without the browser noticing.
  final Future<void>? connection;

  /// What a read inside the transaction fails with.
  final Object? readError;
  final List<String> writes = [];

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _Collection(path);

  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> handler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) async {
    // The web SDK keeps trying in the background after the app gave up, so
    // more than one attempt could still save once the connection is back.
    expect(maxAttempts, 1);
    tries++;
    final txn = _Txn(readError);
    final T result;
    try {
      result = await handler(txn);
    } catch (_) {
      // What the web SDK makes of any error thrown in the handler.
      throw Exception('Dart exception thrown from converted Future.');
    }
    if (txn.writes.isNotEmpty) {
      _saves++;
      // And it gives up on a request itself after 15 seconds.
      expect(timeout, greaterThan(const Duration(seconds: 15)));
    }
    final delivered = (connection ?? Future<void>.value()).then((_) {
      final clashes = failures < 1 << 30;
      if (error != null &&
          _saves <= failures &&
          (txn.writes.isNotEmpty || !clashes)) {
        throw error!;
      }
      writes.addAll(txn.writes);
      return result;
    });
    return delivered.timeout(timeout);
  }

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

// ignore: subtype_of_sealed_class
class _Collection implements CollectionReference<Map<String, dynamic>> {
  _Collection(this.name);
  final String name;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? id]) =>
      _Doc('$name/$id');

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

// ignore: subtype_of_sealed_class
class _Doc implements DocumentReference<Map<String, dynamic>> {
  _Doc(this.path);

  @override
  final String path;

  @override
  CollectionReference<Map<String, dynamic>> collection(String name) =>
      _Collection('$path/$name');

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

// ignore: subtype_of_sealed_class
class _Snapshot implements DocumentSnapshot<Map<String, dynamic>> {
  @override
  Map<String, dynamic>? data() => {'value': 1041};

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

class _Storage implements FirebaseStorage {
  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

class _Txn implements Transaction {
  _Txn(this.readError);
  final Object? readError;
  final List<String> writes = [];

  @override
  Future<DocumentSnapshot<T>> get<T extends Object?>(
    DocumentReference<T> ref,
  ) async {
    if (readError != null) throw readError!;
    return _Snapshot() as DocumentSnapshot<T>;
  }

  @override
  Transaction set<T>(DocumentReference<T> ref, T data, [SetOptions? options]) {
    writes.add('set ${ref.path}');
    return this;
  }

  @override
  Transaction update(DocumentReference ref, Map<Object, Object?> data) {
    writes.add('update ${ref.path}');
    return this;
  }

  @override
  Transaction delete(DocumentReference ref) {
    writes.add('delete ${ref.path}');
    return this;
  }

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

final _company = CompanyModel(
  id: 'c1',
  companyName: 'Acme',
  createdAt: DateTime(2026),
);
final _customer = CustomerModel(
  id: 't1',
  name: 'Sara',
  phone: '+966 500000000',
  createdAt: DateTime(2026),
);

final _employee = EmployeeModel.fromEntity(
  EmployeeEntity.empty().copyWith(id: 'e1', fullName: 'Omar'),
);

Map<String, Future<void> Function()> _writes(_Firestore db) {
  final companies = CompanyRemoteDataSourceImpl(firestore: db);
  final customers = CustomerRemoteDataSourceImpl(firestore: db);
  final employees = EmployeeRemoteDataSourceImpl(
    firestore: db,
    storage: _Storage(),
  );
  return {
    'add company': () => companies.insertCompany(_company),
    'update company': () => companies.updateCompany(_company),
    'delete company': () => companies.deleteCompany('c1'),
    'add customer': () => customers.insertCustomer(_customer),
    'update customer': () => customers.updateCustomer(_customer),
    'delete customer': () => customers.deleteCustomer('t1'),
    'add employee': () => employees.insertEmployee(_employee),
    'update employee': () => employees.updateEmployee(_employee),
  };
}

void main() {
  final offline = <String, Object>{
    'no connection': FirebaseException(
      plugin: 'cloud_firestore',
      code: 'unavailable',
    ),
    'request timed out': FirebaseException(
      plugin: 'cloud_firestore',
      code: 'deadline-exceeded',
    ),
    'sign-in could not be renewed': FirebaseException(
      plugin: 'cloud_firestore',
      code: 'auth/network-request-failed',
    ),
    'timeout': TimeoutException('slow'),
  };

  for (final MapEntry(key: reason, value: error) in offline.entries) {
    for (final name in _writes(_Firestore()).keys) {
      test('$name fails with a network error and saves nothing: $reason', () async {
        final db = _Firestore(error: error);
        await expectLater(
          _writes(db)[name]!(),
          throwsA(isA<NetworkException>()),
        );
        expect(db.writes, isEmpty);
        expect(db.tries, 1);
      });
    }
  }

  for (final name in _writes(_Firestore()).keys) {
    testWidgets('$name is not saved later when the connection comes back', (
      tester,
    ) async {
      final connection = Completer<void>();
      final db = _Firestore(connection: connection.future);
      Object? error;
      unawaited(
        _writes(db)[name]!().then((_) {}, onError: (Object e) => error = e),
      );

      await tester.pump(const Duration(seconds: 6));
      expect(error, isA<NetworkException>());

      connection.complete();
      await tester.pump(const Duration(seconds: 30));
      expect(db.writes, isEmpty);
    });
  }

  test('writes go through when online', () async {
    final db = _Firestore();
    for (final write in _writes(db).values) {
      await write();
    }
    expect(db.writes, [
      'set companies/c1',
      'set companies/c1',
      'delete companies/c1',
      'delete customers/c1',
      'set travelers/t1',
      'update travelers/t1',
      'delete travelers/t1',
      'set counters/employee_code',
      'set employees/e1',
      'update employees/e1',
    ]);
  });

  test('other errors are not reported as a lost connection', () async {
    final db = _Firestore(
      error: FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
      ),
    );
    await expectLater(
      _writes(db)['add customer']!(),
      throwsA(isA<FirebaseException>()),
    );
  });

  test('a clash with another save is tried again', () async {
    final db = _Firestore(
      error: FirebaseException(plugin: 'cloud_firestore', code: 'aborted'),
      failures: 2,
    );
    await _writes(db)['add employee']!();
    // The connection check, two clashes, and the save.
    expect(db.tries, 4);
    expect(db.writes, ['set counters/employee_code', 'set employees/e1']);
  });

  test('the connection check fails at once offline', () async {
    final db = _Firestore(error: offline['no connection']);
    await expectLater(checkOnline(db), throwsA(isA<NetworkException>()));
    expect(db.tries, 1);
  });

  test('a read that fails offline is reported as no connection', () async {
    final db = _Firestore(readError: offline['no connection']);
    await expectLater(checkOnline(db), throwsA(isA<NetworkException>()));
    await expectLater(
      _writes(db)['add employee']!(),
      throwsA(isA<NetworkException>()),
    );
    expect(db.tries, 2);
    expect(db.writes, isEmpty);
  });

  test('the connection check passes on any answer from the server', () async {
    await checkOnline(_Firestore());
    await checkOnline(
      _Firestore(
        error: FirebaseException(
          plugin: 'cloud_firestore',
          code: 'permission-denied',
        ),
      ),
    );
  });
}
