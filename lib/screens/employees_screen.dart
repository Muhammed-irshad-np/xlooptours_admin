import 'dart:async';

import 'package:flutter/material.dart';
import 'package:xloop_invoice/core/utils/app_snack_bar.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import '../features/auth/presentation/providers/auth_provider.dart';
import '../features/employee/domain/entities/employee_entity.dart';
import '../features/employee/domain/entities/employee_role_entity.dart';
import '../features/employee/presentation/providers/employee_provider.dart';
import '../features/notifications/presentation/providers/notification_provider.dart';
import '../features/vehicle/presentation/providers/vehicle_provider.dart';
import '../features/xloop_vault/presentation/providers/vault_provider.dart';

import '../widgets/employee_table.dart';
import '../widgets/responsive_layout.dart';
import 'employee_details_screen.dart';
import 'employee_form_screen.dart';
import 'employee_master_screen.dart';
import 'employee_expiry_tracker_screen.dart';
import '../core/widgets/modern_app_bar.dart';
import '../core/widgets/modern_tab_bar.dart';
import '../core/utils/activity_logger.dart';
import 'package:xloop_invoice/core/widgets/app_dropdown.dart';

class EmployeesScreen extends StatefulWidget {
  const EmployeesScreen({super.key});

  @override
  State<EmployeesScreen> createState() => _EmployeesScreenState();
}

