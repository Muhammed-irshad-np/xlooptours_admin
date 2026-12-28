import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/features/company/data/datasources/company_remote_data_source.dart';
import 'package:xloop_invoice/features/company/data/repositories/company_repository_impl.dart';

/// Holds documents by collection and answers `where(field, isEqualTo:)`.
class _Firestore implements FirebaseFirestore {
  _Firestore(this.data, {this.offline = false});
  final Map<String, List<Map<String, dynamic>>> data;
  final bool offline;

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _Query(this, data[path] ?? const []);

  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> handler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) => handler(_Txn(this));

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

// ignore: subtype_of_sealed_class
class _Query implements CollectionReference<Map<String, dynamic>> {
  _Query(this.db, this.docs);
  final _Firestore db;
  final List<Map<String, dynamic>> docs;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) => _Ref();

  @override
  Query<Map<String, dynamic>> limit(int limit) => this;

  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([GetOptions? options]) async {
    expect(options?.source, Source.server, reason: 'must not trust the cache');
    expect(db.offline, isFalse, reason: 'would wait for the connection');
    return _Snapshot(docs.length);
  }

  @override
  dynamic noSuchMethod(Invocation i) {
    if (i.memberName == #where) {
      final field = i.positionalArguments.first;
      final value = i.namedArguments[#isEqualTo];
      return _Query(db, docs.where((d) => d[field] == value).toList());
    }
    throw UnimplementedError('${i.memberName}');
  }
}

class _Txn implements Transaction {
  _Txn(this.db);
  final _Firestore db;

  @override
  Future<DocumentSnapshot<T>> get<T extends Object?>(
    DocumentReference<T> ref,
  ) async {
    if (db.offline) {
      throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
    }
    return _Doc() as DocumentSnapshot<T>;
  }

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

// ignore: subtype_of_sealed_class
class _Ref implements DocumentReference<Map<String, dynamic>> {
  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

class _Snapshot implements QuerySnapshot<Map<String, dynamic>> {
  _Snapshot(int count) : docs = List.generate(count, (_) => _Doc());

  @override
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> docs;

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

// ignore: subtype_of_sealed_class
class _Doc implements QueryDocumentSnapshot<Map<String, dynamic>> {
  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

/// The real link check, with the delete itself only recorded.
class _DataSource extends CompanyRemoteDataSourceImpl {
  _DataSource(_Firestore db) : super(firestore: db);
  final List<String> deleted = [];

  @override
  Future<void> deleteCompany(String id) async => deleted.add(id);
}

void main() {
  Future<(String?, List<String>)> delete(_Firestore db) async {
    final source = _DataSource(db);
    final result = await CompanyRepositoryImpl(
      remoteDataSource: source,
    ).deleteCompany('c1');
    return (result.fold((f) => f.message, (_) => null), source.deleted);
  }

  test('a company nothing uses is deleted', () async {
    final (error, deleted) = await delete(
      _Firestore({
        'travelers': [
          {'companyId': 'other'},
        ],
        'invoices': [
          {'companyId': 'other'},
        ],
      }),
    );
    expect(error, isNull);
    expect(deleted, ['c1']);
  });

  final linked = {
    'customers': _Firestore({
      'travelers': [
        {'companyId': 'c1'},
      ],
    }),
    'invoices': _Firestore({
      'invoices': [
        {'companyId': 'c1'},
      ],
    }),
    'older invoices': _Firestore({
      'invoices': [
        {'customerId': 'c1'},
      ],
    }),
  };
  for (final MapEntry(key: name, value: db) in linked.entries) {
    test('a company with $name is kept', () async {
      final (error, deleted) = await delete(db);
      expect(error, contains('linked ${name.split(' ').last}'));
      expect(deleted, isEmpty);
    });
  }

  test('offline, the company is kept and the reason is the connection', () async {
    final (error, deleted) = await delete(_Firestore({}, offline: true));
    expect(error, contains('No internet connection'));
    expect(deleted, isEmpty);
  });
}
