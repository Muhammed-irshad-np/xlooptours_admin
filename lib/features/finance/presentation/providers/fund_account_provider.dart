import 'package:flutter/foundation.dart';
import 'quiet_refresh.dart';
import '../../../auth/domain/entities/user_entity.dart';
import '../../../employee/domain/entities/employee_entity.dart';
import '../../domain/services/finance_permission_service.dart';
import '../../domain/entities/fund_account_entity.dart';
import '../../domain/entities/fund_account_type_entity.dart';
import '../../domain/entities/fund_transaction_entity.dart';
import '../../domain/entities/post_fund_request.dart';
import '../../domain/usecases/generate_account_code_usecase.dart';
import '../../domain/usecases/get_all_fund_accounts_usecase.dart';
import '../../domain/usecases/insert_fund_account_usecase.dart';
import '../../domain/usecases/update_fund_account_usecase.dart';
import '../../domain/usecases/reorder_fund_accounts_usecase.dart';
import '../../domain/usecases/delete_fund_account_usecase.dart';
import '../../domain/usecases/get_transactions_usecase.dart';
import '../../domain/usecases/get_transaction_by_id_usecase.dart';
import '../../domain/usecases/insert_transaction_usecase.dart';
import '../../domain/usecases/post_fund_movement_usecase.dart';
import '../../domain/usecases/transfer_funds_usecase.dart';
import '../../domain/usecases/get_fund_account_types_usecase.dart';
import '../../domain/usecases/insert_fund_account_type_usecase.dart';
import '../../domain/usecases/update_fund_account_type_usecase.dart';
import '../../domain/usecases/delete_fund_account_type_usecase.dart';

class FundAccountProvider with ChangeNotifier {
  final GetAllFundAccountsUseCase getAllFundAccountsUseCase;
  final InsertFundAccountUseCase insertFundAccountUseCase;
  final UpdateFundAccountUseCase updateFundAccountUseCase;
  final ReorderFundAccountsUseCase reorderFundAccountsUseCase;
  final DeleteFundAccountUseCase deleteFundAccountUseCase;
  final GetTransactionsUseCase getTransactionsUseCase;
  final GetTransactionByIdUseCase getTransactionByIdUseCase;
  final InsertTransactionUseCase insertTransactionUseCase;
  final PostFundMovementUseCase postFundMovementUseCase;
  final TransferFundsUseCase transferFundsUseCase;
  final GenerateAccountCodeUseCase generateAccountCodeUseCase;
  final GetFundAccountTypesUseCase getFundAccountTypesUseCase;
  final InsertFundAccountTypeUseCase insertFundAccountTypeUseCase;
  final UpdateFundAccountTypeUseCase updateFundAccountTypeUseCase;
  final DeleteFundAccountTypeUseCase deleteFundAccountTypeUseCase;

  FundAccountProvider({
    required this.getAllFundAccountsUseCase,
    required this.insertFundAccountUseCase,
    required this.updateFundAccountUseCase,
    required this.reorderFundAccountsUseCase,
    required this.deleteFundAccountUseCase,
    required this.getTransactionsUseCase,
    required this.getTransactionByIdUseCase,
    required this.insertTransactionUseCase,
    required this.postFundMovementUseCase,
    required this.transferFundsUseCase,
    required this.generateAccountCodeUseCase,
    required this.getFundAccountTypesUseCase,
    required this.insertFundAccountTypeUseCase,
    required this.updateFundAccountTypeUseCase,
    required this.deleteFundAccountTypeUseCase,
  });

  List<FundAccountEntity> _accounts = [];
  List<FundAccountTypeEntity> _accountTypes = FundAccountTypeEntity.defaultTypes;
  List<FundTransactionEntity> _transactions = [];
  String? _selectedAccountId;
  bool _isLoading = false;
  bool _isAccountTypesLoading = false;
  bool _isTransactionsLoading = false;
  String? _error;

  List<FundAccountEntity> get accounts => _accounts;
  List<FundAccountEntity> get activeAccounts =>
      _accounts.where((a) => a.isActive).toList();

  /// Active accounts [user] may see: every one for admins, otherwise only the
  /// ones assigned to them, by name or through their role. [employees] gives
  /// the user's current employee name when it has been loaded. Pass
  /// [includeInactive] to also get closed accounts, e.g. to keep their
  /// history visible.
  List<FundAccountEntity> visibleAccountsFor(
    UserEntity? user, {
    List<EmployeeEntity> employees = const [],
    bool includeInactive = false,
  }) {
    String? employeeName;
    final employeeId = user?.employeeId ?? '';
    if (employeeId.isNotEmpty) {
      for (final e in employees) {
        if (e.id == employeeId) {
          employeeName = e.fullName;
          break;
        }
      }
    }
    return (includeInactive ? _accounts : activeAccounts)
        .where((a) => FinancePermissionService.canSeeAccount(
              user: user,
              account: a,
              employeeName: employeeName,
            ))
        .toList();
  }

