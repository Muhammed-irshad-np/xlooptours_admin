import 'package:flutter/material.dart';
import 'package:xloop_invoice/core/utils/app_snack_bar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:flutter/foundation.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';
import '../features/vehicle/domain/entities/vehicle_entity.dart';
import '../features/vehicle/domain/entities/vehicle_documents.dart';
import '../features/vehicle/domain/entities/shop_entity.dart';
import '../features/vehicle/presentation/providers/vehicle_provider.dart';
import '../features/vehicle/presentation/providers/odometer_provider.dart';
import '../features/vehicle/domain/entities/odometer_reading_entity.dart';
import '../features/vehicle/domain/entities/odometer_policy.dart';
import '../features/vehicle/domain/entities/maintenance_alert_id.dart';
import '../features/vehicle/domain/usecases/get_vehicle_maintenance_alerts_usecase.dart';
import '../features/vehicle/presentation/widgets/maintenance_driver_lookup.dart';
import '../features/auth/presentation/providers/auth_provider.dart';
import '../core/utils/activity_logger.dart';
import '../core/utils/change_diff_helper.dart';
import '../features/vehicle/domain/similar_maintenance.dart';
import '../core/widgets/duplicate_check.dart';
import '../core/widgets/confirm_save_dialog.dart';
import 'confirm_maintenance_details.dart';
import '../core/utils/capitalize_first_letter_formatter.dart';
import '../core/utils/update_dialog_helper.dart';
import '../core/widgets/inline_expense_section.dart';
import '../features/employee/presentation/providers/employee_provider.dart';
import '../features/finance/domain/entities/expense_entity.dart';
import '../features/finance/presentation/providers/finance_provider.dart';
import '../features/finance/presentation/providers/fund_account_provider.dart';
import '../features/finance/presentation/providers/visible_fund_accounts.dart';
import 'searchable_dropdown.dart';
import 'package:xloop_invoice/core/widgets/app_dropdown.dart';

/// Special sentinel IDs for built-in extras that are not part of the
/// Firestore-managed maintenance-type master list.
const String _kCarWashId = '__car_wash__';
const String _kOtherId = '__other__';

class _MaintenanceEntry {
  String? maintenanceTypeId;
  String? selectedShopName;

  /// When [maintenanceTypeId] == [_kOtherId], the user must fill in a custom
  /// name via this controller.
  final TextEditingController customTypeController = TextEditingController();

  DateTime date = DateTime.now();
  final TextEditingController dateController = TextEditingController(
    text: DateFormat('MMM dd, yyyy').format(DateTime.now()),
  );
  final TextEditingController serviceKmController = TextEditingController();
  final TextEditingController costController = TextEditingController();
  final TextEditingController notesController = TextEditingController();
  List<XFile> pickedFiles = [];

  bool isFollowUpRequired = false;
  final TextEditingController followUpReasonController =
      TextEditingController();
  DateTime? followUpDate;
  final TextEditingController followUpDateController = TextEditingController();
  final TextEditingController followUpKmController = TextEditingController();

  DateTime? targetDueDate;
  final TextEditingController targetDueDateController =
      TextEditingController();
  final TextEditingController notificationDaysController =
      TextEditingController(text: '7');

  /// Inline "log this cost to Finance" answers. Reuses [costController] as the
  /// amount, the same way the dashboard maintenance alert does.
  late final InlineExpenseController expense = InlineExpenseController(
    category: UpdateDialogHelper.vehicleExpenseCategory,
    defaultType: 'Maintenance & Repairs',
    amountSource: costController,
  );

  void dispose() {
    expense.dispose();
    customTypeController.dispose();
    dateController.dispose();
    serviceKmController.dispose();
    costController.dispose();
    notesController.dispose();
    followUpReasonController.dispose();
    followUpDateController.dispose();
    followUpKmController.dispose();
    targetDueDateController.dispose();
    notificationDaysController.dispose();
  }
}

class AddMaintenanceRecordDialog extends StatefulWidget {
  final VehicleEntity vehicle;
  final String? initialMaintenanceTypeId;

  const AddMaintenanceRecordDialog({
    super.key,
    required this.vehicle,
    this.initialMaintenanceTypeId,
  });

  @override
  State<AddMaintenanceRecordDialog> createState() =>
      _AddMaintenanceRecordDialogState();
}

