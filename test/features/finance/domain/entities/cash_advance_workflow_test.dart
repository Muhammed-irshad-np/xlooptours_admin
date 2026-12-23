import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/features/auth/domain/entities/user_entity.dart';
import 'package:xloop_invoice/features/finance/data/models/cash_advance_model.dart';
import 'package:xloop_invoice/features/finance/domain/entities/cash_advance_entity.dart';
import 'package:xloop_invoice/features/finance/domain/entities/finance_policy_entity.dart';
import 'package:xloop_invoice/features/finance/domain/entities/salary_entity.dart';
import 'package:xloop_invoice/features/finance/domain/services/finance_permission_service.dart';

CashAdvanceEntity _advance({
  String id = 'a1',
  String employeeId = 'emp1',
  double amount = 100,
  double settled = 0,
  CashAdvanceStatus status = CashAdvanceStatus.open,
  String currency = 'SAR',
  String? requestedByUserId,
  DateTime? approvedAt,
  DateTime? writeOffRequestedAt,
  String? writeOffRequestedByUserId,
}) {
  final now = DateTime(2026, 12, 1);
  return CashAdvanceEntity(
    id: id,
    fundAccountId: 'acc1',
    employeeId: employeeId,
    employeeName: 'Ali',
    amount: amount,
    settledAmount: settled,
    currency: currency,
    purpose: 'Fuel',
    status: status,
    issuedBy: '',
    issuedAt: now,
    createdAt: now,
    requestedByUserId: requestedByUserId,
    approvedAt: approvedAt,
    writeOffRequestedAt: writeOffRequestedAt,
    writeOffRequestedByUserId: writeOffRequestedByUserId,
  );
}