class _EmployeesScreenState extends State<EmployeesScreen>
    with TickerProviderStateMixin {
  List<EmployeeEntity> _allEmployees = [];
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  late TabController _tabController;
  late TabController _driverTabController;
  final List<String> _driverSubTabs = const ['All', 'Internal', 'External'];
  bool _isAdmin = false;
  bool _isSuperAdmin = false;

  final ValueNotifier<bool> _isLoading = ValueNotifier<bool>(true);
  // 'Active', 'Inactive' or 'All'
  final ValueNotifier<String> _statusFilter = ValueNotifier<String>('Active');
  final ValueNotifier<List<EmployeeEntity>> _filteredEmployees =
      ValueNotifier<List<EmployeeEntity>>([]);

  final List<String> _tabs = [];

  @override
  void initState() {
    super.initState();
    _isAdmin = context.read<AuthProvider>().user?.isAdmin ?? false;
    _isSuperAdmin = context.read<AuthProvider>().user?.isSuperAdmin ?? false;
    _tabs.addAll([
      'All',
      'Management',
      'Office',
      'Drivers',
      'External',
    ]);
    if (_isAdmin) {
      _tabs.add('Master');
    }
    _tabController = TabController(length: _tabs.length, vsync: this);
    _tabController.addListener(() {
      _filterEmployees();
      if (mounted) setState(() {});
    });
    _driverTabController = TabController(
      length: _driverSubTabs.length,
      vsync: this,
    );
    _driverTabController.addListener(() {
      _filterEmployees();
      if (mounted) setState(() {});
    });
    _employeeProvider = context.read<EmployeeProvider>()
      ..addListener(_onEmployeesChanged);
    _loadEmployees();
  }

  late final EmployeeProvider _employeeProvider;

  /// The table shows a filtered copy of the provider's list, so an edit made
  /// elsewhere (e.g. a document updated from Action Items) would otherwise
  /// leave the old employee in the row until the next reload. Opening Edit on
  /// that stale row then saved the old document dates back over the new ones.
  void _onEmployeesChanged() {
    if (!mounted || _isLoading.value) return;
    _allEmployees = _employeeProvider.employees;
    _filterEmployees();
  }

  /// The provider's current copy of [employee], so Edit and View never open
  /// with data that changed after the table was built.
  EmployeeEntity _latest(EmployeeEntity employee) {
    for (final e in _employeeProvider.employees) {
      if (e.id == employee.id) return e;
    }
    return employee;
  }

  @override
  void dispose() {
    _employeeProvider.removeListener(_onEmployeesChanged);
    _tabController.dispose();
    _driverTabController.dispose();
    _isLoading.dispose();
    _statusFilter.dispose();
    _filteredEmployees.dispose();
    _searchController.dispose();

    super.dispose();
  }

  Future<void> _loadEmployees() async {
    _isLoading.value = true;
    try {
      if (mounted) {
        final provider = context.read<EmployeeProvider>();
        await Future.wait([
          provider.fetchAllEmployees(),
          // Roles only drive the Management/Office tabs; don't fail the list.
          provider.fetchEmployeeRoles().catchError((_) {}),
        ]);
      }
      _allEmployees = context.read<EmployeeProvider>().employees;
      _isLoading.value = false;

      _filterEmployees();
      unawaited(_refreshAlerts());
    } catch (e) {
      if (mounted) {
        _isLoading.value = false;
        AppSnackBar.showError(context, 'Error loading employees: $e');
      }
    }
  }

  /// The warning icon in the table reads computed alerts from
  /// [NotificationProvider], which the dashboard normally builds. On a
  /// browser refresh straight onto this screen nothing has built them yet,
  /// so load whatever is missing and rebuild them here.
  Future<void> _refreshAlerts() async {
    final employeeProvider = context.read<EmployeeProvider>();
    final vehicleProvider = context.read<VehicleProvider>();
    final vaultProvider = context.read<VaultProvider>();
    final notificationProvider = context.read<NotificationProvider>();
    try {
      await Future.wait<void>([
        if (employeeProvider.settings == null)
          employeeProvider.fetchEmployeeSettings(),
        if (vehicleProvider.vehicles.isEmpty) vehicleProvider.fetchAllVehicles(),
        vehicleProvider.ensureMaintenanceTypesLoaded(),
        if (vehicleProvider.settings == null)
          vehicleProvider.fetchVehicleSettings(),
        if (vaultProvider.vaultData == null) vaultProvider.loadVaultData(),
      ]);
      if (!mounted) return;
      await notificationProvider.refreshAlerts(
        vehicles: vehicleProvider.vehicles,
        maintenanceTypes: vehicleProvider.maintenanceTypes,
        employees: employeeProvider.employees,
        employeeSettings: employeeProvider.settings,
        vehicleSettings: vehicleProvider.settings,
        vaultData: vaultProvider.vaultData,
      );
    } catch (e) {
      debugPrint('Error refreshing employee alerts: $e');
    }
  }

  void _filterEmployees() {
    List<EmployeeEntity> temp = _allEmployees;

    // 1. Filter by Active/Inactive
    if (_statusFilter.value == 'Active') {
      temp = temp.where((e) => e.isActive).toList();
    } else if (_statusFilter.value == 'Inactive') {
      temp = temp.where((e) => !e.isActive).toList();
    }

    // 2. Filter by Search
    if (_searchQuery.isNotEmpty) {
      temp = temp
          .where(
            (e) =>
                e.fullName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
                (e.employeeCode ?? '')
                    .toLowerCase()
                    .contains(_searchQuery.toLowerCase()) ||
                e.phoneNumber.contains(_searchQuery) ||
                (e.externalVehicle?.plateNumber ?? '')
                    .toLowerCase()
                    .contains(_searchQuery.toLowerCase()),
          )
          .toList();
    }

    // 3. Filter by Tab (Role)
    if (_tabController.index != 0) {
      // 0 is All
      String selectedTab = _tabs[_tabController.index];
      if (selectedTab == EmployeeRoleCategory.management ||
          selectedTab == EmployeeRoleCategory.office) {
        // Grouping comes from each role's group in the Employee Roles master.
        final positions = context
            .read<EmployeeProvider>()
            .roles
            .where((r) => r.category == selectedTab)
            .map((r) => r.name)
            .toSet();
        temp = temp.where((e) => positions.contains(e.position)).toList();
      } else if (selectedTab == 'Drivers') {
        final subTab = _driverSubTabs[_driverTabController.index];
        if (subTab == 'Internal') {
          temp = temp.where((e) => e.isDriver && e.isInternal).toList();
        } else if (subTab == 'External') {
          temp = temp.where((e) => e.isDriver && e.isExternal).toList();
        } else {
          // 'All'
          temp = temp.where((e) => e.isDriver).toList();
        }
      } else if (selectedTab == 'External') {
        temp = temp.where((e) => e.isExternal).toList();
      }
    }

    _filteredEmployees.value = List.from(temp);
  }

  Future<void> _navigateToForm(EmployeeEntity? employee) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => EmployeeFormScreen(
          employee: employee == null ? null : _latest(employee),
        ),
      ),
    );

    if (result != null) {
      _loadEmployees();
    }
  }

  Future<void> _deleteEmployee(EmployeeEntity employee) async {
    if (!_isSuperAdmin) {
      AppSnackBar.showWarning(context, 'Only Super Admins can delete employees.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Employee'),
        content: Text('Are you sure you want to delete ${employee.fullName}?'),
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
      try {
        await context.read<EmployeeProvider>().deleteEmployee(employee.id);
        if (mounted) {
          AppSnackBar.showSuccess(context, 'Employee deleted successfully');
          await ActivityLogger.log(
            context,
            title: 'Employee Deleted',
            message: 'Employee ${employee.fullName} has been deleted.',
            relatedId: employee.id,
          );
        }
      } catch (e) {
        if (mounted) {
          AppSnackBar.showError(context, 'Error deleting employee: $e');
        }
      }
      _loadEmployees();
    }
  }

  Future<void> _toggleStatus(EmployeeEntity employee, bool isActive) async {
    final updatedEmployee = employee.copyWith(isActive: isActive);
    if (mounted) {
      try {
        await context.read<EmployeeProvider>().updateEmployee(updatedEmployee);
        if (mounted) {
          AppSnackBar.showSuccess(
            context,
            'Employee ${isActive ? 'activated' : 'deactivated'} successfully',
          );
          await ActivityLogger.log(
            context,
            title: 'Employee Status Updated',
            message: 'Employee ${employee.fullName} is now ${isActive ? 'ACTIVE' : 'INACTIVE'}.',
            relatedId: employee.id,
          );
        }
      } catch (e) {
        if (mounted) {
          AppSnackBar.showError(context, 'Error updating employee status: $e');
        }
      }
      _loadEmployees();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: ModernAppBar(
        title: 'Employees',
        actions: [
          Padding(
            padding: EdgeInsets.symmetric(vertical: 8.h),
            child: TextButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const EmployeeExpiryTrackerScreen(),
                  ),
                );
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
            icon: const Icon(Icons.add_circle_outline, color: Colors.blue),
            onPressed: () => _navigateToForm(null),
            tooltip: 'Add Employee',
          ),
        ],
        bottom: ModernTabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: _tabs.map((t) => Tab(text: t)).toList(),
        ),
      ),
      body: (_isAdmin && _tabs[_tabController.index] == 'Master')
          ? const EmployeeMasterScreen()
          : Column(
              children: [
                if (_tabs[_tabController.index] == 'Drivers')
                  _buildDriverSubTabs(),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    16.w,
                    _tabs[_tabController.index] == 'Drivers' ? 10.h : 16.h,
                    16.w,
                    12.h,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          decoration: InputDecoration(
                            hintText: 'Search by name, code, phone...',
                            prefixIcon: const Icon(Icons.search),
                            suffixIcon: ValueListenableBuilder<TextEditingValue>(
                              valueListenable: _searchController,
                              builder: (context, text, _) => text.text.isEmpty
                                  ? const SizedBox.shrink()
                                  : IconButton(
                                      icon: const Icon(Icons.clear),
                                      tooltip: 'Clear search',
                                      onPressed: () {
                                        _searchController.clear();
                                        _searchQuery = '';
                                        _filterEmployees();
                                      },
                                    ),
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12.r),
                            ),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 16.w,
                              vertical: 12.h,
                            ),
                          ),
                          onChanged: (val) {
                            _searchQuery = val;
                            _filterEmployees();
                          },
                        ),
                      ),
                      SizedBox(width: 12.w),
                      _buildStatusFilter(),
                      if (!ResponsiveLayout.isMobile(context)) ...[
                        SizedBox(width: 16.w),
                        ValueListenableBuilder<List<EmployeeEntity>>(
                          valueListenable: _filteredEmployees,
                          builder: (context, filteredEmployees, _) => Text(
                            '${filteredEmployees.length} employees',
                            style: TextStyle(
                              fontSize: 13.sp,
                              color: Colors.grey[600],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Expanded(
                  child: ValueListenableBuilder<bool>(
                    valueListenable: _isLoading,
                    builder: (context, isLoading, _) {
                      if (isLoading) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      return ValueListenableBuilder<List<EmployeeEntity>>(
                        valueListenable: _filteredEmployees,
                        builder: (context, filteredEmployees, _) {
                          if (filteredEmployees.isEmpty) {
                            return Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.person_off_outlined,
                                    size: 64.sp,
                                    color: Colors.grey,
                                  ),
                                  SizedBox(height: 16.h),
                                  Text(
                                    'No employees found',
                                    style: TextStyle(
                                      fontSize: 18.sp,
                                      color: Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }

                          return Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                            child: EmployeeTable(
                              employees: filteredEmployees,
                              filterKey:
                                  '$_searchQuery|${_tabController.index}|${_driverTabController.index}|${_statusFilter.value}',
                              canDelete: _isSuperAdmin,
                              onOpen: _showDetails,
                              onEdit: _navigateToForm,
                              onDelete: _deleteEmployee,
                              onToggleStatus: _toggleStatus,
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildDriverSubTabs() {
    return Padding(
      padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 0),
      child: Align(
        alignment: Alignment.centerLeft,
        child: SizedBox(
          width: ResponsiveLayout.isMobile(context) ? double.infinity : 320.w,
          child: Container(
            padding: EdgeInsets.all(3.r),
            decoration: BoxDecoration(
              color: Colors.grey.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10.r),
            ),
            child: TabBar(
              controller: _driverTabController,
              indicatorSize: TabBarIndicatorSize.tab,
              dividerColor: Colors.transparent,
              indicator: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8.r),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 4.r,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              labelColor: Theme.of(context).primaryColor,
              unselectedLabelColor: Colors.grey[600],
              labelStyle: TextStyle(
                fontSize: 13.sp,
                fontWeight: FontWeight.w700,
              ),
              unselectedLabelStyle: TextStyle(
                fontSize: 13.sp,
                fontWeight: FontWeight.w500,
              ),
              tabs: _driverSubTabs
                  .map((t) => Tab(height: 32.h, text: t))
                  .toList(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusFilter() {
    return ValueListenableBuilder<String>(
      valueListenable: _statusFilter,
      builder: (context, status, _) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: Colors.grey.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: DropdownButtonHideUnderline(
            child: AppDropdownButton<String>(
              value: status,
              borderRadius: BorderRadius.circular(12),
              style: TextStyle(
                fontSize: 13.sp,
                fontWeight: FontWeight.w600,
                color: Colors.grey[800],
              ),
              selectedItemBuilder: (context) => ['Active', 'Inactive', 'All']
                  .map(
                    (s) => Center(child: Text('Status: $s')),
                  )
                  .toList(),
              items: ['Active', 'Inactive', 'All']
                  .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                  .toList(),
              onChanged: (val) {
                if (val == null) return;
                _statusFilter.value = val;
                _filterEmployees();
              },
            ),
          ),
        );
      },
    );
  }

  void _showDetails(EmployeeEntity employee) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => EmployeeDetailsScreen(
          employee: _latest(employee),
        ),
      ),
    );
  }
}
