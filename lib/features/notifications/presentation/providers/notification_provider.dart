import 'package:intl/intl.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_entity.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_settings_entity.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_settings_entity.dart';
import 'package:xloop_invoice/features/xloop_vault/domain/entities/vault_data.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/usecases/usecase.dart';
import '../../../../core/utils/alert_heading.dart';
import '../../domain/entities/notification_entity.dart';
import '../../domain/usecases/notification_usecases.dart';
import '../../domain/usecases/mark_all_notifications_as_read.dart';
import '../../../employee/domain/usecases/get_employee_expiry_alerts_usecase.dart';
import '../../../vehicle/domain/usecases/get_vehicle_maintenance_alerts_usecase.dart';
import '../../../vehicle/domain/usecases/get_vehicle_expiry_alerts_usecase.dart';
import '../../../vehicle/domain/usecases/get_vehicle_followup_alerts_usecase.dart';
import '../../../vehicle/domain/entities/vehicle_entity.dart';
import '../../../vehicle/domain/entities/maintenance_type_entity.dart';
import '../../../xloop_vault/domain/usecases/get_vault_expiry_alerts_usecase.dart';

class NotificationProvider extends ChangeNotifier {
  final GetNotifications _getNotifications;
  final InsertNotification _insertNotification;
  final MarkNotificationAsRead _markNotificationAsRead;
  final MarkAllNotificationsAsRead _markAllNotificationsAsRead;
  final GetEmployeeExpiryAlertsUseCase _getEmployeeExpiryAlerts;
  final GetVehicleMaintenanceAlertsUseCase _getVehicleMaintenanceAlerts;
  final GetVehicleExpiryAlertsUseCase _getVehicleExpiryAlerts;
  final GetVehicleFollowUpAlertsUseCase _getVehicleFollowUpAlerts;
  final GetVaultExpiryAlertsUseCase _getVaultExpiryAlerts;
  final SharedPreferences _prefs;

  static const String _readVirtualIdsKey = 'read_virtual_notification_ids';

  List<NotificationEntity> _dbNotifications = [];
  List<NotificationEntity> _computedNotifications = [];
  Set<String> _readVirtualIds = {};
  bool _isLoading = false;
  String? _errorMessage;
  StreamSubscription<List<NotificationEntity>>? _subscription;

  NotificationProvider({
    required GetNotifications getNotifications,
    required InsertNotification insertNotification,
    required MarkNotificationAsRead markNotificationAsRead,
    required MarkAllNotificationsAsRead markAllNotificationsAsRead,
    required GetEmployeeExpiryAlertsUseCase getEmployeeExpiryAlerts,
    required GetVehicleMaintenanceAlertsUseCase getVehicleMaintenanceAlerts,
    required GetVehicleExpiryAlertsUseCase getVehicleExpiryAlerts,
    required GetVehicleFollowUpAlertsUseCase getVehicleFollowUpAlerts,
    required GetVaultExpiryAlertsUseCase getVaultExpiryAlerts,
    required SharedPreferences sharedPreferences,
  }) : _getNotifications = getNotifications,
       _insertNotification = insertNotification,
       _markNotificationAsRead = markNotificationAsRead,
       _markAllNotificationsAsRead = markAllNotificationsAsRead,
       _getEmployeeExpiryAlerts = getEmployeeExpiryAlerts,
       _getVehicleMaintenanceAlerts = getVehicleMaintenanceAlerts,
       _getVehicleExpiryAlerts = getVehicleExpiryAlerts,
       _getVehicleFollowUpAlerts = getVehicleFollowUpAlerts,
       _getVaultExpiryAlerts = getVaultExpiryAlerts,
       _prefs = sharedPreferences {
    _init();
  }

  List<NotificationEntity> get notifications => _dbNotifications;
  List<NotificationEntity> get expiryAlerts => _computedNotifications;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  int get unreadCount => _dbNotifications.where((n) => !n.isRead).length + _computedNotifications.where((n) => !n.isRead).length;

  void _init() {
    _setLoading(true);
    // Load read virtual IDs from SharedPreferences
    final storedIds = _prefs.getStringList(_readVirtualIdsKey);
    if (storedIds != null) {
      _readVirtualIds = Set.from(storedIds);
    }

    _subscription = _getNotifications().listen(
      (data) {
        _dbNotifications = List.from(data);
        _dbNotifications.sort((a, b) => b.timestamp.compareTo(a.timestamp));
        _errorMessage = null;
        _setLoading(false);
      },
      onError: (error) {
        _errorMessage = error.toString();
        _setLoading(false);
      },
    );
  }

