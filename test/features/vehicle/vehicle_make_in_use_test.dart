import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/core/error/exceptions.dart';
import 'package:xloop_invoice/features/vehicle/data/datasources/vehicle_remote_data_source.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_in_use.dart';

/// Holds the stored makes; [vehicles] and [external] are the make names used.
class _Firestore implements FirebaseFirestore {
  _Firestore({
    this.vehicles = const [],
    this.external = const [],
    this.offline = false,
  });
  final List<String> vehicles;
  final List<String> external;
  final bool offline;
  final List<String> deleted = [];

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _Collection(this, path);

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

void _checkServer(_Firestore db, GetOptions? options) {
  expect(options?.source, Source.server, reason: 'must not trust the cache');
  if (db.offline) {
    throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
  }
}

// ignore: subtype_of_sealed_class
class _Collection implements CollectionReference<Map<String, dynamic>> {
  _Collection(this.db, this.path);
  final _Firestore db;
  final String path;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? id]) => _Ref(db, id!);

  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([GetOptions? options]) async {
    _checkServer(db, options);
    return _Snapshot([
      if (path == 'vehicles')
        for (final make in db.vehicles) {'make': make},
      if (path == 'employees')
        for (final make in db.external)
          {
            'externalVehicle': {'make': make},
          },
    ]);
  }

  @override
  dynamic noSuchMethod(Invocation i) => i.memberName == #where
      ? this
      : throw UnimplementedError('${i.memberName}');
}

// ignore: subtype_of_sealed_class
class _Ref implements DocumentReference<Map<String, dynamic>> {
  _Ref(this.db, this.id);
  final _Firestore db;

  @override
  final String id;

  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([
    GetOptions? options,
  ]) async {
    _checkServer(db, options);
    return _Doc({'name': 'Toyota'});
  }

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

// ignore: subtype_of_sealed_class
class _Doc implements QueryDocumentSnapshot<Map<String, dynamic>> {
  _Doc(this._data);
  final Map<String, dynamic> _data;

  @override
  Map<String, dynamic> data() => _data;

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

class _Snapshot implements QuerySnapshot<Map<String, dynamic>> {
  _Snapshot(List<Map<String, dynamic>> data)
    : docs = [for (final d in data) _Doc(d)];

  @override
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> docs;

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

class _Txn implements Transaction {
  _Txn(this.db);
  final _Firestore db;

  /// The connection check before the delete.
  @override
  Future<DocumentSnapshot<T>> get<T extends Object?>(
    DocumentReference<T> ref,
  ) async => _Doc({}) as DocumentSnapshot<T>;

  @override
  Transaction delete(DocumentReference ref) {
    db.deleted.add(ref.id);
    return this;
  }

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

class _Storage implements FirebaseStorage {
  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

void main() {
  Future<void> delete(_Firestore db) => VehicleRemoteDataSourceImpl(
    firestore: db,
    storage: _Storage(),
  ).deleteVehicleMake('m1');

  test('a make nothing uses is deleted', () async {
    final db = _Firestore(vehicles: ['Hyundai'], external: ['GMC']);
    await delete(db);
    expect(db.deleted, ['m1']);
  });

  final inUse = {
    'a vehicle': _Firestore(vehicles: ['Hyundai', 'Toyota']),
    'a vehicle, written differently': _Firestore(vehicles: ['toyota ']),
    "an external driver's vehicle": _Firestore(external: ['Toyota']),
  };
  for (final MapEntry(key: name, value: db) in inUse.entries) {
    test('a make used by $name is kept', () async {
      await expectLater(delete(db), throwsA(isA<VehicleMakeInUseException>()));
      expect(db.deleted, isEmpty);
    });
  }

  test('offline, the make is kept', () async {
    final db = _Firestore(offline: true);
    await expectLater(delete(db), throwsA(isA<NetworkException>()));
    expect(db.deleted, isEmpty);
  });
}