class _AddMaintenanceRecordDialogState
    extends State<AddMaintenanceRecordDialog> {
  final _formKey = GlobalKey<FormState>();
  late final List<_MaintenanceEntry> _entries;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _entries = [
      _MaintenanceEntry()..maintenanceTypeId = widget.initialMaintenanceTypeId,
    ];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final provider = context.read<VehicleProvider>();
        provider.fetchAllShops();
        // Normally already loaded at startup; without them the dropdown
        // offers only the built-in Car Wash and Other.
        provider.ensureMaintenanceTypesLoaded();
        // Accounts, expense types and the receipt policy for the
        // "Log cost to Finance" section; Finance may not be visited yet.
        UpdateDialogHelper.primeFinanceForInlineExpense(
          context.read<FinanceProvider>(),
          context.read<FundAccountProvider>(),
        ).then((_) {
          if (mounted) setState(() {});
        });
      }
    });
  }

  Future<void> _showQuickAddShopDialog(_MaintenanceEntry entry) async {
    final nameController = TextEditingController();
    final phoneController = TextEditingController();
    final addressController = TextEditingController();
    final notesController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final createdShop = await showDialog<ShopEntity>(
      context: context,
      builder: (context) {
        bool isSaving = false;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Quick Add Shop'),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        controller: nameController,
                        autofocus: true,
                        decoration: const InputDecoration(
                          labelText: 'Shop / Workshop Name *',
                          hintText: 'e.g. Al-Amana Auto Repair',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.storefront),
                        ),
                        textCapitalization: TextCapitalization.words,
                        inputFormatters: const [CapitalizeFirstLetterFormatter()],
                        validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null,
                      ),
                      SizedBox(height: 12.h),
                      TextFormField(
                        controller: phoneController,
                        decoration: const InputDecoration(
                          labelText: 'Phone Number (Optional)',
                          hintText: 'e.g. 0501234567',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.phone),
                        ),
                        keyboardType: TextInputType.phone,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      ),
                      SizedBox(height: 12.h),
                      TextFormField(
                        controller: addressController,
                        decoration: const InputDecoration(
                          labelText: 'Address / Location (Optional)',
                          hintText: 'e.g. Industrial Area 2, Riyadh',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.location_on),
                        ),
                        textCapitalization: TextCapitalization.sentences,
                      ),
                      SizedBox(height: 12.h),
                      TextFormField(
                        controller: notesController,
                        decoration: const InputDecoration(
                          labelText: 'Notes / Contact Person (Optional)',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.note),
                        ),
                        maxLines: 2,
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: isSaving
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) return;
                          setDialogState(() => isSaving = true);
                          try {
                            final newShop = ShopEntity(
                              id: const Uuid().v4(),
                              name: nameController.text.trim(),
                              phone: phoneController.text.trim().isEmpty
                                  ? null
                                  : phoneController.text.trim(),
                              address: addressController.text.trim().isEmpty
                                  ? null
                                  : addressController.text.trim(),
                              notes: notesController.text.trim().isEmpty
                                  ? null
                                  : notesController.text.trim(),
                              createdAt: DateTime.now(),
                            );
                            await context.read<VehicleProvider>().addShop(newShop);
                            if (context.mounted) {
                              Navigator.pop(context, newShop);
                            }
                          } catch (e) {
                            setDialogState(() => isSaving = false);
                            if (context.mounted) {
                              AppSnackBar.showError(context, 'Failed to add shop: $e');
                            }
                          }
                        },
                  child: isSaving
                      ? SizedBox(
                          width: 16.w,
                          height: 16.w,
                          child: const CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Add & Select'),
                ),
              ],
            );
          },
        );
      },
    );

    nameController.dispose();
    phoneController.dispose();
    addressController.dispose();
    notesController.dispose();

    if (createdShop != null) {
      setState(() {
        entry.selectedShopName = createdShop.name;
      });
    }
  }

  @override
  void dispose() {
    for (var entry in _entries) {
      entry.dispose();
    }
    super.dispose();
  }

  void _addEntry() {
    setState(() {
      _entries.add(_MaintenanceEntry());
    });
  }

  void _removeEntry(int index) {
    setState(() {
      _entries[index].dispose();
      _entries.removeAt(index);
    });
  }

  Future<void> _selectDate(
    BuildContext context,
    _MaintenanceEntry entry,
  ) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: entry.date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null && picked != entry.date) {
      setState(() {
        entry.date = picked;
        entry.dateController.text = DateFormat('MMM dd, yyyy').format(picked);
      });
    }
  }

  Future<void> _selectFollowUpDate(
    BuildContext context,
    _MaintenanceEntry entry,
  ) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate:
          entry.followUpDate ?? DateTime.now().add(const Duration(days: 30)),
      firstDate: DateTime.now(),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() {
        entry.followUpDate = picked;
        entry.followUpDateController.text = DateFormat(
          'MMM dd, yyyy',
        ).format(picked);
      });
    }
  }

  Future<void> _selectTargetDueDate(
    BuildContext context,
    _MaintenanceEntry entry,
  ) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate:
          entry.targetDueDate ?? DateTime.now().add(const Duration(days: 30)),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() {
        entry.targetDueDate = picked;
        entry.targetDueDateController.text = DateFormat(
          'MMM dd, yyyy',
        ).format(picked);
      });
    }
  }

  Future<void> _pickFiles(_MaintenanceEntry entry) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: true,
        type: FileType.custom,
        allowedExtensions: ['jpg', 'png', 'jpeg', 'pdf'],
        withData: kIsWeb,
      );
      if (result != null) {
        for (final platformFile in result.files) {
          XFile xFile;
          if (kIsWeb && platformFile.bytes != null) {
            xFile = XFile.fromData(
              platformFile.bytes!,
              name: platformFile.name,
            );
          } else if (platformFile.path != null) {
            xFile = XFile(platformFile.path!, name: platformFile.name);
          } else {
            continue;
          }
          setState(() {
            entry.pickedFiles.add(xFile);
          });
        }
      }
    } catch (e) {
      debugPrint('Error picking files: $e');
    }
  }

  /// Resolves the human-readable service-type name for a given entry.
  String _resolveTypeName(_MaintenanceEntry entry, VehicleProvider provider) {
    if (entry.maintenanceTypeId == _kCarWashId) return 'Car Wash';
    if (entry.maintenanceTypeId == _kOtherId) {
      return entry.customTypeController.text.trim();
    }
    // Lookup from master list
    final type = provider.maintenanceTypes.firstWhere(
      (t) => t.id == entry.maintenanceTypeId,
      orElse: () => throw StateError('Type not found'),
    );
    return type.name;
  }

  /// Asks before saving a service that is already on this vehicle's record, or
  /// entered twice in this dialog. It only warns: two real jobs can match.
  Future<bool> _confirmNoDuplicates() async {
    final provider = context.read<VehicleProvider>();
    // The list may have records added since this dialog was opened.
    final vehicle =
        provider.vehicles
            .where((v) => v.id == widget.vehicle.id)
            .firstOrNull ??
        widget.vehicle;
    final seen = [...?vehicle.maintenanceHistory];

    for (final entry in _entries) {
      final type = _resolveTypeName(entry, provider);
      final workshop = entry.selectedShopName ?? '';
      // Types tracked by date have no odometer field; the vehicle's own
      // reading is saved for them.
      final byDate = provider.maintenanceTypes.any(
        (t) => t.id == entry.maintenanceTypeId && t.isDateTrigger,
      );
      final odometer = byDate
          ? (widget.vehicle.currentOdometer ?? 0)
          : (int.tryParse(entry.serviceKmController.text) ?? 0);

      final existing = findSimilarMaintenance(
        seen,
        type: type,
        workshop: workshop,
        odometer: odometer,
        date: entry.date,
      );
      if (existing != null) {
        final proceed = await confirmSaveDuplicate(
          context,
          title: 'Maintenance already recorded',
          message:
              '$type on ${DateFormat('dd MMM yyyy').format(existing.date)}'
              '${workshop.isEmpty ? '' : ' at $workshop'}, '
              '${existing.mileage} km'
              '${existing.cost == null ? '' : ', cost ${existing.cost}'}, '
              'is already recorded for this vehicle. '
              'Do you want to add it again?',
        );
        if (!proceed || !mounted) return false;
      }

      seen.add(
        MaintenanceRecord(
          date: entry.date,
          mileage: odometer,
          cost: double.tryParse(entry.costController.text),
          serviceProvider: workshop,
          serviceType: type,
        ),
      );
    }
    return true;
  }

  /// Shows what was entered, to confirm or go back and correct it.
  Future<bool> _confirmDetails() async {
    final types = context.read<VehicleProvider>().maintenanceTypes;
    final vehicle = widget.vehicle;
    final confirmed = await showConfirmSaveDialog(
      context: context,
      title: 'Confirm Maintenance',
      entityName: '${vehicle.make} ${vehicle.model} (${vehicle.plateNumber})',
      sections: [
        for (final entry in _entries)
          () {
            final type = types
                .where((t) => t.id == entry.maintenanceTypeId)
                .firstOrNull;
            // Types tracked by date have a due date and no odometer.
            final byDate = type?.isDateTrigger ?? false;
            return maintenanceConfirmSection(
              title: type?.name ??
                  (entry.maintenanceTypeId == _kCarWashId
                      ? 'Car Wash'
                      : entry.customTypeController.text.trim()),
              date: entry.date,
              odometer: byDate ? null : entry.serviceKmController.text,
              cost: entry.costController.text,
              workshop: entry.selectedShopName,
              notes: entry.notesController.text,
              files: entry.pickedFiles.length,
              nextDueDate: byDate ? entry.targetDueDate : null,
              followUp: entry.isFollowUpRequired,
              followUpReason: entry.followUpReasonController.text,
              followUpDate: entry.followUpDate,
              followUpOdometer: entry.followUpKmController.text,
              logToFinance: entry.expense.enabled,
            );
          }(),
      ],
    );
    return confirmed ?? false;
  }

  Future<void> _saveRecords() async {
    if (!_formKey.currentState!.validate()) return;

    final user = context.read<AuthProvider>().user;
    final email = user?.email;
    final username =
        (user?.displayName != null && user!.displayName!.isNotEmpty)
        ? user.displayName
        : (email != null && email.contains('@')
              ? email.split('@').first
              : (email ?? 'System'));

    // Validate type selection
    for (final entry in _entries) {
      if (entry.maintenanceTypeId == null) {
        AppSnackBar.showWarning(context, 'Please select a maintenance type for all entries.');
        return;
      }
      if (entry.maintenanceTypeId == _kOtherId &&
          entry.customTypeController.text.trim().isEmpty) {
        AppSnackBar.showWarning(context, 'Please enter a name for the custom maintenance type.');
        return;
      }
    }

    // Check every "Log cost to Finance" section before anything is written.
    final financeProvider = context.read<FinanceProvider>();
    final fundAccountProvider = context.read<FundAccountProvider>();
    final employeeProvider = context.read<EmployeeProvider>();
    for (final entry in _entries) {
      final c = entry.expense;
      // A receipt attached to the record also serves as the expense receipt,
      // so it does not have to be attached twice.
      if (c.enabled && c.receipt == null && entry.pickedFiles.isNotEmpty) {
        c.receipt = entry.pickedFiles.first;
      }
      final problem = c.validate(financeProvider.policy);
      if (problem != null) {
        AppSnackBar.showError(context, problem);
        return;
      }
    }

    if (!await _confirmNoDuplicates() || !mounted) return;

    if (!await _confirmDetails() || !mounted) return;

    setState(() {
      _isSaving = true;
    });

    try {
      final provider = context.read<VehicleProvider>();
      final odometerProvider = context.read<OdometerProvider>();

      var recordsToAdd = <({String typeId, MaintenanceRecord record})>[];
      final List<ExpenseEntity> expensesToAdd = [];

      for (int entryIndex = 0; entryIndex < _entries.length; entryIndex++) {
        final entry = _entries[entryIndex];
        final typeName = _resolveTypeName(entry, provider);

        // Upload picked files sequentially
        final List<String> uploadedUrls = [];
        for (
          int fileIndex = 0;
          fileIndex < entry.pickedFiles.length;
          fileIndex++
        ) {
          final file = entry.pickedFiles[fileIndex];
          // Construct unique docType to prevent collision/overwrite in Firebase Storage
          final docType =
              'maintenance_${DateTime.now().millisecondsSinceEpoch}_${entryIndex}_$fileIndex';
          final url = await provider.uploadVehicleDocument(
            file,
            widget.vehicle.id,
            docType,
          );
          uploadedUrls.add(url);
        }

        final primaryUrl = uploadedUrls.isNotEmpty ? uploadedUrls.first : null;

        bool isDateTrigger = false;
        bool raisesAlerts = false;
        int? typeNotificationDays;
        if (entry.maintenanceTypeId != null &&
            entry.maintenanceTypeId != _kCarWashId &&
            entry.maintenanceTypeId != _kOtherId) {
          try {
            final matchType = provider.maintenanceTypes.firstWhere(
              (t) => t.id == entry.maintenanceTypeId,
            );
            isDateTrigger = matchType.isDateTrigger;
            raisesAlerts = !matchType.isNoAlert;
            typeNotificationDays = matchType.notificationDays;
          } catch (_) {}
        }

        // Who had the car on the service date, not who has it now.
        if (!mounted) return;
        final driver = await lookupDriverAt(context, widget.vehicle, entry.date);

        final int currentOdo = isDateTrigger
            ? (widget.vehicle.currentOdometer ?? 0)
            : (int.tryParse(entry.serviceKmController.text) ?? 0);

        DateTime? computedNextDate =
            entry.isFollowUpRequired ? entry.followUpDate : null;

        int? notificationDays;
        if (isDateTrigger) {
          computedNextDate ??= entry.targetDueDate;
          notificationDays =
              int.tryParse(entry.notificationDaysController.text.trim()) ??
                  typeNotificationDays ??
                  7;
        }

        recordsToAdd.add((
          typeId: entry.maintenanceTypeId!,
          record: MaintenanceRecord(
            date: entry.date,
            mileage: currentOdo,
            cost: double.tryParse(entry.costController.text),
            serviceProvider: entry.selectedShopName ?? '',
            notes: entry.notesController.text,
            serviceType: typeName,
            attachmentUrl: primaryUrl,
            attachmentUrls: uploadedUrls.isNotEmpty ? uploadedUrls : null,
            isFollowUpRequired: entry.isFollowUpRequired,
            followUpReason: entry.isFollowUpRequired
                ? entry.followUpReasonController.text.trim()
                : null,
            nextServiceDate: computedNextDate,
            nextServiceMileage: entry.isFollowUpRequired
                ? int.tryParse(entry.followUpKmController.text)
                : null,
            notificationDays: notificationDays,
            isFollowUpCompleted: entry.isFollowUpRequired ? false : null,
            followUpIntervalKm: null,
            followUpTimesCount: null,
            followUpCompletions: entry.isFollowUpRequired ? const [] : null,
            performedBy: username,
            driverId: driver.id,
            driverName: driver.name,
            // Only types that raise alerts open one; Car Wash / Other don't.
            alertId: raisesAlerts ? MaintenanceAlertId.generate() : null,
          ),
        ));

        // Prepared before the vehicle is written, so the only step that can
        // still fail afterwards is the insert itself.
        final expense = await UpdateDialogHelper.prepareInlineExpense(
          entry.expense,
          finance: financeProvider,
          attribution: UpdateDialogHelper.vehicleAttribution(
            widget.vehicle,
            mileageKm: currentOdo > 0 ? currentOdo.toDouble() : null,
          ),
          description:
              '$typeName — ${widget.vehicle.plateNumber}'
              '${(entry.selectedShopName ?? '').isNotEmpty ? " at ${entry.selectedShopName}" : ""}',
          accounts: fundAccountProvider.activeAccounts,
          employees: employeeProvider.employees,
          submitterName: user?.actorLabel ?? username ?? '',
          submitterRole: user?.role.name.toUpperCase() ?? 'USER',
          submitterUserId: user?.id,
        );
        if (expense != null) expensesToAdd.add(expense);
      }

      // What was stored just before this save, for the rollback below.
      VehicleEntity? before;

      final alertsUseCase = GetVehicleMaintenanceAlertsUseCase();

      // Added to the stored copy, not widget.vehicle: a page loaded earlier
      // would otherwise write back its old list and lose records added since.
      final draftRecords = recordsToAdd;
      final updatedVehicle = await provider.modifyVehicle(widget.vehicle.id, (
        latest,
      ) {
        before = latest;
        // Link each service to the alert it replaces, judged against the
        // stored copy: the alert open before the save that this record takes
        // over. A late bill older than the last service takes nothing over.
        recordsToAdd = _linkClosedAlerts(
          draftRecords,
          latest,
          provider,
          alertsUseCase,
        );

        // Append to flat history list
        final List<MaintenanceRecord> updatedHistory = List.from(
          latest.maintenanceHistory ?? [],
        );
        for (final e in recordsToAdd) {
          updatedHistory.add(e.record);
        }

        // Also update the typed VehicleMaintenance fields so the alert checker
        // (GetVehicleMaintenanceAlertsUseCase) can find the latest service record.
        VehicleMaintenance updatedMaintenance =
            latest.maintenance ?? const VehicleMaintenance();
        for (final e in recordsToAdd) {
          updatedMaintenance = _applyTypedRecord(
            updatedMaintenance,
            e.typeId,
            e.record,
          );
        }

        return latest.copyWith(
          maintenanceHistory: updatedHistory,
          maintenance: updatedMaintenance,
        );
      });

      // Keep the two in step: if a cost cannot be recorded, the costs already
      // logged are removed and the service records go back to what they were,
      // rather than silently diverging. Others' changes are kept.
      final inserted = <String>[];
      try {
        for (final expense in expensesToAdd) {
          await financeProvider.insertExpense(expense);
          inserted.add(expense.id);
        }
      } catch (_) {
        for (final id in inserted) {
          try {
            await financeProvider.deleteExpense(id);
          } catch (_) {}
        }
        final added = recordsToAdd.map((e) => e.record).toList();
        final stored = before!;
        await provider.modifyVehicle(
          widget.vehicle.id,
          (latest) => latest.copyWith(
            maintenanceHistory: [
              for (final r
                  in latest.maintenanceHistory ?? const <MaintenanceRecord>[])
                if (!added.contains(r)) r,
            ],
            maintenance: stored.maintenance ?? const VehicleMaintenance(),
          ),
        );
        throw 'Could not log the cost to Finance. Nothing was saved.';
      }

      // Every service mileage typed here is an odometer observation. Logging
      // them gives the plausibility engine a second, independent source to
      // check the weekly readings against — and vice versa.
      var vehicleForOdometer = updatedVehicle;
      for (final e in recordsToAdd) {
        if (e.record.mileage <= 0) continue;
        // A mileage below the vehicle's current odometer is a late bill: it
        // belongs on the maintenance record only, not in the odometer log.
        if (e.record.mileage < (vehicleForOdometer.currentOdometer ?? 0)) {
          continue;
        }
        final result = await odometerProvider.recordSilently(
          vehicle: vehicleForOdometer,
          value: e.record.mileage,
          source: OdometerSource.maintenance,
          readingAt: e.record.date,
          enteredByUid: user?.id,
          enteredByName: username,
          note: 'Captured while logging ${e.record.serviceType}.',
        );
        // Carry the refreshed vehicle forward so several records in one save
        // validate against each other rather than against a stale odometer.
        vehicleForOdometer = result?.updatedVehicle ?? vehicleForOdometer;
      }

      if (mounted) {
        await ActivityLogger.log(
          context,
          title: 'Maintenance Added',
          message: ChangeDiffHelper.describeMaintenanceRecords(recordsToAdd, widget.vehicle),
          relatedId: widget.vehicle.id,
        );
      }

      if (mounted) {
        Navigator.pop(context, true);
        AppSnackBar.showSuccess(
          context,
          expensesToAdd.isEmpty
              ? 'Maintenance record(s) added successfully'
              : 'Maintenance record(s) added · expense logged as pending',
        );
      }
    } catch (e) {
      if (mounted) {
        AppSnackBar.showError(context, 'Failed to save records: $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  /// What the system currently believes, shown so the entrant is comparing
  /// against something rather than typing into a vacuum.
  String? get _odometerHelperText {
    final last = widget.vehicle.currentOdometer;
    return last == null ? null : 'Last recorded: $last km';
  }

  /// Shown, without blocking the save, when the service mileage is below the
  /// last recorded reading — usually a bill that arrived late.
  String? _serviceOdometerWarning(String text) {
    final parsed = int.tryParse(text);
    final last = widget.vehicle.currentOdometer;
    if (parsed == null || last == null || parsed >= last) return null;
    return '${last - parsed} km below last ($last km)';
  }

  /// A service mileage a little below the last reading is allowed (a late
  /// bill) and only warned about. Further below than
  /// [OdometerPolicy.maxServiceKmBelowLast] is treated as a typo and blocked.
  /// Subtler slips are caught by the plausibility engine when the reading
  /// reaches the odometer log, where the full history is available.
  String? _validateServiceOdometer(String? v) =>
      OdometerPolicy.serviceOdometerError(
        v,
        last: widget.vehicle.currentOdometer,
      );

  /// Cost is required so it isn't left blank by accident; 0 is accepted when
  /// the service was free.
  String? _validateCost(String? v) {
    final text = v?.trim() ?? '';
    if (text.isEmpty) return 'Required (enter 0 if no cost)';
    if (double.tryParse(text) == null) return 'Invalid';
    return null;
  }

  /// Sets [MaintenanceRecord.closesAlertId] on each service that takes over
  /// the alert open before this save.
  List<({String typeId, MaintenanceRecord record})> _linkClosedAlerts(
    List<({String typeId, MaintenanceRecord record})> records,
    VehicleEntity latest,
    VehicleProvider provider,
    GetVehicleMaintenanceAlertsUseCase alertsUseCase,
  ) {
    if (records.every((e) => e.record.alertId == null)) return records;

    String? alertIdFor(VehicleEntity v, String? category) {
      if (category == null) return null;
      final c = category.toLowerCase().trim();
      final matches = alertsUseCase(
        vehicles: [v],
        maintenanceTypes: provider.maintenanceTypes,
        includeAll: true,
      ).where((a) => a.category.toLowerCase().trim() == c);
      return matches.isEmpty ? null : matches.first.alertId;
    }

    final after = latest.copyWith(
      maintenanceHistory: [
        ...?latest.maintenanceHistory,
        ...records.map((e) => e.record),
      ],
    );

    return [
      for (final e in records)
        if (e.record.alertId == null)
          e
        else
          () {
            final before = alertIdFor(latest, e.record.serviceType);
            final takesOver =
                alertIdFor(after, e.record.serviceType) == e.record.alertId;
            if (before == null || !takesOver) return e;
            return (
              typeId: e.typeId,
              record: e.record.copyWith(closesAlertId: before),
            );
          }(),
    ];
  }

  /// Maps a [typeId] to the correct named field on [VehicleMaintenance].
  VehicleMaintenance _applyTypedRecord(
    VehicleMaintenance m,
    String typeId,
    MaintenanceRecord record,
  ) {
    final normId = typeId.toLowerCase().replaceAll(' ', '_');
    if (normId == 'engine_oil' ||
        normId == 'engine_oil_&_filter' ||
        normId.contains('engine_oil')) {
      return m.copyWith(engineOil: record);
    }
    switch (typeId) {
      case 'gear_oil':
        return m.copyWith(gearOil: record);
      case 'housing_oil':
        return m.copyWith(housingOil: record);
      case 'tyre_change':
        return m.copyWith(tyreChange: record);
      case 'battery_change':
        return m.copyWith(batteryChange: record);
      case 'brake_pads':
        return m.copyWith(brakePads: record);
      case 'air_filter':
        return m.copyWith(airFilter: record);
      case 'ac_service':
        return m.copyWith(acService: record);
      case 'wheel_alignment':
        return m.copyWith(wheelAlignment: record);
      case 'spark_plugs':
        return m.copyWith(sparkPlugs: record);
      case 'coolant_flush':
        return m.copyWith(coolantFlush: record);
      case 'wiper_blades':
        return m.copyWith(wiperBlades: record);
      case 'timing_belt':
        return m.copyWith(timingBelt: record);
      case 'transmission_fluid':
        return m.copyWith(transmissionFluid: record);
      case 'brake_fluid':
        return m.copyWith(brakeFluid: record);
      case 'fuel_filter':
        return m.copyWith(fuelFilter: record);
      default:
        // Car Wash, Other, or any future ad-hoc types — only stored in flat
        // history, no typed field to update.
        return m;
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<VehicleProvider>();
    final types = provider.maintenanceTypes;

    final screenWidth = MediaQuery.of(context).size.width;
    final dialogWidth = screenWidth > 1200
        ? 1000.w
        : (screenWidth > 800 ? 880.w : screenWidth * 0.92);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16.r)),
      child: Container(
        width: dialogWidth,
        padding: EdgeInsets.all(24.w),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Add Maintenance Record',
                style: TextStyle(fontSize: 20.sp, fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 8.h),
              Text(
                '${widget.vehicle.make} ${widget.vehicle.model} - ${widget.vehicle.plateNumber}',
                style: TextStyle(fontSize: 14.sp, color: Colors.grey[700]),
              ),
              SizedBox(height: 24.h),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _entries.length,
                  separatorBuilder: (context, index) => Divider(height: 32.h),
                  itemBuilder: (context, index) {
                    final entry = _entries[index];
                    final isOther = entry.maintenanceTypeId == _kOtherId;
                    final isDateTriggered = () {
                      if (entry.maintenanceTypeId == null ||
                          entry.maintenanceTypeId == _kCarWashId ||
                          entry.maintenanceTypeId == _kOtherId) {
                        return false;
                      }
                      return types.any(
                        (t) =>
                            t.id == entry.maintenanceTypeId && t.isDateTrigger,
                      );
                    }();

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ── Row 1: Type, Shop, Date ──
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // ---------- Maintenance Type dropdown ----------
                            Expanded(
                              flex: 2,
                              child: SearchableDropdown<String>(
                                value: entry.maintenanceTypeId,
                                labelText: 'Maintenance Type *',
                                searchHint: 'Search maintenance type…',
                                prefixIcon: Icon(Icons.search, size: 18.sp),
                                items: [
                                  // Master types from Firestore, then the built-in extras
                                  ...types.map((t) => t.id),
                                  _kCarWashId,
                                  _kOtherId,
                                ],
                                itemToString: (id) {
                                  if (id == _kCarWashId) return 'Car Wash';
                                  if (id == _kOtherId) return 'Other (Custom)';
                                  for (final t in types) {
                                    if (t.id == id) return t.name;
                                  }
                                  return '';
                                },
                                onChanged: (value) {
                                  setState(() {
                                    entry.maintenanceTypeId = value;
                                    // Clear custom text when switching away
                                    if (value != _kOtherId) {
                                      entry.customTypeController.clear();
                                    }
                                  });
                                },
                                validator: (v) => v == null ? 'Required' : null,
                              ),
                            ),
                            SizedBox(width: 16.w),
                            // ---------- Shop / Workshop dropdown with Quick Add ----------
                            Expanded(
                              flex: 2,
                              child: Consumer<VehicleProvider>(
                                builder: (context, provider, _) {
                                  final shops = provider.shops;
                                  final currentShopName = entry.selectedShopName;
                                  final bool valueInShops = shops.any((s) => s.name == currentShopName);

                                  return AppDropdownFormField<String>(
                                    value: valueInShops ? currentShopName : null,
                                    decoration: InputDecoration(
                                      labelText: 'Shop / Workshop (Optional)',
                                      prefixIcon: Icon(Icons.storefront_outlined, size: 18.sp),
                                      suffixIcon: IconButton(
                                        icon: Icon(Icons.add_circle_outline, color: Colors.blue, size: 20.sp),
                                        tooltip: 'Quick Add Shop',
                                        onPressed: () => _showQuickAddShopDialog(entry),
                                      ),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(8.r),
                                      ),
                                    ),
                                    isExpanded: true,
                                    items: [
                                      ...shops.map((s) {
                                        return DropdownMenuItem(
                                          value: s.name,
                                          child: Text(s.name, overflow: TextOverflow.ellipsis),
                                        );
                                      }),
                                      if (shops.isNotEmpty)
                                        DropdownMenuItem<String>(
                                          enabled: false,
                                          value: null,
                                          child: Divider(height: 1, color: Colors.grey[300]),
                                        ),
                                      DropdownMenuItem<String>(
                                        value: '_quick_add_new_shop_',
                                        child: Row(
                                          children: [
                                            Icon(Icons.add, size: 18.sp, color: Colors.blue),
                                            SizedBox(width: 6.w),
                                            const Text(
                                              '+ Quick Add Shop',
                                              style: TextStyle(color: Colors.blue, fontWeight: FontWeight.bold),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                    onChanged: (value) {
                                      if (value == '_quick_add_new_shop_') {
                                        _showQuickAddShopDialog(entry);
                                      } else {
                                        setState(() {
                                          entry.selectedShopName = value;
                                        });
                                      }
                                    },
                                  );
                                },
                              ),
                            ),
                            SizedBox(width: 16.w),
                            Expanded(
                              flex: 1,
                              child: TextFormField(
                                controller: entry.dateController,
                                readOnly: true,
                                onTap: () => _selectDate(context, entry),
                                decoration: InputDecoration(
                                  labelText: 'Date',
                                  suffixIcon: const Icon(Icons.calendar_today),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8.r),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 16.h),
                        // ── Row 2: Odometer, Cost, Notes, Delete ──
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!isDateTriggered) ...[
                              Expanded(
                                flex: 1,
                                child: TextFormField(
                                  controller: entry.serviceKmController,
                                  decoration: InputDecoration(
                                    labelText: 'Current Odometer *',
                                    suffixText: 'km',
                                    helperText: _serviceOdometerWarning(
                                          entry.serviceKmController.text,
                                        ) ??
                                        _odometerHelperText,
                                    helperMaxLines: 3,
                                    errorMaxLines: 3,
                                    helperStyle:
                                        _serviceOdometerWarning(
                                              entry.serviceKmController.text,
                                            ) !=
                                            null
                                        ? const TextStyle(color: Colors.orange)
                                        : null,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(8.r),
                                    ),
                                  ),
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                  ],
                                  // Shows the red "too far below" error while
                                  // typing, not only after Save is pressed.
                                  autovalidateMode:
                                      AutovalidateMode.onUserInteraction,
                                  onChanged: (_) => setState(() {}),
                                  validator: _validateServiceOdometer,
                                ),
                              ),
                              SizedBox(width: 16.w),
                            ],
                            Expanded(
                              flex: 1,
                              child: TextFormField(
                                controller: entry.costController,
                                decoration: InputDecoration(
                                  labelText: 'Cost *',
                                  prefixText: 'SAR ',
                                  helperText: 'Enter 0 if there was no cost',
                                  helperMaxLines: 2,
                                  errorMaxLines: 2,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8.r),
                                  ),
                                ),
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                inputFormatters: [
                                  FilteringTextInputFormatter.allow(
                                    RegExp(r'^\d*\.?\d*'),
                                  ),
                                ],
                                validator: _validateCost,
                                // The Finance section below reads this amount.
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                            SizedBox(width: 16.w),
                            Expanded(
                              flex: 2,
                              child: TextFormField(
                                controller: entry.notesController,
                                decoration: InputDecoration(
                                  labelText: 'Notes / Remarks (Optional)',
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8.r),
                                  ),
                                ),
                              ),
                            ),
                            if (_entries.length > 1)
                              Padding(
                                padding: EdgeInsets.only(left: 12.w, top: 8.h),
                                child: IconButton(
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    color: Colors.red,
                                  ),
                                  onPressed: () => _removeEntry(index),
                                  tooltip: 'Remove Entry',
                                ),
                              ),
                          ],
                        ),

                        // ── "Other" custom type text field ──
                        if (isOther) ...[
                          SizedBox(height: 12.h),
                          Row(
                            children: [
                              SizedBox(width: 8.w),
                              Icon(
                                Icons.subdirectory_arrow_right_rounded,
                                size: 20.sp,
                                color: Colors.deepPurple[300],
                              ),
                              SizedBox(width: 8.w),
                              SizedBox(
                                width: 320.w,
                                child: TextFormField(
                                  controller: entry.customTypeController,
                                  autofocus: true,
                                  decoration: InputDecoration(
                                    labelText: 'Enter maintenance type name',
                                    hintText: 'e.g. Windshield Replacement',
                                    prefixIcon: Icon(
                                      Icons.label_outline,
                                      size: 18.sp,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(8.r),
                                    ),
                                    filled: true,
                                    fillColor: Colors.deepPurple.withValues(
                                      alpha: 0.03,
                                    ),
                                  ),
                                  textCapitalization: TextCapitalization.words,
                                  validator: (v) {
                                    if (entry.maintenanceTypeId == _kOtherId &&
                                        (v == null || v.trim().isEmpty)) {
                                      return 'Please enter a type name';
                                    }
                                    return null;
                                  },
                                ),
                              ),
                            ],
                          ),
                        ],

                        // ── Date Trigger Next Due Date selection ──
                        if (isDateTriggered) ...[
                          SizedBox(height: 12.h),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(width: 8.w),
                              Icon(
                                Icons.event_outlined,
                                size: 20.sp,
                                color: Colors.blue[600],
                              ),
                              SizedBox(width: 8.w),
                              SizedBox(
                                width: 320.w,
                                child: TextFormField(
                                  controller: entry.targetDueDateController,
                                  readOnly: true,
                                  onTap: () =>
                                      _selectTargetDueDate(context, entry),
                                  decoration: InputDecoration(
                                    labelText: 'Next Service / Target Due Date *',
                                    hintText:
                                        'Select date when next service is due',
                                    suffixIcon: const Icon(Icons.calendar_today),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(8.r),
                                    ),
                                    filled: true,
                                    fillColor: Colors.blue.withValues(
                                      alpha: 0.03,
                                    ),
                                  ),
                                  validator: (v) {
                                    if (isDateTriggered &&
                                        (v == null || v.isEmpty)) {
                                      return 'Please select a Target Due Date';
                                    }
                                    return null;
                                  },
                                ),
                              ),
                              SizedBox(width: 16.w),
                              SizedBox(
                                width: 220.w,
                                child: TextFormField(
                                  controller: entry.notificationDaysController,
                                  decoration: InputDecoration(
                                    labelText: 'Alert Days Before Due Date',
                                    hintText: 'e.g. 7',
                                    suffixText: 'days',
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(8.r),
                                    ),
                                    filled: true,
                                    fillColor: Colors.blue.withValues(
                                      alpha: 0.03,
                                    ),
                                  ),
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                  ],
                                  validator: (v) {
                                    if (isDateTriggered) {
                                      if (v == null || v.trim().isEmpty) {
                                        return 'Required';
                                      }
                                      if (int.tryParse(v.trim()) == null) {
                                        return 'Invalid number';
                                      }
                                    }
                                    return null;
                                  },
                                ),
                              ),
                            ],
                          ),
                        ],

                        // ── Checkbox for Follow-up / Revisit ──
                        SizedBox(height: 12.h),
                        Row(
                          children: [
                            Checkbox(
                              value: entry.isFollowUpRequired,
                              onChanged: (val) {
                                setState(() {
                                  entry.isFollowUpRequired = val ?? false;
                                });
                              },
                            ),
                            Text(
                              'Requires Follow-up / Revisit (Recommended by mechanic/workshop)',
                              style: TextStyle(
                                fontSize: 14.sp,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),

                        if (entry.isFollowUpRequired) ...[
                          SizedBox(height: 12.h),
                          Row(
                            children: [
                              SizedBox(width: 8.w),
                              Expanded(
                                child: TextFormField(
                                  controller: entry.followUpReasonController,
                                  decoration: InputDecoration(
                                    labelText: 'Follow-up Reason',
                                    hintText:
                                        'e.g. Recheck brake pads, leak inspection',
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(8.r),
                                    ),
                                  ),
                                  validator: (v) {
                                    if (entry.isFollowUpRequired &&
                                        (v == null || v.trim().isEmpty)) {
                                      return 'Reason is required';
                                    }
                                    return null;
                                  },
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 12.h),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(width: 8.w),
                              Expanded(
                                child: TextFormField(
                                  controller: entry.followUpDateController,
                                  readOnly: true,
                                  onTap: () =>
                                      _selectFollowUpDate(context, entry),
                                  decoration: InputDecoration(
                                    labelText: 'Follow-up Date (Optional)',
                                    suffixIcon: const Icon(
                                      Icons.calendar_today,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(8.r),
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(width: 16.w),
                              Expanded(
                                child: TextFormField(
                                  controller: entry.followUpKmController,
                                  decoration: InputDecoration(
                                    labelText: 'Follow-up Odometer (Optional)',
                                    suffixText: 'km',
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(8.r),
                                    ),
                                  ),
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                  ],
                                  validator: (v) {
                                    if (entry.isFollowUpRequired &&
                                        (v != null && v.isNotEmpty) &&
                                        int.tryParse(v) == null) {
                                      return 'Invalid number';
                                    }
                                    return null;
                                  },
                                ),
                              ),
                            ],
                          ),
                        ],

                        // ── File attachments ──
                        SizedBox(height: 12.h),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(width: 8.w),
                            OutlinedButton.icon(
                              onPressed: () => _pickFiles(entry),
                              icon: Icon(Icons.attach_file, size: 18.sp),
                              label: Text(
                                'Attach Receipt/Document',
                                style: TextStyle(fontSize: 13.sp),
                              ),
                              style: OutlinedButton.styleFrom(
                                side: BorderSide(color: Colors.blue.shade300),
                                foregroundColor: Colors.blue.shade700,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8.r),
                                ),
                                padding: EdgeInsets.symmetric(
                                  horizontal: 12.w,
                                  vertical: 10.h,
                                ),
                              ),
                            ),
                            SizedBox(width: 16.w),
                            Expanded(
                              child: entry.pickedFiles.isEmpty
                                  ? Padding(
                                      padding: EdgeInsets.symmetric(
                                        vertical: 8.h,
                                      ),
                                      child: Text(
                                        'No documents attached',
                                        style: TextStyle(
                                          fontSize: 13.sp,
                                          color: Colors.grey[500],
                                          fontStyle: FontStyle.italic,
                                        ),
                                      ),
                                    )
                                  : Wrap(
                                      spacing: 8.w,
                                      runSpacing: 8.h,
                                      children: entry.pickedFiles
                                          .asMap()
                                          .entries
                                          .map((fileEntry) {
                                            final fileIdx = fileEntry.key;
                                            final file = fileEntry.value;
                                            return InputChip(
                                              label: Text(
                                                file.name,
                                                style: TextStyle(
                                                  fontSize: 12.sp,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              onDeleted: () {
                                                setState(() {
                                                  entry.pickedFiles.removeAt(
                                                    fileIdx,
                                                  );
                                                });
                                              },
                                              deleteIconColor: Colors.red[700],
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(20.r),
                                                side: BorderSide(
                                                  color: Colors.grey.shade300,
                                                ),
                                              ),
                                              backgroundColor: Colors.blue
                                                  .withValues(alpha: 0.05),
                                            );
                                          })
                                          .toList(),
                                    ),
                            ),
                          ],
                        ),

                        // ── Log this service cost to Finance ──
                        InlineExpenseSection(
                          controller: entry.expense,
                          attribution: UpdateDialogHelper.vehicleAttribution(
                            widget.vehicle,
                            mileageKm: double.tryParse(
                              entry.serviceKmController.text,
                            ),
                          ),
                          enableLabel: 'Log service cost to Finance',
                          submitterLabel:
                              context.read<AuthProvider>().user?.actorLabel ??
                              'You',
                          // Only accounts this user is assigned to.
                          accounts: context.visibleFundAccounts(listen: true),
                          employees: context.read<EmployeeProvider>().employees,
                          typeOptions: UpdateDialogHelper.expenseTypeOptions(
                            context.read<FinanceProvider>(),
                            UpdateDialogHelper.vehicleExpenseCategory,
                            entry.expense.expenseType,
                          ),
                          policy: context.read<FinanceProvider>().policy,
                          isSaving: _isSaving,
                          onChanged: () => setState(() {}),
                        ),
                      ],
                    );
                  },
                ),
              ),
              SizedBox(height: 16.h),
              TextButton.icon(
                onPressed: _addEntry,
                icon: const Icon(Icons.add),
                label: const Text('Add Another Entry'),
              ),
              SizedBox(height: 24.h),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Cancel'),
                  ),
                  SizedBox(width: 16.w),
                  ElevatedButton(
                    onPressed: _isSaving ? null : _saveRecords,
                    style: ElevatedButton.styleFrom(
                      padding: EdgeInsets.symmetric(
                        horizontal: 24.w,
                        vertical: 12.h,
                      ),
                    ),
                    child: _isSaving
                        ? SizedBox(
                            width: 20.w,
                            height: 20.w,
                            child: const CircularProgressIndicator(
                              strokeWidth: 2,
                            ),
                          )
                        : const Text('Save Records'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