  /// Extracts an urgency score from a notification message.
  /// Negative values = expired/overdue (more negative = more overdue).
  /// Positive values = upcoming (smaller = sooner).
  /// Returns [double.maxFinite] if no urgency info is found (least urgent).
  double _extractUrgencyScore(NotificationEntity notification) {
    final msg = notification.message;

    // "X days ago" → expired, return negative value
    final daysAgoMatch = RegExp(r'\((\d+)\s+days?\s+ago\)').firstMatch(msg);
    if (daysAgoMatch != null) {
      return -int.parse(daysAgoMatch.group(1)!).toDouble();
    }

    // "X days left" → upcoming, return positive value
    final daysLeftMatch = RegExp(r'\((\d+)\s+days?\s+left\)').firstMatch(msg);
    if (daysLeftMatch != null) {
      return int.parse(daysLeftMatch.group(1)!).toDouble();
    }

    // "X days overdue" → overdue maintenance (date trigger)
    final daysOverdueMatch =
        RegExp(r'(\d+)\s+days?\s+overdue').firstMatch(msg);
    if (daysOverdueMatch != null) {
      return -int.parse(daysOverdueMatch.group(1)!).toDouble();
    }

    // "X km overdue" → overdue maintenance (odometer trigger)
    final kmOverdueMatch = RegExp(r'(\d+)\s+km\s+overdue').firstMatch(msg);
    if (kmOverdueMatch != null) {
      // Normalize km to a comparable scale; use negative for overdue
      return -int.parse(kmOverdueMatch.group(1)!).toDouble();
    }

    // Follow-up alerts or unrecognized patterns — treat as moderate urgency
    return double.maxFinite;
  }

  void _combineAndSort() {
    _computedNotifications.sort((a, b) {
      final scoreA = _extractUrgencyScore(a);
      final scoreB = _extractUrgencyScore(b);
      return scoreA.compareTo(scoreB);
    });
    notifyListeners();
  }

  /// Re-computes employee expiry + vehicle maintenance alerts and merges them
  /// into the notification list. Call this after vehicle/employee data loads.
  /// Returns false when they could not all be computed, so an empty list
  /// doesn't mean there is nothing due.
  Future<bool> refreshAlerts({
    required List<VehicleEntity> vehicles,
    required List<MaintenanceTypeEntity> maintenanceTypes,
    List<EmployeeEntity>? employees,
    EmployeeSettingsEntity? employeeSettings,
    VehicleSettingsEntity? vehicleSettings,
    VaultData? vaultData,
  }) async {
    // Clear previous computed alerts
    _computedNotifications.clear();
    final complete = await _appendComputedAlerts(
      vehicles: vehicles,
      maintenanceTypes: maintenanceTypes,
      employees: employees,
      employeeSettings: employeeSettings,
      vehicleSettings: vehicleSettings,
      vaultData: vaultData,
    );
    _combineAndSort();
    return complete;
  }

  String? _driverNameOf(VehicleEntity vehicle, List<EmployeeEntity>? employees) {
    final driverId = vehicle.currentDriverId;
    if (driverId == null || employees == null) return null;
    for (final e in employees) {
      if (e.id == driverId) {
        final name = e.fullName.trim();
        return name.isEmpty ? null : name;
      }
    }
    return null;
  }

