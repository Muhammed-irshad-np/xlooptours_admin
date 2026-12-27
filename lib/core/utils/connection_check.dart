import 'package:cloud_firestore/cloud_firestore.dart';

import '../error/exceptions.dart';
import 'network_timeout.dart';

/// Checks that the server can be reached before a save that starts with
/// uploads, so being offline is reported at once and nothing is half saved.
class ConnectionCheck {
  ConnectionCheck(this._firestore);

  final FirebaseFirestore _firestore;

  /// Throws a [NetworkException] when offline.
  Future<void> call() async {
    try {
      await _firestore
          .collection('settings')
          .doc('vehicle_alerts')
          .get(const GetOptions(source: Source.server))
          .withNetworkTimeout();
    } on FirebaseException catch (e) {
      if (e.code == 'unavailable' || e.code == 'deadline-exceeded') {
        throw NetworkException();
      }
      // Any other answer still came from the server.
    }
  }
}
