import 'package:flutter/material.dart';
import 'package:xloop_invoice/core/utils/app_snack_bar.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:xloop_invoice/screens/home_pages.dart';
import 'package:xloop_invoice/screens/vehicle_master_screen.dart'; // Added
import 'package:xloop_invoice/screens/all_vehicles_maintenance_history_screen.dart';
import 'package:xloop_invoice/screens/vehicle_detail_screen.dart';
import 'package:provider/provider.dart';
import '../features/auth/presentation/providers/auth_provider.dart';
import '../widgets/add_maintenance_record_dialog.dart';
import '../features/employee/domain/entities/employee_entity.dart';
import '../features/employee/presentation/providers/employee_provider.dart';
import '../features/vehicle/domain/entities/vehicle_entity.dart';
import '../features/vehicle/domain/entities/vehicle_in_use.dart';
import '../features/vehicle/presentation/providers/vehicle_provider.dart';
import '../features/notifications/presentation/providers/notification_provider.dart';
import '../features/xloop_vault/presentation/providers/vault_provider.dart';
import '../core/widgets/modern_app_bar.dart';
import '../core/widgets/modern_tab_bar.dart';
import '../core/widgets/action_items_dialog.dart';
import '../core/utils/activity_logger.dart';

class VehiclesScreen extends StatefulWidget {
  const VehiclesScreen({super.key});

  @override
  State<VehiclesScreen> createState() => _VehiclesScreenState();
}

class _VehiclesScreenState extends State<VehiclesScreen> {
  bool _showInactive = false;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  final ValueNotifier<Map<String, EmployeeEntity>> _driversMap = ValueNotifier(
    {},
  );

