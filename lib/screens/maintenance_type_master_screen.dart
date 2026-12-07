import 'package:flutter/material.dart';
import 'package:xloop_invoice/core/utils/app_snack_bar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:uuid/uuid.dart';
import 'package:provider/provider.dart';

import '../features/vehicle/domain/entities/maintenance_service_type.dart';
import '../features/vehicle/domain/entities/maintenance_type_entity.dart';
import '../features/vehicle/presentation/providers/vehicle_provider.dart';
import '../core/widgets/modern_app_bar.dart';
import '../features/auth/presentation/providers/auth_provider.dart';
import '../core/widgets/confirm_save_dialog.dart';

class MaintenanceTypeMasterScreen extends StatefulWidget {
  const MaintenanceTypeMasterScreen({super.key});

  @override
  State<MaintenanceTypeMasterScreen> createState() =>
      _MaintenanceTypeMasterScreenState();
}

class _MaintenanceTypeMasterScreenState
    extends State<MaintenanceTypeMasterScreen> {
  final ValueNotifier<List<MaintenanceTypeEntity>> _types = ValueNotifier([]);
  final ValueNotifier<bool> _isLoading = ValueNotifier(true);

  /// Trigger filter: 'all', 'odometer', 'date' or 'none' (no alert)
  final ValueNotifier<String> _triggerFilter = ValueNotifier('all');

  static const Map<String, String> _filterLabels = {
    'all': 'All',
    'odometer': 'Odometer',
    'date': 'Date',
    'none': 'No Alert',
  };

  bool _matchesFilter(MaintenanceTypeEntity type) {
    switch (_triggerFilter.value) {
      case 'odometer':
        return type.isOdometerTrigger;
      case 'date':
        return type.isDateTrigger;
      case 'none':
        return type.isNoAlert;
      default:
        return true;
    }
  }

  Widget _buildFilterRow(bool noMatches) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: _filterLabels.entries
                .map(
                  (e) => Padding(
                    padding: EdgeInsets.only(right: 8.w),
                    child: ChoiceChip(
                      label: Text(e.value),
                      selected: _triggerFilter.value == e.key,
                      onSelected: (selected) {
                        if (selected) _triggerFilter.value = e.key;
                      },
                    ),
                  ),
                )
                .toList(),
          ),
        ),
        if (noMatches)
          Padding(
            padding: EdgeInsets.only(top: 48.h),
            child: Center(
              child: Text(
                'No maintenance types match this filter',
                style: TextStyle(color: Colors.grey, fontSize: 16.sp),
              ),
            ),
          ),
      ],
    );
  }

  @override
  void initState() {
    super.initState();
    _loadTypes();
  }

  Future<void> _loadTypes() async {
    _isLoading.value = true;
    try {
      if (mounted) {
        await context.read<VehicleProvider>().fetchAllMaintenanceTypes();
        if (!mounted) return;
        _types.value = context.read<VehicleProvider>().maintenanceTypes;
        _isLoading.value = false;
      }
    } catch (e) {
      debugPrint('Error loading maintenance types: $e');
      if (mounted) {
        _isLoading.value = false;
      }
    }
  }

  Future<void> _deleteType(String id) async {
    try {
      if (mounted) {
        await context.read<VehicleProvider>().deleteMaintenanceType(id);
        _loadTypes();
      }
    } catch (e) {
      if (mounted) {
        AppSnackBar.showError(context, 'Error deleting type: $e');
      }
    }
  }

  void _showAddEditDialog({MaintenanceTypeEntity? type}) {
    showDialog(
      context: context,
      builder: (dialogContext) => _AddEditMaintenanceTypeDialog(
        type: type,
        otherTypeNames: _types.value
            .where((t) => t.id != type?.id)
            .map((t) => t.name)
            .toList(),
        onSave: (newType) async {
          final provider = context.read<VehicleProvider>();
          try {
            if (type == null) {
              await provider.addMaintenanceType(newType);
            } else {
              await provider.updateMaintenanceType(newType);
              if (mounted && type.name.trim() != newType.name.trim()) {
                AppSnackBar.showSuccess(
                  context,
                  'Renamed to ${newType.name}. Its maintenance records and alerts were moved over.',
                );
              }
            }
          } catch (e) {
            if (mounted) {
              AppSnackBar.showError(
                context,
                'Could not save maintenance type: ${e is StateError ? e.message : e}',
              );
            }
          }
          _loadTypes();
        },
      ),
    );
  }

  @override
  void dispose() {
    _types.dispose();
    _isLoading.dispose();
    _triggerFilter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isSuperAdmin = context.watch<AuthProvider>().user?.isSuperAdmin ?? false;
    return Scaffold(
      appBar: const ModernAppBar(title: 'Maintenance Types'),
      body: AnimatedBuilder(
        animation: Listenable.merge([_isLoading, _types, _triggerFilter]),
        builder: (context, _) {
          if (_isLoading.value) {
            return const Center(child: CircularProgressIndicator());
          }
          if (_types.value.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.build, size: 64.sp, color: Colors.grey),
                  SizedBox(height: 16.h),
                  Text(
                    'No maintenance types found',
                    style: TextStyle(color: Colors.grey, fontSize: 16.sp),
                  ),
                ],
              ),
            );
          }
          final filtered = _types.value.where(_matchesFilter).toList();
          // Index 0 is the trigger filter row; the types follow it
          return ListView.separated(
            padding: EdgeInsets.all(16.w),
            itemCount: filtered.length + 1,
            separatorBuilder: (context, index) => SizedBox(height: 12.h),
            itemBuilder: (context, index) {
              if (index == 0) return _buildFilterRow(filtered.isEmpty);
              final type = filtered[index - 1];
              return Card(
                child: ListTile(
                  title: Text(
                    type.name,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16.sp,
                    ),
                  ),
                  subtitle: Text(
                    type.isNoAlert
                        ? 'Trigger: No Alert'
                        : type.isDateTrigger
                            ? 'Trigger: Date  |  Alert: ${type.notificationDays ?? 7} days before due date'
                            : 'Trigger: Odometer  |  SUV: ${type.suvIntervalKm} KM  |  Sedan: ${type.sedanIntervalKm} KM',
                    style: TextStyle(color: Colors.grey[600], fontSize: 14.sp),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit, color: Colors.orange),
                        onPressed: () => _showAddEditDialog(type: type),
                        tooltip: 'Edit',
                      ),
                      if (isSuperAdmin)
                        IconButton(
                          icon: const Icon(Icons.delete, color: Colors.red),
                          onPressed: () async {
                          final confirm = await showDialog<bool>(
                            context: context,
                            builder: (c) => AlertDialog(
                              title: const Text('Delete Maintenance Type'),
                              content: Text(
                                'Are you sure you want to delete ${type.name}?',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(c, false),
                                  child: const Text('Cancel'),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.pop(c, true),
                                  child: const Text(
                                    'Delete',
                                    style: TextStyle(color: Colors.red),
                                  ),
                                ),
                              ],
                            ),
                          );
                          if (confirm == true) _deleteType(type.id);
                        },
                        tooltip: 'Delete',
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'addBtnMaint',
        onPressed: () => _showAddEditDialog(),
        label: const Text('Add Type'),
        icon: const Icon(Icons.add),
      ),
    );
  }
}

