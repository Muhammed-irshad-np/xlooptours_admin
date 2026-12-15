import 'package:intl/intl.dart';

import '../entities/petty_cash_session_entity.dart';

/// The rule for opening a petty cash register: a new day opens only once
/// every earlier day on the account is counted (closed) and checked
/// (verified & locked). Otherwise the new day's opening balance would rest
/// on a count nobody has signed off.
///
/// The 8 AM auto-open Cloud Function (functions/index.js,
/// autoOpenPettyCashSession) applies the same rule; keep the two in step.
class PettyCashOpenGuard {
  PettyCashOpenGuard._();

  /// Hour (device local time, Riyadh in practice) from which a day's
  /// register may open on its own. The Cloud Function runs at this hour;
  /// a Verify & Lock after it opens the day straight away.
  static const int autoOpenHour = 8;

  /// Who [PettyCashSessionEntity.openedBy] names for a register opened by
  /// Verify & Lock rather than by a person.
  static const String openedAfterVerifyActor = 'System (after verification)';

  /// Sessions dated before [day] that keep a register for [day] from
  /// opening: still open, or closed but not verified. Oldest first.
  static List<PettyCashSessionEntity> blockingSessions(
    Iterable<PettyCashSessionEntity> sessions,
    DateTime day,
  ) {
    final target = DateTime(day.year, day.month, day.day);
    final blocking = sessions.where((s) {
      final sDay = DateTime(s.date.year, s.date.month, s.date.day);
      return sDay.isBefore(target) &&
          s.status != PettyCashSessionStatus.verified;
    }).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    return blocking;
  }

  /// Why a register for [day] cannot open, naming the dates, or null when
  /// nothing earlier is outstanding.
  static String? blockReason(
    Iterable<PettyCashSessionEntity> sessions,
    DateTime day,
  ) {
    final blocking = blockingSessions(sessions, day);
    if (blocking.isEmpty) return null;

    final open = blocking
        .where((s) => s.status == PettyCashSessionStatus.open)
        .toList();
    if (open.isNotEmpty) {
      return 'The ${_day(open.first.date)} register is still open. Close it '
          'and Verify & Lock it before a new register can open.';
    }
    if (blocking.length == 1) {
      return 'The ${_day(blocking.first.date)} register is still pending '
          'verification. Verify & Lock it before a new register can open.';
    }
    return '${blocking.length} earlier registers are still pending '
        'verification (${blocking.map((s) => _day(s.date)).join(', ')}). '
        'Verify & Lock them before a new register can open.';
  }

  static String _day(DateTime d) => DateFormat('d MMM yyyy').format(d);
}