  @override
  void dispose() {
    _driversMap.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadData();
    });
  }

  Future<void> _loadData() async {
    try {
      await context.read<VehicleProvider>().fetchAllVehicles();
      if (!mounted) return;
      await context.read<EmployeeProvider>().fetchAllEmployees();
      if (!mounted) return;
      final employees = context.read<EmployeeProvider>().employees;
      final Map<String, EmployeeEntity> driversMap = {
        for (var e in employees) e.id: e,
      };

      if (mounted) {
        _driversMap.value = driversMap;
        final employeeProvider = context.read<EmployeeProvider>();
        final vehicleProvider = context.read<VehicleProvider>();
        final vaultProvider = context.read<VaultProvider>();
        // Refresh alerts whenever data changes
        context.read<NotificationProvider>().refreshAlerts(
          vehicles: vehicleProvider.vehicles,
          maintenanceTypes: vehicleProvider.maintenanceTypes,
          employees: employeeProvider.employees,
          employeeSettings: employeeProvider.settings,
          vehicleSettings: vehicleProvider.settings,
          vaultData: vaultProvider.vaultData,
        );
      }
    } catch (e) {
      debugPrint('Error loading vehicles: \$e');
    }
  }

  static String _normalizePlate(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[\s\-]'), '');

  /// Matches the search text against the vehicle name (make, model and
  /// year), number plate, or the name of any driver holding a current Tafweed.
  bool _matchesSearch(
    VehicleEntity vehicle,
    Map<String, EmployeeEntity> driversMap,
  ) {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return true;

    // Word by word, so "camry 2024" and "2024 camry" find the same vehicle.
    final name = '${vehicle.make} ${vehicle.model} ${vehicle.year}'
        .toLowerCase();
    if (query.split(RegExp(r'\s+')).every(name.contains)) return true;

    final plateQuery = _normalizePlate(query);
    if (plateQuery.isNotEmpty &&
        _normalizePlate(vehicle.plateNumber).contains(plateQuery)) {
      return true;
    }

    for (final tafweed in vehicle.tafweeds ?? const []) {
      final driverName = driversMap[tafweed.driverId]?.fullName;
      if (driverName != null && driverName.toLowerCase().contains(query)) {
        return true;
      }
    }
    return false;
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: EdgeInsets.fromLTRB(16.w, 16.w, 16.w, 0),
      child: TextField(
        controller: _searchController,
        decoration: InputDecoration(
          hintText: 'Search by vehicle name, year, plate or Tafweed driver...',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: _searchQuery.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.clear),
                  tooltip: 'Clear search',
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 12,
          ),
        ),
        onChanged: (val) => setState(() => _searchQuery = val),
      ),
    );
  }

  Future<void> _navigateToAddEdit({VehicleEntity? vehicle}) async {
    final result = await context.push('/vehicles/form', extra: vehicle);
    if (result == true) {
      _loadData();
    }
  }

  Future<void> _showAddMaintenance(VehicleEntity vehicle) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AddMaintenanceRecordDialog(vehicle: vehicle),
    );
    if (result == true) {
      _loadData();
    }
  }

  void _showVehicleInUse(VehicleInUseException reason) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cannot Delete'),
        content: Text(reason.toString()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteVehicle(String id) async {
    final isAdmin = context.read<AuthProvider>().user?.isAdmin ?? false;
    if (!isAdmin) {
      AppSnackBar.showWarning(context, 'Only admins can delete vehicles.');
      return;
    }
    final inUse = context
        .read<VehicleProvider>()
        .vehicles
        .firstWhere((v) => v.id == id)
        .inUseReasons;
    if (inUse.isNotEmpty) {
      _showVehicleInUse(VehicleInUseException(inUse));
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Vehicle'),
        content: const Text('Are you sure you want to delete this vehicle?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      // Find the vehicle to get its details for the log
      final vehicleProvider = context.read<VehicleProvider>();
      final vehicle = vehicleProvider.vehicles.firstWhere((v) => v.id == id);
      
      try {
        await vehicleProvider.deleteVehicle(id);
      } on VehicleInUseException catch (e) {
        if (mounted) _showVehicleInUse(e);
        _loadData();
        return;
      } catch (e) {
        if (mounted) {
          AppSnackBar.showError(context, 'The vehicle was not deleted: $e');
        }
        return;
      }

      if (mounted) {
        AppSnackBar.showSuccess(
          context,
          'Vehicle detail for ${vehicle.make} ${vehicle.model} deleted successfully.',
        );
        await ActivityLogger.log(
          context,
          title: 'Vehicle Deleted',
          message: 'Vehicle ${vehicle.make} ${vehicle.model} (${vehicle.plateNumber}) has been deleted.',
          relatedId: id,
        );
      }
      _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    final vehicleProvider = context.watch<VehicleProvider>();
    final isLoading = vehicleProvider.isLoading;
    final isSuperAdmin = context.watch<AuthProvider>().user?.isSuperAdmin ?? false;
    final vehicles = vehicleProvider.vehicles;

    final filteredVehicles = vehicles.where((v) {
      final isActive = (v.status?.toLowerCase() ?? 'active') == 'active';
      if (_showInactive) return !isActive;
      return isActive;
    }).toList();

    return DefaultTabController(
      length: context.watch<AuthProvider>().user?.isAdmin == true ? 3 : 2,
      child: Scaffold(
        appBar: ModernAppBar(
          title: 'Fleet Management',
          actions: [
            Row(
              children: [
                Text(
                  'Show Inactive',
                  style: TextStyle(fontSize: 10.sp, color: Colors.grey[600]),
                ),
                Transform.scale(
                  scale: 0.7,
                  child: Switch(
                    value: _showInactive,
                    onChanged: (val) {
                      setState(() {
                        _showInactive = val;
                      });
                    },
                  ),
                ),
              ],
            ),
          Padding(
            padding: EdgeInsets.symmetric(vertical: 8.h),
            child: TextButton.icon(
              onPressed: () {
                openHomePage(context, HomePage.vehicleExpiries);
              },
              icon: Icon(Icons.filter_list_alt, size: 16.sp, color: Colors.blue[700]),
              label: Text(
                'Expiry Filter',
                style: TextStyle(
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w600,
                  color: Colors.blue[700],
                ),
              ),
              style: TextButton.styleFrom(
                backgroundColor: Colors.blue.withValues(alpha: 0.08),
                padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8.r),
                ),
              ),
            ),
          ),
            IconButton(
              onPressed: () => _navigateToAddEdit(),
              icon: const Icon(Icons.add_circle_outline, color: Colors.blue),
              tooltip: 'Add Vehicle',
            ),
          ],
          bottom: ModernTabBar(
            tabs: [
              const Tab(text: 'Fleet List'),
              const Tab(text: 'Maintenance History'),
              if (context.watch<AuthProvider>().user?.isAdmin == true) const Tab(text: 'Vehicle Master'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            // Tab 1: Fleet List (Existing UI)
            isLoading
                ? const Center(child: CircularProgressIndicator())
                : Column(
                    children: [
                      if (vehicles.isNotEmpty) _buildSearchBar(),
                      Expanded(
                        child: ValueListenableBuilder<Map<String, EmployeeEntity>>(
                          valueListenable: _driversMap,
                          builder: (context, driversMap, _) {
                            final searchedVehicles = filteredVehicles
                                .where((v) => _matchesSearch(v, driversMap))
                                .toList();

                            if (searchedVehicles.isEmpty) {
                              return Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.directions_car_outlined,
                                      size: 80.sp,
                                      color: Colors.grey,
                                    ),
                                    SizedBox(height: 16.h),
                                    Text(
                                      vehicles.isEmpty
                                          ? 'No vehicles found'
                                          : _searchQuery.trim().isNotEmpty
                                          ? 'No vehicles match your search'
                                          : 'No vehicles match the filter',
                                      style: TextStyle(
                                        color: Colors.grey,
                                        fontSize: 18.sp,
                                      ),
                                    ),
                                    SizedBox(height: 16.h),
                                    if (vehicles.isEmpty)
                                      ElevatedButton(
                                        onPressed: () => _navigateToAddEdit(),
                                        child: const Text('Add Vehicle'),
                                      ),
                                  ],
                                ),
                              );
                            }

                            return ListView.separated(
                              padding: EdgeInsets.all(16.w),
                              itemCount: searchedVehicles.length,
                              separatorBuilder: (context, index) =>
                                  SizedBox(height: 16.h),
                              itemBuilder: (context, index) {
                                final vehicle = searchedVehicles[index];
                                final driver = vehicle.currentDriverId != null
                                    ? driversMap[vehicle.currentDriverId]
                                    : null;

                                return _buildVehicleCard(vehicle, driver);
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ),

            // Tab 2: All Maintenance History
            const AllVehiclesMaintenanceHistoryScreen(),

            // Tab 3: Vehicle Master (Admin Only)
            if (context.watch<AuthProvider>().user?.isAdmin == true) const VehicleMasterScreen(),
          ],
        ),
      ),
    );
  }

  Widget _buildVehicleCard(VehicleEntity vehicle, EmployeeEntity? driver) {
    final isSuperAdmin = context.read<AuthProvider>().user?.isSuperAdmin ?? false;
    return Card(
      child: ListTile(
        leading: Container(
          width: 60.w,
          height: 60.w,
          decoration: BoxDecoration(
            color: Colors.grey[200],
            borderRadius: BorderRadius.circular(8.r),
          ),
          clipBehavior: Clip.antiAlias,
          child: vehicle.imageUrl != null
              ? Image.network(
                  vehicle.imageUrl!,
                  fit: BoxFit.cover,
                  loadingBuilder: (context, child, loadingProgress) {
                    if (loadingProgress == null) return child;
                    return const Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    );
                  },
                  errorBuilder: (context, error, stackTrace) {
                    return Icon(Icons.broken_image, color: Colors.grey[500]);
                  },
                )
              : Icon(Icons.directions_car, color: Colors.grey[500]),
        ),
        title: Text(
          '${vehicle.make} ${vehicle.model} (${vehicle.year})',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16.sp),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(height: 4.h),
            Text('Plate: ${vehicle.plateNumber} • ${vehicle.color}'),
            SizedBox(height: 4.h),
            Row(
              children: [
                Icon(Icons.person, size: 14.sp, color: Colors.blueGrey),
                SizedBox(width: 4.w),
                Flexible(
                  child: Text(
                    driver != null ? driver.fullName : 'No Tafweed Issued',
                    style: TextStyle(
                      color: driver != null ? Colors.black87 : Colors.orange,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                if (driver != null && vehicle.isTafweedExpired) ...[
                  SizedBox(width: 6.w),
                  const Text(
                    'Tafweed Expired',
                    style: TextStyle(
                      color: Colors.red,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ],
            ),
            SizedBox(height: 4.h),
            Row(
              children: [
                Icon(Icons.speed, size: 14.sp, color: Colors.blueGrey),
                SizedBox(width: 4.w),
                Text(
                  'Odometer: ${vehicle.currentOdometer ?? 0} KM',
                  style: TextStyle(
                    color: Colors.black87,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(
                Icons.remove_red_eye_outlined,
                color: Colors.blue,
              ),
              onPressed: () => _showDetails(vehicle),
              tooltip: 'View Details',
            ),
            Consumer<NotificationProvider>(
              builder: (context, provider, _) {
                final alerts = provider.getNotificationsByRelatedId(vehicle.id);
                if (alerts.isEmpty) {
                  return const SizedBox.shrink();
                }

                return IconButton(
                  onPressed: () => ActionItemsDialog.show(
                    context,
                    '${vehicle.make} ${vehicle.model} (${vehicle.plateNumber})',
                    vehicle.id,
                  ),
                  icon: Badge(
                    label: Text(
                      alerts.length.toString(),
                      style: TextStyle(
                        fontSize: 10.sp,
                        color: Colors.white,
                      ),
                    ),
                    backgroundColor: Colors.red,
                    child: Icon(
                      Icons.warning_amber_rounded,
                      color: Colors.red,
                      size: 24.sp,
                    ),
                  ),
                  tooltip: 'Action Items',
                );
              },
            ),
            PopupMenuButton(
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: 'add_maintenance',
                  child: Row(
                    children: [
                      Icon(
                        Icons.build_circle_outlined,
                        size: 20,
                        color: Colors.blueGrey,
                      ),
                      SizedBox(width: 8),
                      Text('Add Maintenance'),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'edit',
                  child: Row(
                    children: [
                      Icon(Icons.edit, size: 20),
                      SizedBox(width: 8),
                      Text('Edit'),
                    ],
                  ),
                ),
                if (isSuperAdmin)
                  const PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(Icons.delete, color: Colors.red, size: 20),
                        SizedBox(width: 8),
                        Text('Delete', style: TextStyle(color: Colors.red)),
                      ],
                    ),
                  ),
              ],
              onSelected: (value) {
                if (value == 'add_maintenance') {
                  _showAddMaintenance(vehicle);
                } else if (value == 'edit') {
                  _navigateToAddEdit(vehicle: vehicle);
                } else if (value == 'delete') {
                  _deleteVehicle(vehicle.id);
                }
              },
            ),
          ],
        ),
        onTap: () => _showDetails(vehicle),
      ),
    );
  }

  void _showDetails(VehicleEntity vehicle) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            VehicleDetailScreen(vehicle: vehicle),
      ),
    );
  }
}