class _AddEditMaintenanceTypeDialog extends StatefulWidget {
  final MaintenanceTypeEntity? type;

  /// Names of the other maintenance types, to refuse a duplicate name
  final List<String> otherTypeNames;
  final Function(MaintenanceTypeEntity) onSave;

  const _AddEditMaintenanceTypeDialog({
    this.type,
    this.otherTypeNames = const [],
    required this.onSave,
  });

  @override
  State<_AddEditMaintenanceTypeDialog> createState() =>
      _AddEditMaintenanceTypeDialogState();
}

class _AddEditMaintenanceTypeDialogState
    extends State<_AddEditMaintenanceTypeDialog> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late TextEditingController _suvIntervalController;
  late TextEditingController _sedanIntervalController;
  late TextEditingController _notificationDaysController;

  late String _triggerType;

  @override
  void initState() {
    super.initState();
    _triggerType = widget.type?.triggerType ?? 'odometer';
    _nameController = TextEditingController(text: widget.type?.name ?? '');
    _suvIntervalController = TextEditingController(
      text: widget.type?.suvIntervalKm.toString() ?? '5000',
    );
    _sedanIntervalController = TextEditingController(
      text: widget.type?.sedanIntervalKm.toString() ?? '5000',
    );
    _notificationDaysController = TextEditingController(
      text: (widget.type?.notificationDays ?? 7).toString(),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _suvIntervalController.dispose();
    _sedanIntervalController.dispose();
    _notificationDaysController.dispose();
    super.dispose();
  }

  void _save() async {
    if (!_formKey.currentState!.validate()) return;

    final isDate = _triggerType == 'date';
    final isOdometer = _triggerType == 'odometer';

    // Show confirmation dialog with entered details
    final sections = <ConfirmDetailSection>[
      ConfirmDetailSection(
        title: 'Maintenance Type',
        icon: Icons.build_outlined,
        entries: [
          ConfirmDetailEntry(
            label: 'Name',
            value: _nameController.text.trim(),
          ),
          if (widget.type != null &&
              widget.type!.name.trim() != _nameController.text.trim())
            ConfirmDetailEntry(
              label: 'Renamed From',
              value: widget.type!.name,
            ),
          ConfirmDetailEntry(
            label: 'Trigger Type',
            value: isOdometer
                ? 'Odometer (KM)'
                : (isDate ? 'Date Based' : 'No Alert'),
          ),
          if (isOdometer)
            ConfirmDetailEntry(
              label: 'SUV Interval',
              value: '${_suvIntervalController.text.trim()} km',
            ),
          if (isOdometer)
            ConfirmDetailEntry(
              label: 'Sedan Interval',
              value: '${_sedanIntervalController.text.trim()} km',
            ),
          if (isDate)
            ConfirmDetailEntry(
              label: 'Notification Days',
              value: '${_notificationDaysController.text.trim()} days',
            ),
        ],
      ),
    ];

    final confirmed = await showConfirmSaveDialog(
      context: context,
      title: widget.type == null
          ? 'Confirm Add Maintenance Type'
          : 'Confirm Update Maintenance Type',
      entityName: _nameController.text.trim(),
      sections: sections,
    );
    if (confirmed != true) return;

    final newType = MaintenanceTypeEntity(
      id: widget.type?.id ?? const Uuid().v4(),
      name: _nameController.text.trim(),
      triggerType: _triggerType,
      suvIntervalKm: isOdometer
          ? (int.tryParse(_suvIntervalController.text.trim()) ?? 0)
          : 0,
      sedanIntervalKm: isOdometer
          ? (int.tryParse(_sedanIntervalController.text.trim()) ?? 0)
          : 0,
      notificationDays: isDate
          ? (int.tryParse(_notificationDaysController.text.trim()) ?? 7)
          : null,
    );

    if (!mounted) return;
    widget.onSave(newType);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isDateTrigger = _triggerType == 'date';
    final isOdometerTrigger = _triggerType == 'odometer';

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        width: 440,
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.type == null
                    ? 'Add Maintenance Type'
                    : 'Edit Maintenance Type',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Maintenance Name (e.g. Engine Oil Change)',
                  border: OutlineInputBorder(),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Required';
                  final taken = widget.otherTypeNames.any(
                    (n) => MaintenanceServiceType.matches(n, v),
                  );
                  return taken ? 'A maintenance type with this name already exists' : null;
                },
              ),
              const SizedBox(height: 20),
              // --- Trigger Type Selection ---
              const Text(
                'Trigger Type',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      label: const Center(
                        child: Text('Odometer (KM)'),
                      ),
                      selected: _triggerType == 'odometer',
                      onSelected: (selected) {
                        if (selected) {
                          setState(() {
                            _triggerType = 'odometer';
                          });
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ChoiceChip(
                      label: const Center(
                        child: Text('Date'),
                      ),
                      selected: _triggerType == 'date',
                      onSelected: (selected) {
                        if (selected) {
                          setState(() {
                            _triggerType = 'date';
                          });
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ChoiceChip(
                      label: const Center(
                        child: Text('No Alert'),
                      ),
                      selected: _triggerType == 'none',
                      onSelected: (selected) {
                        if (selected) {
                          setState(() {
                            _triggerType = 'none';
                          });
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              if (isOdometerTrigger) ...[
                // --- ODOMETER INPUTS ---
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _suvIntervalController,
                        decoration: const InputDecoration(
                          labelText: 'SUV Interval (KM)',
                          border: OutlineInputBorder(),
                        ),
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        validator: (v) {
                          if (_triggerType == 'odometer') {
                            if (v == null || v.isEmpty) return 'Required';
                            if (int.tryParse(v) == null) return 'Invalid number';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: TextFormField(
                        controller: _sedanIntervalController,
                        decoration: const InputDecoration(
                          labelText: 'Sedan Interval (KM)',
                          border: OutlineInputBorder(),
                        ),
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        validator: (v) {
                          if (_triggerType == 'odometer') {
                            if (v == null || v.isEmpty) return 'Required';
                            if (int.tryParse(v) == null) return 'Invalid number';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
              ] else if (isDateTrigger) ...[
                // --- DATE TRIGGER INPUTS ---
                TextFormField(
                  controller: _notificationDaysController,
                  decoration: const InputDecoration(
                    labelText: 'Alert Interval (Days Before Due Date)',
                    hintText: 'e.g. 7',
                    suffixText: 'days',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  validator: (v) {
                    if (_triggerType == 'date') {
                      if (v == null || v.trim().isEmpty) return 'Required';
                      if (int.tryParse(v.trim()) == null) return 'Invalid number';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.blue.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Colors.blue.withValues(alpha: 0.3),
                    ),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.info_outline, color: Colors.blue, size: 20),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Alerts will be triggered automatically N days before the due date set on the maintenance record.',
                          style: TextStyle(fontSize: 13, color: Colors.blue),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else ...[
                // --- NO ALERT ---
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Colors.grey.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.notifications_off_outlined,
                          color: Colors.grey[700], size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'No KM or date alert will be raised. Use this for one-off maintenance such as a vehicle puncture.',
                          style: TextStyle(fontSize: 13, color: Colors.grey[800]),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 16),
                  ElevatedButton(onPressed: _save, child: const Text('Save')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
