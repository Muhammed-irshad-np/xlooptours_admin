import 'package:flutter/material.dart';
import 'package:xloop_invoice/core/utils/app_snack_bar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:google_fonts/google_fonts.dart';
import '../features/vehicle/domain/entities/vehicle_entity.dart';
import '../features/vehicle/domain/entities/vehicle_documents.dart';
import '../features/vehicle/presentation/providers/vehicle_provider.dart';
import '../features/vehicle/presentation/providers/odometer_provider.dart';
import '../features/vehicle/domain/entities/odometer_reading_entity.dart';
import '../features/vehicle/domain/entities/odometer_policy.dart';
import '../features/vehicle/presentation/widgets/maintenance_driver_lookup.dart';
import '../features/auth/presentation/providers/auth_provider.dart';
import '../features/notifications/presentation/providers/notification_provider.dart';
import '../features/employee/presentation/providers/employee_provider.dart';
import '../features/xloop_vault/presentation/providers/vault_provider.dart';
import 'package:xloop_invoice/core/utils/activity_logger.dart';
import '../core/widgets/confirm_save_dialog.dart';
import 'confirm_maintenance_details.dart';

class CompleteFollowUpDialog extends StatefulWidget {
  final VehicleEntity vehicle;
  final MaintenanceRecord record;

  const CompleteFollowUpDialog({
    super.key,
    required this.vehicle,
    required this.record,
  });

  @override
  State<CompleteFollowUpDialog> createState() => _CompleteFollowUpDialogState();
}

