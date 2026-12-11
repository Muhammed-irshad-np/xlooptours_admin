import 'package:flutter/foundation.dart';

/// Runs a provider's background reload one at a time. A request arriving
/// while one runs is not dropped: it runs once more when the current one
/// ends, so the screen always ends on the latest data.
class QuietRefresh {
  bool _running = false;
  bool _again = false;

  Future<void> run(Future<void> Function() reload) async {
    if (_running) {
      _again = true;
      return;
    }
    _running = true;
    try {
      do {
        _again = false;
        try {
          await reload();
        } catch (e) {
          // Keep what is on screen; the next change tries again.
          debugPrint('Background finance refresh failed: $e');
        }
      } while (_again);
    } finally {
      _running = false;
    }
  }
}