  List<FundAccountTypeEntity> get accountTypes =>
      _accountTypes.where((t) => t.isActive).toList();
  List<FundAccountTypeEntity> get allAccountTypes => _accountTypes;
  List<FundTransactionEntity> get transactions => _transactions;
  String? get selectedAccountId => _selectedAccountId;
  bool get isLoading => _isLoading;
  bool get isAccountTypesLoading => _isAccountTypesLoading;
  bool get isTransactionsLoading => _isTransactionsLoading;
  String? get error => _error;

  FundAccountEntity? get selectedAccount {
    if (_selectedAccountId == null) return null;
    try {
      return _accounts.firstWhere((a) => a.id == _selectedAccountId);
    } catch (_) {
      return null;
    }
  }

  double get totalBalance =>
      activeAccounts.fold(0.0, (sum, a) => sum + a.currentBalance);

  final _quiet = QuietRefresh();

  /// Reloads accounts, balances, account types and the open account's
  /// ledger without a spinner, after another device changed them.
  Future<void> refreshQuietly() => _quiet.run(() async {
        final results = await Future.wait([
          getAllFundAccountsUseCase(),
          getFundAccountTypesUseCase().catchError(
            (_) => _accountTypes,
          ),
        ]);
        _accounts = _sortedByGridOrder(results[0] as List<FundAccountEntity>);
        final types = results[1] as List<FundAccountTypeEntity>;
        if (types.isNotEmpty) _accountTypes = types;
        final selected = _selectedAccountId;
        if (selected != null) {
          final txs = await getTransactionsUseCase(selected);
          if (_selectedAccountId == selected) {
            _transactions = txs;
            for (final tx in txs) {
              _txByIdCache[tx.id] = tx;
            }
          }
        }
        notifyListeners();
      });

  Future<void> fetchAllAccounts() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final results = await Future.wait([
        getAllFundAccountsUseCase(),
        getFundAccountTypesUseCase().catchError((e) {
          debugPrint('Error fetching account types: $e');
          return FundAccountTypeEntity.defaultTypes;
        }),
      ]);