class _CompleteFollowUpDialogState extends State<CompleteFollowUpDialog> {
  final _formKey = GlobalKey<FormState>();
  DateTime _selectedDate = DateTime.now();
  late final TextEditingController _dateController;
  late final TextEditingController _odometerController;
  final TextEditingController _costController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  final List<XFile> _pickedFiles = [];
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _dateController = TextEditingController(
      text: DateFormat('MMM dd, yyyy').format(_selectedDate),
    );
    // Deliberately left empty. Pre-filling the expected mileage invites the
    // entrant to accept the number rather than read the cluster, and editing a
    // pre-filled figure in place is how a stray digit slips through unnoticed.
    // The expected value is shown as helper text instead.
    _odometerController = TextEditingController();
  }

  /// The last reading we can validate against, so the entrant sees what the
  /// system already believes before typing over it.
  int? get _lastKnownOdometer => widget.vehicle.currentOdometer;

  String? get _odometerHelperText {
    final last = _lastKnownOdometer;
    final expected = widget.record.nextServiceMileage;
    final parts = <String>[
      if (last != null) 'Last recorded: $last km',
      if (expected != null) 'service due at $expected km',
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  /// Shown, without blocking the save, when the reading is below the last
  /// recorded one — usually a bill that arrived late.
  String? get _odometerWarning {
    final parsed = int.tryParse(_odometerController.text);
    final last = _lastKnownOdometer;
    if (parsed == null || last == null || parsed >= last) return null;
    return '${last - parsed} km below last ($last km)';
  }

  /// A reading a little below the last one is allowed (a late bill) and only
  /// warned about. Further below than [OdometerPolicy.maxServiceKmBelowLast]
  /// is treated as a typo and blocked. Anything subtler is caught downstream
  /// by the plausibility engine when the reading is written to the odometer
  /// log.
  String? _validateOdometer(String? v) {
    if (v == null || v.isEmpty) return 'Required';
    final parsed = int.tryParse(v);
    if (parsed == null) return 'Invalid odometer';

    final last = _lastKnownOdometer;
    if (last != null &&
        last - parsed > OdometerPolicy.maxServiceKmBelowLast) {
      return 'Over ${OdometerPolicy.maxServiceKmBelowLast} km below last '
          '($last km)';
    }
    return null;
  }

  /// Cost is required so it isn't left blank by accident; 0 is accepted when
  /// the work was free.
  String? _validateCost(String? v) {
    final text = v?.trim() ?? '';
    if (text.isEmpty) return 'Required (enter 0 if no cost)';
    if (double.tryParse(text) == null) return 'Invalid';
    return null;
  }

  @override
  void dispose() {
    _dateController.dispose();
    _odometerController.dispose();
    _costController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _selectDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
        _dateController.text = DateFormat('MMM dd, yyyy').format(picked);
      });
    }
  }

  Future<void> _pickFiles() async {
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
            _pickedFiles.add(xFile);
          });
        }
      }
    } catch (e) {
      debugPrint('Error picking files: $e');
    }
  }

  VehicleMaintenance _updateMatchingTypedRecord(
    VehicleMaintenance m,
    MaintenanceRecord oldRecord,
    MaintenanceRecord newRecord,
  ) {
    return m.copyWith(
      engineOil: m.engineOil == oldRecord ? newRecord : m.engineOil,
      gearOil: m.gearOil == oldRecord ? newRecord : m.gearOil,
      housingOil: m.housingOil == oldRecord ? newRecord : m.housingOil,
      tyreChange: m.tyreChange == oldRecord ? newRecord : m.tyreChange,
      batteryChange: m.batteryChange == oldRecord ? newRecord : m.batteryChange,
      brakePads: m.brakePads == oldRecord ? newRecord : m.brakePads,
      airFilter: m.airFilter == oldRecord ? newRecord : m.airFilter,
      acService: m.acService == oldRecord ? newRecord : m.acService,
      wheelAlignment: m.wheelAlignment == oldRecord ? newRecord : m.wheelAlignment,
      sparkPlugs: m.sparkPlugs == oldRecord ? newRecord : m.sparkPlugs,
      coolantFlush: m.coolantFlush == oldRecord ? newRecord : m.coolantFlush,
      wiperBlades: m.wiperBlades == oldRecord ? newRecord : m.wiperBlades,
      timingBelt: m.timingBelt == oldRecord ? newRecord : m.timingBelt,
      transmissionFluid: m.transmissionFluid == oldRecord ? newRecord : m.transmissionFluid,
      brakeFluid: m.brakeFluid == oldRecord ? newRecord : m.brakeFluid,
      fuelFilter: m.fuelFilter == oldRecord ? newRecord : m.fuelFilter,
    );
  }

  Future<void> _saveCompletion() async {
    if (!_formKey.currentState!.validate()) return;

    final confirmed = await showConfirmSaveDialog(
      context: context,
      title: 'Confirm Follow-up Completion',
      entityName:
          '${widget.vehicle.make} ${widget.vehicle.model} (${widget.vehicle.plateNumber})',
      sections: [
        maintenanceConfirmSection(
          title: widget.record.serviceType ?? 'Follow-up',
          date: _selectedDate,
          odometer: _odometerController.text,
          cost: _costController.text,
          notes: _notesController.text,
          files: _pickedFiles.length,
        ),
      ],
    );
    if (confirmed != true || !mounted) return;

    final navigator = Navigator.of(context);
    final notifProvider = context.read<NotificationProvider>();
    final provider = context.read<VehicleProvider>();
    final odometerProvider = context.read<OdometerProvider>();
    final authProvider = context.read<AuthProvider>();

    final user = authProvider.user;
    final email = user?.email;
    final username = (user?.displayName != null && user!.displayName!.isNotEmpty)
        ? user.displayName
        : (email != null && email.contains('@')
            ? email.split('@').first
            : (email ?? 'System'));

    setState(() {
      _isSaving = true;
    });

    try {

      // Upload files
      final List<String> uploadedUrls = [];
      for (int i = 0; i < _pickedFiles.length; i++) {
        final file = _pickedFiles[i];
        final docType = 'followup_completion_${DateTime.now().millisecondsSinceEpoch}_$i';
        final url = await provider.uploadVehicleDocument(file, widget.vehicle.id, docType);
        uploadedUrls.add(url);
      }

      if (!mounted) return;
      final driver = await lookupDriverAt(context, widget.vehicle, _selectedDate);

      final completion = FollowUpCompletion(
        date: _selectedDate,
        mileage: int.parse(_odometerController.text),
        cost: double.tryParse(_costController.text) ?? 0.0,
        notes: _notesController.text.trim().isEmpty ? null : _notesController.text.trim(),
        attachmentUrl: uploadedUrls.isNotEmpty ? uploadedUrls.first : null,
        attachmentUrls: uploadedUrls.isNotEmpty ? uploadedUrls : null,
        performedBy: username,
        driverId: driver.id,
        driverName: driver.name,
      );

      final existingCompletions = List<FollowUpCompletion>.from(widget.record.followUpCompletions ?? []);
      existingCompletions.add(completion);

      final int? totalCount = widget.record.followUpTimesCount;
      final bool isFullyCompleted = totalCount == null || existingCompletions.length >= totalCount;

      int? nextMileage;
      if (!isFullyCompleted && widget.record.followUpIntervalKm != null) {
        nextMileage = completion.mileage + widget.record.followUpIntervalKm!;
      }

      final updatedRecord = widget.record.copyWith(
        followUpCompletions: existingCompletions,
        isFollowUpCompleted: isFullyCompleted,
        nextServiceMileage: nextMileage,
      );

      // The odometer is no longer written here. This dialog used to take
      // max(entered, current), which silently swallowed a too-low entry and
      // bypassed every plausibility check. The service mileage now goes into
      // the odometer log like any other reading, and the vehicle's derived
      // odometer is refreshed from there.
      //
      // Applied to the stored copy, not widget.vehicle: a page loaded earlier
      // would otherwise write back its old list and lose records added since.
      final updatedVehicle = await provider.modifyVehicle(widget.vehicle.id, (latest) {
        final history = latest.maintenanceHistory ?? const <MaintenanceRecord>[];
        if (!history.contains(widget.record)) {
          throw StateError(
            'This maintenance record was changed or removed by someone else. '
            'Refresh the page and try again.',
          );
        }

        final List<MaintenanceRecord> updatedHistory = history.map((r) {
          if (r == widget.record) {
            return updatedRecord;
          }
          return r;
        }).toList();

        final existingMaintenance = latest.maintenance ?? const VehicleMaintenance();
        final updatedMaintenance = _updateMatchingTypedRecord(existingMaintenance, widget.record, updatedRecord);

        return latest.copyWith(
          maintenanceHistory: updatedHistory,
          maintenance: updatedMaintenance,
        );
      });

      // A reading below the vehicle's current odometer is a late bill: it
      // belongs on the maintenance record only, not in the odometer log.
      if (completion.mileage >= (updatedVehicle.currentOdometer ?? 0)) {
        await odometerProvider.recordSilently(
          vehicle: updatedVehicle,
          value: completion.mileage,
          source: OdometerSource.followUp,
          readingAt: _selectedDate,
          enteredByUid: user?.id,
          enteredByName: username,
          note: 'Captured while completing ${widget.record.serviceType}.',
        );
      }

      if (mounted) {
        await ActivityLogger.log(
          context,
          title: 'Follow-up Completed',
          message: 'Follow-up maintenance (${widget.record.serviceType}) completed for vehicle ${widget.vehicle.make} ${widget.vehicle.model} (${widget.vehicle.plateNumber}). Cost: SAR ${completion.cost.toStringAsFixed(2)}, Service Odometer: ${completion.mileage} km, Driver: ${completion.driverName ?? 'No driver assigned'}.',
          relatedId: widget.vehicle.id,
        );
      }

      // Mark the corresponding virtual notification as read and refresh alerts
      final notifId = 'followup_${widget.vehicle.id}_${widget.record.date.millisecondsSinceEpoch}';
      await notifProvider.markAsRead(notifId);
      
      if (mounted) {
        final employeeProvider = context.read<EmployeeProvider>();
        final vaultProvider = context.read<VaultProvider>();
        await notifProvider.refreshAlerts(
          vehicles: provider.vehicles,
          maintenanceTypes: provider.maintenanceTypes,
          employees: employeeProvider.employees,
          employeeSettings: employeeProvider.settings,
          vehicleSettings: provider.settings,
          vaultData: vaultProvider.vaultData,
        );
      }

      if (mounted) {
        navigator.pop(true);
        AppSnackBar.showSuccess(context, 'Follow-up completion logged successfully');
      }
    } catch (e) {
      if (mounted) {
        AppSnackBar.showError(context, 'Failed to save completion: $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final completionsCount = widget.record.followUpCompletions?.length ?? 0;
    final totalCount = widget.record.followUpTimesCount ?? 1;
    final visitIndexStr = '${completionsCount + 1} of $totalCount';

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16.r)),
      child: Container(
        width: 500.w,
        padding: EdgeInsets.all(24.w),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Complete Follow-up (${widget.record.serviceType})',
                style: GoogleFonts.inter(fontSize: 18.sp, fontWeight: FontWeight.bold, color: Colors.blue[800]),
              ),
              SizedBox(height: 4.h),
              Text(
                (widget.record.followUpTimesCount != null && widget.record.followUpIntervalKm != null) 
                    ? 'Logging Visit $visitIndexStr • ${widget.record.followUpReason ?? 'General Follow-up'}'
                    : widget.record.followUpReason ?? 'General Follow-up',
                style: GoogleFonts.inter(fontSize: 13.sp, color: Colors.grey[600]),
              ),
              SizedBox(height: 20.h),
              TextFormField(
                controller: _dateController,
                readOnly: true,
                onTap: () => _selectDate(context),
                decoration: InputDecoration(
                  labelText: 'Completion Date',
                  suffixIcon: const Icon(Icons.calendar_today),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8.r),
                  ),
                ),
              ),
              SizedBox(height: 16.h),
              TextFormField(
                controller: _odometerController,
                decoration: InputDecoration(
                  labelText: 'Odometer Reading',
                  suffixText: 'km',
                  hintText: 'Read it off the cluster',
                  helperText: _odometerWarning ?? _odometerHelperText,
                  helperMaxLines: 3,
                  errorMaxLines: 3,
                  helperStyle: _odometerWarning != null
                      ? const TextStyle(color: Colors.orange)
                      : null,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8.r),
                  ),
                ),
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                // Shows the red "too far below" error while typing, not only
                // after Save is pressed.
                autovalidateMode: AutovalidateMode.onUserInteraction,
                onChanged: (_) => setState(() {}),
                validator: _validateOdometer,
              ),
              SizedBox(height: 16.h),
              TextFormField(
                controller: _costController,
                decoration: InputDecoration(
                  labelText: 'Cost *',
                  prefixText: 'SAR ',
                  helperText: 'Enter 0 if there was no cost',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8.r),
                  ),
                ),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                ],
                validator: _validateCost,
              ),
              SizedBox(height: 16.h),
              TextFormField(
                controller: _notesController,
                decoration: InputDecoration(
                  labelText: 'Notes/Details',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8.r),
                  ),
                ),
                maxLines: 2,
              ),
              SizedBox(height: 16.h),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  OutlinedButton.icon(
                    onPressed: _pickFiles,
                    icon: Icon(Icons.attach_file, size: 18.sp),
                    label: Text(
                      'Attach Receipts',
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
                    child: _pickedFiles.isEmpty
                        ? Padding(
                            padding: EdgeInsets.symmetric(vertical: 8.h),
                            child: Text(
                              'No receipts attached',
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
                            children: _pickedFiles.asMap().entries.map((fileEntry) {
                              final fileIdx = fileEntry.key;
                              final file = fileEntry.value;
                              return InputChip(
                                label: Text(
                                  file.name,
                                  style: TextStyle(fontSize: 12.sp),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                onDeleted: () {
                                  setState(() {
                                    _pickedFiles.removeAt(fileIdx);
                                  });
                                },
                                deleteIconColor: Colors.red[700],
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20.r),
                                  side: BorderSide(color: Colors.grey.shade300),
                                ),
                                backgroundColor: Colors.blue.withValues(alpha: 0.05),
                              );
                            }).toList(),
                          ),
                  ),
                ],
              ),
              SizedBox(height: 24.h),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  SizedBox(width: 16.w),
                  ElevatedButton(
                    onPressed: _isSaving ? null : _saveCompletion,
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
                        : const Text('Save Completion'),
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