  Future<bool> _appendComputedAlerts({
    required List<VehicleEntity> vehicles,
    required List<MaintenanceTypeEntity> maintenanceTypes,
    List<EmployeeEntity>? employees,
    EmployeeSettingsEntity? employeeSettings,
    VehicleSettingsEntity? vehicleSettings,
    VaultData? vaultData,
  }) async {
    try {
      // ── Employee expiry alerts ──────────────────────────────────────────────
      final expiryAlerts = await _getEmployeeExpiryAlerts(
        localEmployees: employees,
        localSettings: employeeSettings,
      );
      final expiryNotifications = expiryAlerts.map((alert) {
        final id =
            'expiry_${alert.employeeId}_${alert.documentType.replaceAll(' ', '_')}';
        final isExpired = alert.daysUntilExpiry < 0;
        final absDays = alert.daysUntilExpiry.abs();
        final expiryDateStr =
            alert.expiryDate.toLocal().toString().split(' ')[0];
        return NotificationEntity(
          id: id,
          title: alertHeading(
            isExpired
                ? '${alert.documentType} Expired'
                : '${alert.documentType} Expiring Soon',
            alert.employeeName,
          ),
          message: isExpired
              ? '${alert.employeeName}\'s ${alert.documentType} expired on '
                  '$expiryDateStr ($absDays days ago).'
              : '${alert.employeeName}\'s ${alert.documentType} is expiring on '
                  '$expiryDateStr (${alert.daysUntilExpiry} days left).',
          timestamp: DateTime.now(),
          isRead: _readVirtualIds.contains(id),
          type: NotificationType.expiry,
          relatedId: alert.employeeId,
        );
      }).toList();

      _computedNotifications.addAll(expiryNotifications);

      // ── Vehicle maintenance alerts ──────────────────────────────────────────
      final maintenanceAlerts = _getVehicleMaintenanceAlerts(
        vehicles: vehicles,
        maintenanceTypes: maintenanceTypes,
      );
      final maintenanceNotifications = maintenanceAlerts.map((alert) {
        final id =
            'maintenance_${alert.vehicle.id}_${alert.category.replaceAll(' ', '_')}';
        final messageStr = alert.isDateTrigger
            ? '${alert.vehicle.make} ${alert.vehicle.model} '
                '(${alert.vehicle.plateNumber}): due on '
                '${alert.nextServiceDate != null ? DateFormat('MMM dd, yyyy').format(alert.nextServiceDate!) : 'N/A'} — '
                '${alert.daysOverdue ?? 0} days overdue'
            : '${alert.vehicle.make} ${alert.vehicle.model} '
                '(${alert.vehicle.plateNumber}): last serviced at '
                '${alert.lastServiceMileage} km, due at ${alert.nextServiceMileage} km — '
                '${alert.kmOverdue} km overdue (current: ${alert.currentMileage} km)';
        final driverName = _driverNameOf(alert.vehicle, employees);
        final trackedMessage = '$messageStr'
            '${alert.alertId != null ? ' • Alert ID: ${alert.alertId}' : ''}'
            // Without employees loaded the driver is unknown, not absent.
            '${employees != null ? ' • Driver: ${driverName ?? 'No driver assigned'}' : ''}';

        return NotificationEntity(
          id: id,
          title: alertHeading(
            '⚠️ ${alert.category} Overdue',
            vehicleHeadingLabel(
              make: alert.vehicle.make,
              model: alert.vehicle.model,
              plateNumber: alert.vehicle.plateNumber,
            ),
          ),
          message: trackedMessage,
          timestamp: DateTime.now(),
          isRead: _readVirtualIds.contains(id),
          type: NotificationType.expiry, // shows in Action Items section
          relatedId: alert.vehicle.id,
        );
      }).toList();

      _computedNotifications.addAll(maintenanceNotifications);

      // ── Vehicle follow-up alerts ───────────────────────────────────────────
      final followupAlerts = _getVehicleFollowUpAlerts(
        vehicles: vehicles,
      );
      final followupNotifications = followupAlerts.map((alert) {
        final id = 'followup_${alert.vehicle.id}_${alert.record.date.millisecondsSinceEpoch}';
        final targetDateStr = alert.nextServiceDate != null 
            ? alert.nextServiceDate!.toLocal().toString().split(' ')[0]
            : null;
        final targetMileage = alert.nextServiceMileage;
        
        String dueStr = '';
        if (targetDateStr != null && targetMileage != null) {
          dueStr = 'due by $targetDateStr or $targetMileage km';
        } else if (targetDateStr != null) {
          dueStr = 'due by $targetDateStr';
        } else if (targetMileage != null) {
          dueStr = 'due at $targetMileage km';
        }

        return NotificationEntity(
          id: id,
          title: '🔧 Revisit Needed: ${alert.vehicle.plateNumber}',
          message: '${alert.vehicle.make} ${alert.vehicle.model}: '
              'Follow-up needed for "${alert.reason}" ($dueStr).',
          timestamp: DateTime.now(),
          isRead: _readVirtualIds.contains(id),
          type: NotificationType.expiry,
          relatedId: alert.vehicle.id,
        );
      }).toList();

      _computedNotifications.addAll(followupNotifications);

      // ── Vehicle expiry alerts ──────────────────────────────────────────────
      final vehicleExpiryAlerts = await _getVehicleExpiryAlerts(
        localVehicles: vehicles,
        localSettings: vehicleSettings,
        localEmployees: employees,
      );
      final vehicleExpiryNotifications = vehicleExpiryAlerts.map((alert) {
        final docTypeFormatted = alert.documentType.replaceAll(' ', '_');
        final id = alert.documentId != null 
            ? 'v_expiry_${alert.vehicleId}_${docTypeFormatted}_${alert.documentId}'
            : 'v_expiry_${alert.vehicleId}_$docTypeFormatted';
        final isExpired = alert.daysUntilExpiry < 0;
        final absDays = alert.daysUntilExpiry.abs();
        final expiryDateStr =
            alert.expiryDate.toLocal().toString().split(' ')[0];
        
        final holderSuffix = (alert.documentType == 'Tafweed' && alert.driverName != null)
            ? ' (held by ${alert.driverName})'
            : '';

        return NotificationEntity(
          id: id,
          title: alertHeading(
            isExpired
                ? 'Vehicle ${alert.documentType} Expired'
                : 'Vehicle ${alert.documentType} Expiring',
            vehicleHeadingLabel(
              make: alert.make,
              model: alert.model,
              plateNumber: alert.plateNumber,
            ),
          ),
          message: isExpired
              ? 'Vehicle ${alert.plateNumber}\'s ${alert.documentType}$holderSuffix expired on '
                  '$expiryDateStr ($absDays days ago).'
              : 'Vehicle ${alert.plateNumber}\'s ${alert.documentType}$holderSuffix is expiring on '
                  '$expiryDateStr (${alert.daysUntilExpiry} days left).',
          timestamp: DateTime.now(),
          isRead: _readVirtualIds.contains(id),
          type: NotificationType.expiry,
          relatedId: alert.vehicleId,
        );
      }).toList();

      _computedNotifications.addAll(vehicleExpiryNotifications);

      // ── Vault expiry alerts ────────────────────────────────────────────────
      final vaultAlerts = await _getVaultExpiryAlerts(
        localVaultData: vaultData,
      );
      final vaultNotifications = vaultAlerts.map((alert) {
        final id = 'vault_${alert.documentType.replaceAll(' ', '_')}';
        final isExpired = alert.daysUntilExpiry < 0;
        final absDays = alert.daysUntilExpiry.abs();
        final expiryDateStr =
            alert.expiryDate.toLocal().toString().split(' ')[0];
        return NotificationEntity(
          id: id,
          title: isExpired
              ? 'Company ${alert.documentType} Expired'
              : 'Company ${alert.documentType} Alert',
          message: isExpired
              ? 'Company ${alert.documentType} expired on '
                  '$expiryDateStr ($absDays days ago).'
              : 'Company ${alert.documentType} is expiring on '
                  '$expiryDateStr (${alert.daysUntilExpiry} days left).',
          timestamp: DateTime.now(),
          isRead: _readVirtualIds.contains(id),
          type: NotificationType.expiry,
          relatedId: 'vault', // Generic ID for company vault
        );
      }).toList();

      _computedNotifications.addAll(vaultNotifications);
      return true;
    } catch (e) {
      debugPrint('Failed to compute alerts: $e');
      return false;
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  Future<bool> insertNotification(NotificationEntity notification) async {
    final result = await _insertNotification(notification);
    return result.fold((failure) {
      _errorMessage = failure.message;
      notifyListeners();
      return false;
    }, (_) => true);
  }

  bool _isVirtualId(String id) {
    return id.startsWith('expiry_') ||
           id.startsWith('maintenance_') ||
           id.startsWith('v_expiry_') ||
           id.startsWith('vault_') ||
           id.startsWith('followup_');
  }

  Future<bool> markAsRead(String id) async {
    if (_isVirtualId(id)) {
      _readVirtualIds.add(id);
      await _prefs.setStringList(_readVirtualIdsKey, _readVirtualIds.toList());

      // Update in-memory computed notifications
      final index = _computedNotifications.indexWhere((n) => n.id == id);
      if (index != -1) {
        _computedNotifications[index] = _computedNotifications[index].copyWith(
          isRead: true,
        );
        _combineAndSort();
      }
      return true;
    }

    final result = await _markNotificationAsRead(id);
    return result.fold((failure) {
      _errorMessage = failure.message;
      notifyListeners();
      return false;
    }, (_) => true);
  }

  Future<bool> markAllAsRead() async {
    _setLoading(true);

    // 1. Mark all virtual notifications as read
    bool virtualChanged = false;
    for (var n in _computedNotifications) {
      if (!n.isRead) {
        _readVirtualIds.add(n.id);
        virtualChanged = true;
      }
    }

    if (virtualChanged) {
      await _prefs.setStringList(_readVirtualIdsKey, _readVirtualIds.toList());
      _computedNotifications = _computedNotifications
          .map((n) => n.copyWith(isRead: true))
          .toList();
    }

    // 2. Mark all DB notifications as read
    final result = await _markAllNotificationsAsRead(NoParams());

    _setLoading(false);

    return result.fold(
      (failure) {
        _errorMessage = failure.message;
        notifyListeners();
        return false;
      },
      (_) {
        _combineAndSort();
        return true;
      },
    );
  }

  List<NotificationEntity> getNotificationsByRelatedId(String relatedId) {
    return _dbNotifications
        .where((n) => n.relatedId == relatedId && n.type == NotificationType.expiry)
        .toList()
      ..addAll(_computedNotifications.where((n) =>
          n.relatedId == relatedId && n.type == NotificationType.expiry));
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }
}