void main() {
  group('CashAdvanceEntity', () {
    test('requests and approvals are never owed', () {
      for (final s in [
        CashAdvanceStatus.requested,
        CashAdvanceStatus.approved,
        CashAdvanceStatus.rejected,
        CashAdvanceStatus.cancelled,
      ]) {
        final a = _advance(status: s, amount: 300);
        expect(a.outstanding, 0, reason: s.name);
        expect(a.isOpen, isFalse, reason: s.name);
        expect(a.isIssued, isFalse, reason: s.name);
      }
      expect(_advance(amount: 300, settled: 100).outstanding, 200);
    });

    test('salary recovery ignores advances not handed over yet', () {
      final advances = [
        _advance(id: 'open', amount: 200),
        _advance(id: 'req', amount: 500, status: CashAdvanceStatus.requested),
        _advance(id: 'appr', amount: 500, status: CashAdvanceStatus.approved),
      ];
      expect(SalaryPaymentEntity.totalOutstanding(advances), 200);
      final split = SalaryPaymentEntity.allocateAdvanceRecovery(
        amount: 1000,
        advances: advances,
      );
      expect(split, {'open': 200});
    });

    test('an approval expires after the policy days', () {
      final approved = _advance(
        status: CashAdvanceStatus.approved,
        approvedAt: DateTime(2026, 12, 1, 9),
      );
      expect(
        approved.isApprovalExpired(7, now: DateTime(2026, 12, 8, 8)),
        isFalse,
      );
      expect(
        approved.isApprovalExpired(7, now: DateTime(2026, 12, 8, 10)),
        isTrue,
      );
      // 0 = never expires; other statuses never expire.
      expect(
        approved.isApprovalExpired(0, now: DateTime(2027)),
        isFalse,
      );
      expect(
        _advance(approvedAt: DateTime(2026))
            .isApprovalExpired(7, now: DateTime(2027)),
        isFalse,
      );
    });

    test('copyWith can clear a field and keeps the rest', () {
      final a = _advance(
        writeOffRequestedAt: DateTime(2026, 12, 2),
        writeOffRequestedByUserId: 'u1',
      );
      expect(a.hasPendingWriteOff, isTrue);
      final cleared = a.copyWith(
        writeOffRequestedAt: null,
        writeOffRequestedByUserId: null,
      );
      expect(cleared.hasPendingWriteOff, isFalse);
      expect(cleared.writeOffRequestedByUserId, isNull);
      expect(cleared.purpose, 'Fuel');
      expect(a.copyWith(notes: 'x').writeOffRequestedByUserId, 'u1');
    });

    test('model round-trips the workflow fields', () {
      final a = _advance(status: CashAdvanceStatus.approved).copyWith(
        requestedBy: 'Coord',
        requestedByUserId: 'u1',
        requestedAt: DateTime(2026, 12, 1, 8),
        approvedBy: 'Boss',
        approvedByUserId: 'u2',
        approvedAt: DateTime(2026, 12, 1, 9),
      );
      final back = CashAdvanceModel.fromJson(
        CashAdvanceModel.fromEntity(a).toJson(),
      );
      expect(back.status, CashAdvanceStatus.approved);
      expect(back.requestedBy, 'Coord');
      expect(back.approvedByUserId, 'u2');
      expect(back.approvedAt, DateTime(2026, 12, 1, 9));
      expect(back.rejectedAt, isNull);
    });

    test('old documents without workflow fields read as open', () {
      final m = CashAdvanceModel.fromJson({
        'id': 'old',
        'amount': 50,
        'issuedAt': '2026-01-01T00:00:00.000',
      });
      expect(m.status, CashAdvanceStatus.open);
      expect(m.requestedBy, isNull);
      expect(m.outstanding, 50);
    });
  });

  group('AdvanceOwedCheck', () {
    final advances = [
      _advance(id: 'o1', amount: 300, settled: 100), // owes 200
      _advance(id: 'p1', amount: 150, status: CashAdvanceStatus.requested),
      _advance(id: 'x1', amount: 999, status: CashAdvanceStatus.rejected),
      _advance(id: 'other', employeeId: 'emp2', amount: 999),
      _advance(id: 'bhd', amount: 999, currency: 'BHD'),
    ];

    test('internal: blocked above 500 counting pending requests', () {
      final ok = AdvanceOwedCheck.compute(
        advances: advances,
        employeeId: 'emp1',
        amount: 150,
        currency: 'SAR',
        blockAbove: 500,
        warnAbove: 0,
      );
      expect(ok.owedNow, 200);
      expect(ok.pending, 150);
      expect(ok.projected, 500);
      expect(ok.isBlocked, isFalse);

      final over = AdvanceOwedCheck.compute(
        advances: advances,
        employeeId: 'emp1',
        amount: 151,
        currency: 'SAR',
        blockAbove: 500,
        warnAbove: 0,
      );
      expect(over.isBlocked, isTrue);
    });

    test('the advance being decided is not counted twice', () {
      final c = AdvanceOwedCheck.compute(
        advances: advances,
        employeeId: 'emp1',
        amount: 150,
        currency: 'SAR',
        blockAbove: 500,
        warnAbove: 0,
        excludeId: 'p1',
      );
      expect(c.pending, 0);
      expect(c.projected, 350);
    });

    test('external: warns above 5,000 and blocks above 10,000', () {
      AdvanceOwedCheck check(double amount) => AdvanceOwedCheck.compute(
            advances: const [],
            employeeId: 'emp1',
            amount: amount,
            currency: 'SAR',
            blockAbove: 10000,
            warnAbove: 5000,
          );
      expect(check(5000).isWarning, isFalse);
      expect(check(5001).isWarning, isTrue);
      expect(check(10000).isBlocked, isFalse);
      expect(check(10001).isBlocked, isTrue);
      expect(check(10001).isWarning, isFalse);
    });
  });

  group('FinancePolicyEntity advance rules', () {
    test('no owed limits by default', () {
      const p = FinancePolicyEntity();
      expect(p.advanceOwedLimits('internal'), (blockAbove: 0.0, warnAbove: 0.0));
      expect(p.advanceOwedLimits('external'), (blockAbove: 0.0, warnAbove: 0.0));
      expect(p.advanceApprovalExpiryDays, 7);
      expect(p.advanceNeedsAdmin(1000000), isFalse);
      expect(p.cashAdvanceManagement.allowedRoles, contains('coordinator'));
    });

    test('older saved policies get the defaults', () {
      final p = FinancePolicyEntity.fromJson({'blockSelfApprove': true});
      expect(p.advanceInternalMaxOwed, 0);
      expect(p.advanceExternalMaxOwed, 0);
      expect(p.advanceApproval.allowedRoles, contains('manager'));
      final back = FinancePolicyEntity.fromJson(
        p.copyWith(advanceAdminApprovalAbove: 2000).toJson(),
      );
      expect(back.advanceNeedsAdmin(2000), isFalse);
      expect(back.advanceNeedsAdmin(2000.01), isTrue);
    });
  });

  group('advanceApprovalBlocker', () {
    const policy = FinancePolicyEntity();
    const manager = UserEntity(id: 'm1', roleId: 'manager', employeeId: 'empM');
    const admin = UserEntity(id: 'boss', roleId: 'admin', employeeId: 'empB');
    const coordinator = UserEntity(id: 'c1', roleId: 'coordinator');

    test('a manager may approve someone else\'s request', () {
      expect(
        FinancePermissionService.advanceApprovalBlocker(
          user: manager,
          policy: policy,
          advance: _advance(requestedByUserId: 'c1'),
        ),
        isNull,
      );
    });

    test('a non-Admin never approves their own request or own advance', () {
      expect(
        FinancePermissionService.advanceApprovalBlocker(
          user: manager,
          policy: policy,
          advance: _advance(requestedByUserId: 'm1'),
        ),
        isNotNull,
      );
      expect(
        FinancePermissionService.advanceApprovalBlocker(
          user: manager,
          policy: policy,
          advance: _advance(employeeId: 'empM', requestedByUserId: 'c1'),
        ),
        isNotNull,
      );
    });

    test('Admins and Super Admins need nobody else', () {
      const superAdmin =
          UserEntity(id: 'sa', roleId: 'super_admin', employeeId: 'empS');
      for (final u in [admin, superAdmin]) {
        expect(
          FinancePermissionService.advanceApprovalBlocker(
            user: u,
            policy: policy,
            advance: _advance(
              employeeId: u.employeeId!,
              requestedByUserId: u.id,
            ),
          ),
          isNull,
        );
      }
    });

    test('a coordinator cannot approve by default', () {
      expect(
        FinancePermissionService.advanceApprovalBlocker(
          user: coordinator,
          policy: policy,
          advance: _advance(requestedByUserId: 'm1'),
        ),
        isNotNull,
      );
    });

    test('above the Admin limit only an Admin approves', () {
      final strict = policy.copyWith(advanceAdminApprovalAbove: 1000);
      final big = _advance(amount: 1500, requestedByUserId: 'c1');
      expect(
        FinancePermissionService.advanceApprovalBlocker(
          user: manager,
          policy: strict,
          advance: big,
        ),
        isNotNull,
      );
      expect(
        FinancePermissionService.advanceApprovalBlocker(
          user: admin,
          policy: strict,
          advance: big,
        ),
        isNull,
      );
    });

    test('write-offs: any Admin, including the one who asked', () {
      final pending = _advance(
        writeOffRequestedAt: DateTime(2026, 12, 2),
        writeOffRequestedByUserId: 'boss',
      );
      expect(
        FinancePermissionService.canApproveAdvanceWriteOff(
          user: admin,
          advance: pending,
        ),
        isTrue,
      );
      expect(
        FinancePermissionService.canApproveAdvanceWriteOff(
          user: const UserEntity(id: 'admin2', roleId: 'admin'),
          advance: pending,
        ),
        isTrue,
      );
      expect(
        FinancePermissionService.canApproveAdvanceWriteOff(
          user: manager,
          advance: pending,
        ),
        isFalse,
      );
    });
  });

  group('settlement method', () {
    final at = DateTime(2026, 12, 20, 10);

    test('splits direct and salary settlements, gap is unrecorded', () {
      final a = CashAdvanceEntity(
        id: 'a1',
        fundAccountId: 'acc1',
        employeeId: 'emp1',
        employeeName: 'Ali',
        amount: 500,
        settledAmount: 450,
        currency: 'SAR',
        purpose: 'Fuel',
        status: CashAdvanceStatus.partiallySettled,
        issuedBy: 'Cashier',
        issuedAt: at,
        createdAt: at,
        settlements: [
          AdvanceSettlement(
            method: AdvanceSettlementMethod.cashReturned,
            amount: 100,
            at: at,
            by: 'Cashier',
          ),
          AdvanceSettlement(
            method: AdvanceSettlementMethod.spent,
            amount: 50,
            at: at,
            by: 'Cashier',
          ),
          AdvanceSettlement(
            method: AdvanceSettlementMethod.salary,
            amount: 200,
            at: at,
            by: 'Finance',
            salaryPaymentId: '2026-11_emp1',
            salaryPeriod: '2026-11',
          ),
        ],
      );
      expect(a.settledDirect, 150);
      expect(a.settledBySalary, 200);
      expect(a.unrecordedSettled, 100);
    });

    test('settlements survive a JSON round trip', () {
      final a = CashAdvanceModel(
        id: 'a1',
        fundAccountId: 'acc1',
        employeeId: 'emp1',
        employeeName: 'Ali',
        amount: 300,
        settledAmount: 300,
        currency: 'SAR',
        purpose: 'Fuel',
        status: CashAdvanceStatus.settled,
        issuedBy: 'Cashier',
        issuedAt: at,
        createdAt: at,
        settlements: [
          AdvanceSettlement(
            method: AdvanceSettlementMethod.salary,
            amount: 300,
            at: at,
            by: 'Finance',
            salaryPaymentId: 'trip_2026-11_emp1',
            salaryPeriod: '2026-11',
            isTripPayment: true,
          ),
        ],
      );
      final back = CashAdvanceModel.fromJson(a.toJson());
      expect(back.settlements, a.settlements);
      expect(back.settlements.single.isTripPayment, isTrue);
      expect(back.unrecordedSettled, 0);
    });

    test('older advances without settlements read as unrecorded', () {
      final json = CashAdvanceModel(
        id: 'a1',
        fundAccountId: 'acc1',
        employeeId: 'emp1',
        employeeName: 'Ali',
        amount: 300,
        settledAmount: 300,
        currency: 'SAR',
        purpose: 'Fuel',
        status: CashAdvanceStatus.settled,
        issuedBy: 'Cashier',
        issuedAt: at,
        createdAt: at,
      ).toJson()
        ..remove('settlements');
      final back = CashAdvanceModel.fromJson(json);
      expect(back.settlements, isEmpty);
      expect(back.unrecordedSettled, 300);
    });
  });
}
