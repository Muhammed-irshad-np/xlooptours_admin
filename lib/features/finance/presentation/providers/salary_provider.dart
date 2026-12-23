import 'package:flutter/foundation.dart';
import 'quiet_refresh.dart';
import '../../domain/entities/salary_entity.dart';
import '../../domain/usecases/salary_usecases.dart';

/// Payroll state: who is on the payroll and what each month has been paid.
///
/// The provider always holds one selected month ([period]) and the rows
/// belonging to it — staff salaries and external drivers' trip settlements.
class SalaryProvider with ChangeNotifier {
  final GetSalaryStructuresUseCase getSalaryStructuresUseCase;
  final SaveSalaryStructureUseCase saveSalaryStructureUseCase;
  final DeleteSalaryStructureUseCase deleteSalaryStructureUseCase;
  final GetSalaryPaymentsUseCase getSalaryPaymentsUseCase;
  final GenerateSalaryRunUseCase generateSalaryRunUseCase;
  final SaveSalaryPaymentUseCase saveSalaryPaymentUseCase;
  final FinalizeSalaryPaymentUseCase finalizeSalaryPaymentUseCase;
  final ReopenSalaryPaymentUseCase reopenSalaryPaymentUseCase;
  final PaySalaryUseCase paySalaryUseCase;
  final DeleteSalaryPaymentUseCase deleteSalaryPaymentUseCase;
  final VoidSalaryPaymentUseCase voidSalaryPaymentUseCase;

  SalaryProvider({
    required this.getSalaryStructuresUseCase,
    required this.saveSalaryStructureUseCase,
    required this.deleteSalaryStructureUseCase,
    required this.getSalaryPaymentsUseCase,
    required this.generateSalaryRunUseCase,
    required this.saveSalaryPaymentUseCase,
    required this.finalizeSalaryPaymentUseCase,
    required this.reopenSalaryPaymentUseCase,
    required this.paySalaryUseCase,
    required this.deleteSalaryPaymentUseCase,
    required this.voidSalaryPaymentUseCase,
  });

  List<SalaryStructureEntity> _structures = [];
  List<SalaryPaymentEntity> _payments = [];
  String _period = SalaryPaymentEntity.periodOf(DateTime.now());
  bool _isLoading = false;
  String? _error;

  List<SalaryStructureEntity> get structures => _structures;
  List<SalaryStructureEntity> get activeStructures =>
      _structures.where((s) => s.isActive).toList();

  /// Every row of the selected [period], salaries and trip settlements alike.
  List<SalaryPaymentEntity> get payments => _payments;

  /// Staff salary rows of the selected [period].
  List<SalaryPaymentEntity> get salaryPayments =>
      _payments.where((p) => !p.isTripSettlement).toList();

  /// External drivers' trip settlements of the selected [period].
  List<SalaryPaymentEntity> get tripPayments =>
      _payments.where((p) => p.isTripSettlement).toList();
  String get period => _period;
  bool get isLoading => _isLoading;
  String? get error => _error;

  DateTime get periodDate {
    final parts = _period.split('-');
    return DateTime(int.parse(parts[0]), int.parse(parts[1]));
  }

  /// Salary rows not paid yet — still pending or finalized and waiting.
  List<SalaryPaymentEntity> get pendingPayments => salaryPayments
      .where((p) =>
          p.status == SalaryPaymentStatus.pending ||
          p.status == SalaryPaymentStatus.finalized)
      .toList();
  List<SalaryPaymentEntity> get paidPayments => salaryPayments
      .where((p) => p.status == SalaryPaymentStatus.paid)
      .toList();

  /// Staff payroll rows of the selected [period] not paid yet: everyone on
  /// the payroll with no salary row yet or one still pending or finalized,
  /// plus unpaid rows of people since taken off the payroll. Shown on the
  /// Staff Payroll tab.
  int get payrollPendingCount {
    final onPayroll = <String>{};
    var count = 0;
    for (final s in activeStructures) {
      onPayroll.add(s.employeeId);
      final p = _salaryRowIn(_payments, s.employeeId);
      if (p == null || _isUnpaid(p)) count++;
    }
    for (final p in _payments) {
      if (!p.isTripSettlement &&
          !onPayroll.contains(p.employeeId) &&
          _isUnpaid(p)) {
        count++;
      }
    }
    return count;
  }

  /// External staff trip settlements of the selected [period] not paid yet.
  /// Shown on the External Staff tab.
  int get tripPendingCount =>
      _payments.where((p) => p.isTripSettlement && _isUnpaid(p)).length;

  /// Waiting to be finalized or, once finalized, to be paid. Paid and
  /// voided rows are done.
  static bool _isUnpaid(SalaryPaymentEntity p) =>
      p.status == SalaryPaymentStatus.pending ||
      p.status == SalaryPaymentStatus.finalized;

  static SalaryPaymentEntity? _salaryRowIn(
      List<SalaryPaymentEntity> rows, String employeeId) {
    for (final p in rows) {
      if (!p.isTripSettlement && p.employeeId == employeeId) return p;
    }
    return null;
  }

  /// Net salary total still to be paid this month.
  double get totalPending =>
      pendingPayments.fold(0.0, (sum, p) => sum + p.netAmount);

  /// Net salary total already posted to fund accounts this month.
  double get totalPaid => paidPayments.fold(0.0, (sum, p) => sum + p.netAmount);

  List<SalaryPaymentEntity> get paidTripPayments => tripPayments
      .where((p) => p.status == SalaryPaymentStatus.paid)
      .toList();

  /// Net trip settlements already posted to fund accounts this month.
  double get totalTripPaid =>
      paidTripPayments.fold(0.0, (sum, p) => sum + p.netAmount);

