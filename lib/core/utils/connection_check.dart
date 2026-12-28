import 'package:cloud_firestore/cloud_firestore.dart';

import 'online_write.dart';

/// Checks that the server can be reached before a save that starts with
/// uploads, so being offline is reported at once and nothing is half saved.
class ConnectionCheck {
  ConnectionCheck(this._firestore);

  final FirebaseFirestore _firestore;

  /// Throws a `NetworkException` when offline.
  Future<void> call() => checkOnline(_firestore);
}
