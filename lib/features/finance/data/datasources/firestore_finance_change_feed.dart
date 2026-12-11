import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../domain/services/finance_change_feed.dart';

/// [FinanceChangeFeed] on one small Firestore document,
/// `finance_sync/changes`, holding a counter per [FinanceArea]. Every write
/// bumps the counters of the areas it touched; every open finance screen
/// listens to the document and reloads what moved.
///
/// Listening to one document costs one read per change, where listening to
/// the finance collections themselves would re-read every row they hold
/// each time a screen opens.
class FirestoreFinanceChangeFeed implements FinanceChangeFeed {
  FirestoreFinanceChangeFeed(this.firestore);

  final FirebaseFirestore firestore;

  DocumentReference<Map<String, dynamic>> get _doc =>
      firestore.collection('finance_sync').doc('changes');

  @override
  Future<void> markChanged(Set<FinanceArea> areas) async {
    if (areas.isEmpty) return;
    try {
      await _doc.set({
        for (final area in areas) area.name: FieldValue.increment(1),
        'changedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('Finance sync: could not announce change: $e');
    }
  }

  @override
  Stream<Set<FinanceArea>> changes() {
    Map<FinanceArea, int>? seen;
    return _doc.snapshots().map((snap) {
      final now = countersOf(snap.data());
      final before = seen;
      seen = now;
      return changedAreas(before, now);
    }).where((areas) => areas.isNotEmpty);
  }

  /// The per-area counters stored in the change document.
  @visibleForTesting
  static Map<FinanceArea, int> countersOf(Map<String, dynamic>? data) => {
        for (final area in FinanceArea.values)
          area: (data?[area.name] as num?)?.toInt() ?? 0,
      };

  /// Areas whose counter moved from [before] to [now]. Nothing when there
  /// is no [before]: the first snapshot is only the starting point.
  @visibleForTesting
  static Set<FinanceArea> changedAreas(
    Map<FinanceArea, int>? before,
    Map<FinanceArea, int> now,
  ) {
    if (before == null) return {};
    return {
      for (final area in FinanceArea.values)
        if (now[area] != before[area]) area,
    };
  }
}