      _accounts = _sortedByGridOrder(results[0] as List<FundAccountEntity>);
      final types = results[1] as List<FundAccountTypeEntity>;
      if (types.isNotEmpty) {
        _accountTypes = types;
      }
      if (_selectedAccountId != null) {
        await fetchTransactions(_selectedAccountId!);
      }
    } catch (e) {
      _error = e.toString();
      debugPrint('Error fetching fund accounts: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ─── Account Types Management ────────────────────────────────

  Future<void> fetchAccountTypes() async {
    _isAccountTypesLoading = true;
    notifyListeners();

    try {
      final types = await getFundAccountTypesUseCase();
      if (types.isNotEmpty) {
        _accountTypes = types;
      }
    } catch (e) {
      debugPrint('Error loading account types: $e');
    } finally {
      _isAccountTypesLoading = false;
      notifyListeners();
    }
  }

  Future<void> insertAccountType(FundAccountTypeEntity type) async {
    _error = null;
    _accountTypes = [..._accountTypes, type];
    notifyListeners();

    try {
      await insertFundAccountTypeUseCase(type);
    } catch (e) {
      _accountTypes = _accountTypes.where((t) => t.id != type.id).toList();
      _error = e.toString();
      debugPrint('Error inserting account type: $e');
      notifyListeners();
      rethrow;
    }
  }

  Future<void> updateAccountType(FundAccountTypeEntity type) async {
    _error = null;
    final index = _accountTypes.indexWhere((t) => t.id == type.id);
    FundAccountTypeEntity? oldType;

    if (index != -1) {
      oldType = _accountTypes[index];
      _accountTypes[index] = type;
      notifyListeners();
    }

    try {
      await updateFundAccountTypeUseCase(type);
    } catch (e) {
      if (index != -1 && oldType != null) {
        _accountTypes[index] = oldType;
      }
      _error = e.toString();
      debugPrint('Error updating account type: $e');
      notifyListeners();
      rethrow;
    }
  }

  Future<void> deleteAccountType(String id) async {
    _error = null;
    final index = _accountTypes.indexWhere((t) => t.id == id);
    FundAccountTypeEntity? oldType;

    if (index != -1) {
      oldType = _accountTypes[index];
      _accountTypes = _accountTypes.where((t) => t.id != id).toList();
      notifyListeners();
    }

    try {
      await deleteFundAccountTypeUseCase(id);
    } catch (e) {
      if (index != -1 && oldType != null) {
        _accountTypes = [..._accountTypes, oldType];
      }
      _error = e.toString();
      debugPrint('Error deleting account type: $e');
      notifyListeners();
      rethrow;
    }
  }

  /// Generates a unique sequential account code based on account type or prefix.
  String generateUniqueCode(dynamic typeOrPrefix) {
    return generateAccountCodeUseCase(typeOrPrefix, _accounts);
  }

  Future<void> insertAccount(FundAccountEntity account) async {
    _error = null;

    // Guaranteed fallback: If code is missing or duplicate, resolve unique code
    String finalCode = account.code.trim();
    if (finalCode.isEmpty ||
        _accounts.any((a) => a.code.toUpperCase() == finalCode.toUpperCase() && a.id != account.id)) {
      finalCode = generateUniqueCode(account.accountTypeId ?? account.type);
    }

    // Once the grid has been reordered, a new account goes at the end of it.
    final orders = _accounts.map((a) => a.sortOrder).whereType<int>();
    final cleanAccount = account.copyWith(
      code: finalCode,
      sortOrder: account.sortOrder ??
          (orders.isEmpty ? null : orders.reduce((a, b) => a > b ? a : b) + 1),
    );
    _accounts = _sortedByGridOrder([cleanAccount, ..._accounts]);
    notifyListeners();

    try {
      await insertFundAccountUseCase(cleanAccount);
    } catch (e) {
      _accounts = _accounts.where((a) => a.id != cleanAccount.id).toList();
      _error = e.toString();
      debugPrint('Error inserting fund account: $e');
      notifyListeners();
    }
  }

  /// Saved grid order first; accounts never reordered follow, by name.
  static List<FundAccountEntity> _sortedByGridOrder(
    List<FundAccountEntity> accounts,
  ) {
    final sorted = [...accounts];
    sorted.sort((a, b) {
      final ao = a.sortOrder;
      final bo = b.sortOrder;
      if (ao != null && bo != null && ao != bo) return ao.compareTo(bo);
      if (ao != null && bo == null) return -1;
      if (ao == null && bo != null) return 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return sorted;
  }

  /// Moves [movedId] to where [targetId] sits in the grid and saves the new
  /// order for everyone. The list updates straight away and is put back if
  /// the save fails.
  Future<void> moveAccount({
    required String movedId,
    required String targetId,
  }) async {
    if (movedId == targetId) return;
    final from = _accounts.indexWhere((a) => a.id == movedId);
    final to = _accounts.indexWhere((a) => a.id == targetId);
    if (from == -1 || to == -1) return;

    final previous = _accounts;
    final reordered = [..._accounts];
    final moved = reordered.removeAt(from);
    reordered.insert(to, moved);
    _accounts = [
      for (var i = 0; i < reordered.length; i++)
        reordered[i].copyWith(sortOrder: i),
    ];
    _error = null;
    notifyListeners();

    try {
      await reorderFundAccountsUseCase(_accounts.map((a) => a.id).toList());
    } catch (e) {
      _accounts = previous;
      _error = e.toString();
      debugPrint('Error saving fund account order: $e');
      notifyListeners();
    }
  }

  Future<void> updateAccount(FundAccountEntity account) async {
    _error = null;
    final index = _accounts.indexWhere((a) => a.id == account.id);
    FundAccountEntity? oldAccount;

    if (index != -1) {
      oldAccount = _accounts[index];
      _accounts[index] = account;
      notifyListeners();
    }

    try {
      await updateFundAccountUseCase(account);
    } catch (e) {
      if (index != -1 && oldAccount != null) {
        _accounts[index] = oldAccount;
      }
      _error = e.toString();
      debugPrint('Error updating fund account: $e');
      notifyListeners();
    }
  }

  /// Deactivates if history exists; may hard-delete empty accounts only.
  Future<void> deleteAccount(String id) async {
    _error = null;
    final index = _accounts.indexWhere((a) => a.id == id);
    FundAccountEntity? oldAccount;

    if (index != -1) {
      oldAccount = _accounts[index];
      // Soft: mark inactive locally; refresh after.
      _accounts[index] = oldAccount.copyWith(isActive: false);
      if (_selectedAccountId == id) {
        _selectedAccountId = null;
        _transactions = [];
      }
      notifyListeners();
    }

    try {
      await deleteFundAccountUseCase(id);
      await fetchAllAccounts();
    } catch (e) {
      if (index != -1 && oldAccount != null) {
        _accounts[index] = oldAccount;
      }
      _error = e.toString();
      debugPrint('Error deleting fund account: $e');
      notifyListeners();
    }
  }

  void selectAccount(String? accountId) {
    _selectedAccountId = accountId;
    if (accountId != null) {
      fetchTransactions(accountId);
    } else {
      _transactions = [];
      notifyListeners();
    }
  }

  final Map<String, FundTransactionEntity> _txByIdCache = {};

  Future<void> fetchTransactions(String accountId) async {
    _isTransactionsLoading = true;
    _error = null;
    notifyListeners();

    try {
      _transactions = await getTransactionsUseCase(accountId);
      for (final tx in _transactions) {
        _txByIdCache[tx.id] = tx;
      }
    } catch (e) {
      _error = e.toString();
      debugPrint('Error fetching transactions: $e');
    } finally {
      _isTransactionsLoading = false;
      notifyListeners();
    }
  }

  /// Fetches a transaction by ID, checking cache first then loading from database.
  Future<FundTransactionEntity?> getTransactionById(String id) async {
    if (_txByIdCache.containsKey(id)) {
      return _txByIdCache[id];
    }
    final existing = _transactions.where((t) => t.id == id).firstOrNull;
    if (existing != null) {
      _txByIdCache[id] = existing;
      return existing;
    }
    try {
      final tx = await getTransactionByIdUseCase(id);
      if (tx != null) {
        _txByIdCache[id] = tx;
      }
      return tx;
    } catch (e) {
      debugPrint('Error fetching transaction $id: $e');
      return null;
    }
  }

  /// Deposit/withdraw/adjustment with server-side balance math.
  /// [credit] overrides direction when set (required for adjustments).
  Future<void> recordMovement({
    required String fundAccountId,
    required FundTransactionType type,
    required double amountMajor,
    required String currency,
    required String description,
    required String performedBy,
    required String performedByUserId,
    FundBucket bucket = FundBucket.total,
    double? cashDelta,
    double? stcPayDelta,
    bool? credit,
  }) async {
    _error = null;
    try {
      final isCredit = credit ??
          (type == FundTransactionType.deposit ||
              type == FundTransactionType.reversal);
      final tx = await postFundMovementUseCase(
        PostFundRequest(
          fundAccountId: fundAccountId,
          type: type,
          amountMajor: amountMajor,
          currency: currency,
          description: description,
          performedBy: performedBy,
          performedByUserId: performedByUserId,
          bucket: bucket,
          credit: isCredit,
          cashDeltaMajor: cashDelta,
          stcPayDeltaMajor: stcPayDelta,
        ),
      );
      _transactions = [tx, ..._transactions];
      await fetchAllAccounts();
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      debugPrint('Error recording movement: $e');
      notifyListeners();
      rethrow;
    }
  }

  Future<void> transfer({
    required String fromAccountId,
    required String toAccountId,
    required double amountMajor,
    required String currency,
    required String description,
    required String performedBy,
    required String performedByUserId,
    FundBucket fromBucket = FundBucket.total,
    FundBucket toBucket = FundBucket.total,
  }) async {
    _error = null;
    try {
      await transferFundsUseCase(
        fromAccountId: fromAccountId,
        toAccountId: toAccountId,
        amountMajor: amountMajor,
        currency: currency,
        description: description,
        performedBy: performedBy,
        performedByUserId: performedByUserId,
        fromBucket: fromBucket,
        toBucket: toBucket,
      );
      await fetchAllAccounts();
      if (_selectedAccountId != null) {
        await fetchTransactions(_selectedAccountId!);
      }
    } catch (e) {
      _error = e.toString();
      debugPrint('Error transferring: $e');
      notifyListeners();
      rethrow;
    }
  }

  /// Legacy name used by UI — routes to safe post path.
  Future<void> recordTransaction(
    FundTransactionEntity transaction, {
    double? cashDelta,
    double? stcPayDelta,
    String? performedByUserId,
  }) async {
    final isCredit = transaction.type == FundTransactionType.deposit ||
        transaction.type == FundTransactionType.reversal;
    await recordMovement(
      fundAccountId: transaction.fundAccountId,
      type: transaction.type == FundTransactionType.expensePayment
          ? FundTransactionType.withdrawal
          : transaction.type,
      amountMajor: transaction.amount,
      currency: transaction.currency,
      description: transaction.description,
      performedBy: transaction.performedBy,
      performedByUserId: performedByUserId ?? transaction.performedByUserId ?? '',
      bucket: transaction.bucket,
      cashDelta: cashDelta,
      stcPayDelta: stcPayDelta,
    );
    // silence unused if type is withdrawal with isCredit false
    assert(isCredit || !isCredit);
  }

  FundAccountEntity? getAccountById(String id) {
    try {
      return _accounts.firstWhere((a) => a.id == id);
    } catch (_) {
      return null;
    }
  }
}