  /// Monthly payroll cost of everyone on the payroll (before deductions).
  double get monthlyPayrollCost =>
      activeStructures.fold(0.0, (sum, s) => sum + s.grossSalary);

  SalaryStructureEntity? structureFor(String employeeId) {
    for (final s in _structures) {
      if (s.employeeId == employeeId) return s;
    }
    return null;
  }

  /// This month's salary row for [employeeId], if generated.
  SalaryPaymentEntity? paymentFor(String employeeId) {
    for (final p in _payments) {
      if (!p.isTripSettlement && p.employeeId == employeeId) return p;
    }
    return null;
  }

  /// This month's trip settlement for the external driver [employeeId].
  SalaryPaymentEntity? tripPaymentFor(String employeeId) {
    for (final p in _payments) {
      if (p.isTripSettlement && p.employeeId == employeeId) return p;
    }
    return null;
  }

  final _quiet = QuietRefresh();

  /// Reloads the selected month without a spinner, after another device
  /// changed salaries.
  Future<void> refreshQuietly() => _quiet.run(() async {
        final period = _period;
        final results = await Future.wait([
          getSalaryStructuresUseCase(),
          getSalaryPaymentsUseCase(period: period),
        ]);
        // The user may have moved to another month while this loaded.
        if (_period != period) return;
        _structures = results[0] as List<SalaryStructureEntity>;
        _payments = results[1] as List<SalaryPaymentEntity>;
        notifyListeners();
      });

  Future<void> load({String? period}) async {
    _isLoading = true;
    _error = null;
    if (period != null && period.isNotEmpty) _period = period;
    notifyListeners();
    try {
      final results = await Future.wait([
        getSalaryStructuresUseCase(),
        getSalaryPaymentsUseCase(period: _period),
      ]);
      _structures = results[0] as List<SalaryStructureEntity>;
      _payments = results[1] as List<SalaryPaymentEntity>;
    } catch (e) {
      _error = e.toString();
      debugPrint('Error loading salaries: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Moves the selected month by [months] (negative goes back) and reloads.
  Future<void> shiftPeriod(int months) async {
    final current = periodDate;
    final next = DateTime(current.year, current.month + months);
    await load(period: SalaryPaymentEntity.periodOf(next));
  }

  Future<void> saveStructure(SalaryStructureEntity structure) async {
    _error = null;
    try {
      final saved = await saveSalaryStructureUseCase(structure);
      final i =
          _structures.indexWhere((s) => s.employeeId == saved.employeeId);
      if (i == -1) {
        _structures = [..._structures, saved]
          ..sort((a, b) => a.employeeName.compareTo(b.employeeName));
      } else {
        _structures[i] = saved;
      }
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  Future<void> removeStructure(String employeeId) async {
    _error = null;
    try {
      await deleteSalaryStructureUseCase(employeeId);
      _structures =
          _structures.where((s) => s.employeeId != employeeId).toList();
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  /// Creates the missing pending rows for the selected month.
  Future<int> generateRun({
    required String actorName,
    String? actorUserId,
  }) async {
    _error = null;
    final before = _payments.length;
    try {
      _payments = await generateSalaryRunUseCase(
        period: _period,
        actorName: actorName,
        actorUserId: actorUserId,
      );
      notifyListeners();
      return _payments.length - before;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  Future<void> savePayment(SalaryPaymentEntity payment) async {
    _error = null;
    try {
      final saved = await saveSalaryPaymentUseCase(payment);
      _upsert(saved);
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  /// Locks the amounts and fund account so the payer can pay it.
  Future<SalaryPaymentEntity> finalize({
    required SalaryPaymentEntity payment,
    required String actorName,
    String? actorUserId,
  }) async {
    _error = null;
    try {
      final saved = await finalizeSalaryPaymentUseCase(
        payment: payment,
        actorName: actorName,
        actorUserId: actorUserId,
      );
      _upsert(saved);
      notifyListeners();
      return saved;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  /// Sends a finalized row back to pending so the finalizer can change it.
  Future<void> reopen({
    required String paymentId,
    required String actorName,
    String? actorUserId,
  }) async {
    _error = null;
    try {
      final saved = await reopenSalaryPaymentUseCase(
        paymentId: paymentId,
        actorName: actorName,
        actorUserId: actorUserId,
      );
      _upsert(saved);
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  Future<void> pay({
    required String paymentId,
    required String fundAccountId,
    required String actorName,
    String? actorUserId,
    String paymentMethod = 'cash',
    Map<String, double> advanceRecoveries = const {},
  }) async {
    _error = null;
    try {
      final updated = await paySalaryUseCase(
        paymentId: paymentId,
        fundAccountId: fundAccountId,
        actorName: actorName,
        actorUserId: actorUserId,
        paymentMethod: paymentMethod,
        advanceRecoveries: advanceRecoveries,
      );
      _upsert(updated);
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  Future<void> deletePayment(String paymentId) async {
    _error = null;
    try {
      await deleteSalaryPaymentUseCase(paymentId);
      _payments = _payments.where((p) => p.id != paymentId).toList();
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  Future<void> voidPayment({
    required String paymentId,
    required String reason,
    required String actorName,
    String? actorUserId,
  }) async {
    _error = null;
    try {
      final updated = await voidSalaryPaymentUseCase(
        paymentId: paymentId,
        reason: reason,
        actorName: actorName,
        actorUserId: actorUserId,
      );
      _upsert(updated);
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  void _upsert(SalaryPaymentEntity payment) {
    if (payment.period != _period) return;
    final i = _payments.indexWhere((p) => p.id == payment.id);
    if (i == -1) {
      _payments = [..._payments, payment]
        ..sort((a, b) => a.employeeName.compareTo(b.employeeName));
    } else {
      _payments[i] = payment;
    }
  }
}
