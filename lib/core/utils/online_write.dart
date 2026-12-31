import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../error/exceptions.dart';

/// Longer than the 15 seconds the web SDK gives one request, so the request
/// has always ended before we stop waiting for it. Giving up first would
/// report a failure for a save that can still go through.
const Duration _kTransactionTimeout = Duration(seconds: 20);

/// How long the server may take to show that it can be reached.
const Duration _kReachableTimeout = Duration(seconds: 5);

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
///
/// That is not enough when the connection is lost without the browser noticing.
/// The save is then already on its way, and the network delivers it once the
/// connection is back, even after we gave up on it. So nothing is sent before
/// the server has answered [checkOnline].
Future<T> runOnline<T>(
  FirebaseFirestore firestore,
  TransactionHandler<T> handler,
) async {
  await checkOnline(firestore);
  return _runOnce(firestore, handler, _kTransactionTimeout);
}

Future<T> _runOnce<T>(
  FirebaseFirestore firestore,
  TransactionHandler<T> handler,
  Duration timeout,
) async {
  for (var attempt = 1; ; attempt++) {
    // On the web, an error thrown in [handler], such as a read that fails
    // offline, comes back as a generic "Dart exception thrown". So it is
    // carried out of the transaction here.
    Object? handlerError;
    try {
      return await firestore.runTransaction<T>(
        (txn) async {
          try {
            return await handler(txn);
          } catch (e) {
            handlerError = e;
            rethrow;
          }
        },
        timeout: timeout,
        maxAttempts: 1,
      );
    } catch (e, stack) {
      final error = handlerError ?? e;
      if (error is TimeoutException || _isOffline(error)) {
        throw NetworkException();
      }
      // Only a clash with another save is worth trying again.
      if (!_isClash(error) || attempt >= _kContentionAttempts) {
        Error.throwWithStackTrace(error, stack);
      }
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
/// and then carries on as if nothing had happened. This only reads, so it does
/// no harm if it still reaches the server after we stopped waiting.
Future<void> checkOnline(FirebaseFirestore firestore) async {
  try {
    await _runOnce<void>(
      firestore,
      (txn) => txn.get(firestore.collection('settings').doc('vehicle_alerts')),
      _kReachableTimeout,
    );
  } on FirebaseException {
    // Any other answer still came from the server.
  }
}

bool _isOffline(Object e) =>
    e is FirebaseException &&
    (e.code == 'unavailable' ||
        e.code == 'deadline-exceeded' ||
        // The sign-in had to be renewed first, and that could not connect.
        e.code.endsWith('network-request-failed'));

bool _isClash(Object e) =>
    e is FirebaseException &&
    (e.code == 'aborted' || e.code == 'failed-precondition');
