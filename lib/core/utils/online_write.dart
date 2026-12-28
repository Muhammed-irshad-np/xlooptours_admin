import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../error/exceptions.dart';

/// Longer than the 15 seconds the web SDK gives one request, so the request
/// has always ended before we stop waiting for it. Giving up first would
/// report a failure for a save that can still go through.
const Duration _kTransactionTimeout = Duration(seconds: 20);

/// How often a save is tried when someone else changed the same document.
const int _kContentionAttempts = 5;

/// Runs [handler] in a transaction only if the server can be reached,
/// otherwise throws a [NetworkException] and leaves nothing behind.
///
/// Plain `set`, `update` and `delete` calls are queued while offline and sent
/// when the connection returns, even after the user has been told the save
/// failed or has discarded the form. A transaction is not queued, but by
/// default it is tried five times, and those tries go on in the background
/// after `timeout`. So each one here gets a single attempt: offline it fails
/// at once, and nothing is left that could still save later.
Future<T> runOnline<T>(
  FirebaseFirestore firestore,
  TransactionHandler<T> handler,
) async {
  for (var attempt = 1; ; attempt++) {
    try {
      return await firestore.runTransaction<T>(
        handler,
        timeout: _kTransactionTimeout,
        maxAttempts: 1,
      );
    } on TimeoutException {
      throw NetworkException();
    } on FirebaseException catch (e) {
      if (_isOffline(e)) throw NetworkException();
      // Only a clash with another save is worth trying again.
      final clash = e.code == 'aborted' || e.code == 'failed-precondition';
      if (!clash || attempt >= _kContentionAttempts) rethrow;
      await Future<void>.delayed(Duration(milliseconds: 200 * attempt));
    }
  }
}

/// [runOnline] for a save that reads nothing first.
Future<void> writeOnline(
  FirebaseFirestore firestore,
  void Function(Transaction txn) write,
) => runOnline<void>(firestore, (txn) async => write(txn));

/// Throws a [NetworkException] at once when the server can't be reached.
///
/// An ordinary read waits up to ten seconds for the connection to come back,
/// and then carries on as if nothing had happened.
Future<void> checkOnline(FirebaseFirestore firestore) async {
  try {
    await runOnline<void>(
      firestore,
      (txn) => txn.get(firestore.collection('settings').doc('vehicle_alerts')),
    );
  } on FirebaseException {
    // Any other answer still came from the server.
  }
}

bool _isOffline(FirebaseException e) =>
    e.code == 'unavailable' ||
    e.code == 'deadline-exceeded' ||
    // The sign-in had to be renewed first, and that could not connect.
    e.code.endsWith('network-request-failed');
