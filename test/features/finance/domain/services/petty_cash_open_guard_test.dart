import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/features/finance/domain/entities/petty_cash_session_entity.dart';
import 'package:xloop_invoice/features/finance/domain/services/petty_cash_open_guard.dart';

PettyCashSessionEntity _session(
  String id,
  DateTime date,
  PettyCashSessionStatus status,
) =>
    PettyCashSessionEntity(
      id: id,
      fundAccountId: 'acc',
      date: date,
      status: status,
      createdAt: date,
    );

void main() {
  final today = DateTime(2026, 12, 15, 9, 30);

  group('PettyCashOpenGuard', () {
    test('nothing earlier outstanding: no reason', () {
      final sessions = [
        _session('a', DateTime(2026, 12, 13, 8), PettyCashSessionStatus.verified),
        _session('b', DateTime(2026, 12, 14, 8), PettyCashSessionStatus.verified),
      ];
      expect(PettyCashOpenGuard.blockReason(sessions, today), isNull);
      expect(PettyCashOpenGuard.blockReason(const [], today), isNull);
    });

    test('yesterday closed but not verified blocks, naming the date', () {
      final sessions = [
        _session('a', DateTime(2026, 12, 14, 8), PettyCashSessionStatus.closed),
      ];
      expect(
        PettyCashOpenGuard.blockReason(sessions, today),
        'The 14 Dec 2026 register is still pending verification. '
        'Verify & Lock it before a new register can open.',
      );
    });

    test('several pending days are listed oldest first', () {
      final sessions = [
        _session('b', DateTime(2026, 12, 14, 8), PettyCashSessionStatus.closed),
        _session('a', DateTime(2026, 12, 12, 8), PettyCashSessionStatus.closed),
        _session('v', DateTime(2026, 12, 13, 8), PettyCashSessionStatus.verified),
      ];
      expect(
        PettyCashOpenGuard.blockingSessions(sessions, today).map((s) => s.id),
        ['a', 'b'],
      );
      expect(
        PettyCashOpenGuard.blockReason(sessions, today),
        contains('2 earlier registers are still pending verification '
            '(12 Dec 2026, 14 Dec 2026)'),
      );
    });

    test('an earlier register still open says to close it', () {
      final sessions = [
        _session('a', DateTime(2026, 12, 13, 8), PettyCashSessionStatus.closed),
        _session('b', DateTime(2026, 12, 14, 8), PettyCashSessionStatus.open),
      ];
      expect(
        PettyCashOpenGuard.blockReason(sessions, today),
        startsWith('The 14 Dec 2026 register is still open.'),
      );
    });

    test("today's own session never blocks today", () {
      final sessions = [
        _session('t', DateTime(2026, 12, 15, 8), PettyCashSessionStatus.closed),
      ];
      expect(PettyCashOpenGuard.blockReason(sessions, today), isNull);
    });
  });
}
