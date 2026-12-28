import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/core/error/exceptions.dart';
import 'package:xloop_invoice/features/company/data/datasources/company_remote_data_source.dart';
import 'package:xloop_invoice/features/company/data/models/company_model.dart';
import 'package:xloop_invoice/features/customer/data/datasources/customer_remote_data_source.dart';
import 'package:xloop_invoice/features/customer/data/models/customer_model.dart';

/// Fakes just enough of Firestore. A plain `set`, `update` or `delete` on a
/// document is not implemented, so any write that could be queued offline
/// fails the test with an UnimplementedError.
class _Firestore implements FirebaseFirestore {
  _Firestore({this.error});

  final Object? error;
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
    final txn = _Txn();
    final result = await handler(txn);
    if (error != null) throw error!;
    writes.addAll(txn.writes);
    return result;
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
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

class _Txn implements Transaction {
  final List<String> writes = [];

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

Map<String, Future<void> Function()> _writes(_Firestore db) {
  final companies = CompanyRemoteDataSourceImpl(firestore: db);
  final customers = CustomerRemoteDataSourceImpl(firestore: db);
  return {
    'add company': () => companies.insertCompany(_company),
    'update company': () => companies.updateCompany(_company),
    'delete company': () => companies.deleteCompany('c1'),
    'add customer': () => customers.insertCustomer(_customer),
    'update customer': () => customers.updateCustomer(_customer),
    'delete customer': () => customers.deleteCustomer('t1'),
  };
}

void main() {
  final offline = <String, Object>{
    'no connection': FirebaseException(
      plugin: 'cloud_firestore',
      code: 'unavailable',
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
      });
    }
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
}
