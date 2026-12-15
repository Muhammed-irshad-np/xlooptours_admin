import '../entities/petty_cash_close_request.dart';
import '../entities/petty_cash_session_entity.dart';
import '../repositories/finance_repository.dart';

class VerifyPettyCashSessionUseCase {
  final FinanceRepository repository;

  VerifyPettyCashSessionUseCase(this.repository);

  /// Returns today's register when verifying opened it, otherwise null.
  Future<PettyCashSessionEntity?> call({
    required String sessionId,
    required String verifiedBy,
    required String? verifiedByUserId,
    String? resolutionNotes,
    PettyCashResolution? resolution,
  }) {
    return repository.verifyPettyCashSession(
      sessionId: sessionId,
      verifiedBy: verifiedBy,
      verifiedByUserId: verifiedByUserId,
      resolutionNotes: resolutionNotes,
      resolution: resolution,
    );
  }
}
