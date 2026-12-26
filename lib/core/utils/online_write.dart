import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../error/exceptions.dart';
import 'network_timeout.dart';

/// Runs [write] only if the server can be reached, otherwise throws a
/// [NetworkException] and leaves nothing behind.
///
/// Plain `set`, `update` and `delete` calls are queued while offline and sent
/// when the connection returns, even after the user has been told the save
/// failed or has discarded the form. A transaction is never queued, so an
/// action that failed offline cannot happen later on its own.
Future<void> writeOnline(
  FirebaseFirestore firestore,
  void Function(Transaction txn) write,
) async {
  try {
    await firestore.runTransaction<void>(
      (txn) async => write(txn),
      timeout: kNetworkTimeout,
    );
  } on TimeoutException {
    throw NetworkException();
  } on FirebaseException catch (e) {
    if (e.code == 'unavailable' || e.code == 'deadline-exceeded') {
      throw NetworkException();
    }
    rethrow;
  }
}
