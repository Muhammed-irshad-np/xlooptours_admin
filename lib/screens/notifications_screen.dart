import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../features/notifications/domain/entities/notification_entity.dart';
import '../features/notifications/presentation/activity_log_search.dart';
import '../features/notifications/presentation/providers/notification_provider.dart';
import '../core/utils/update_dialog_helper.dart';
import 'package:timeago/timeago.dart' as timeago;
import 'package:intl/intl.dart';
import '../features/employee/presentation/providers/employee_provider.dart';
import '../features/vehicle/presentation/providers/vehicle_provider.dart';
import '../features/vehicle/presentation/widgets/maintenance_log_tracking.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final TextEditingController _searchController = TextEditingController();
  bool _isSearching = false;

  @override
  void initState() {
    super.initState();
    // Older maintenance entries name their driver and alert from vehicle
    // and employee data; load it if this screen was opened first.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final vehicles = context.read<VehicleProvider>();
      if (vehicles.vehicles.isEmpty) vehicles.fetchAllVehicles();
      vehicles.ensureMaintenanceTypesLoaded();
      final employees = context.read<EmployeeProvider>();
      if (employees.employees.isEmpty) employees.fetchAllEmployees();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    setState(() {
      _isSearching = !_isSearching;
      _searchController.clear();
    });
  }

  Widget _buildSearchField() {
    return TextField(
      controller: _searchController,
      autofocus: true,
      onChanged: (_) => setState(() {}),
      style: GoogleFonts.inter(fontSize: 16.sp),
      decoration: InputDecoration(
        hintText: 'Search by user, action, name or date...',
        hintStyle: GoogleFonts.inter(fontSize: 16.sp, color: Colors.grey[500]),
        border: InputBorder.none,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50], // Light background
      appBar: AppBar(
        title: _isSearching
            ? _buildSearchField()
            : Text(
                'Activity Logs',
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.bold,
                  fontSize: 24.sp,
                  color: Colors.indigo[900],
                ),
              ),
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: Colors.indigo[900]),
        actions: [
          IconButton(
            icon: Icon(_isSearching ? Icons.close : Icons.search),
            tooltip: _isSearching ? 'Close search' : 'Search',
            onPressed: _toggleSearch,
          ),
          Consumer<NotificationProvider>(
            builder: (context, provider, child) {
              final unreadCount = provider.notifications
                  .where((n) => !n.isRead)
                  .length;
              if (unreadCount == 0) return const SizedBox.shrink();

              return TextButton.icon(
                onPressed: () => provider.markAllAsRead(),
                icon: const Icon(Icons.done_all, color: Colors.indigo),
                label: Text(
                  'Mark all as read',
                  style: GoogleFonts.inter(
                    color: Colors.indigo,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              );
            },
          ),
          SizedBox(width: 8.w),
        ],
      ),
      body: Consumer<NotificationProvider>(
        builder: (context, provider, child) {
          if (provider.isLoading && provider.notifications.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }

          if (provider.errorMessage != null) {
            return Center(child: Text('Error: ${provider.errorMessage}'));
          }

          final notifications = provider.notifications;

          if (notifications.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.notifications_off_outlined,
                    size: 60.sp,
                    color: Colors.grey,
                  ),
                  SizedBox(height: 16.h),
                  Text(
                    'No activity logs yet',
                    style: GoogleFonts.inter(
                      color: Colors.grey,
                      fontSize: 16.sp,
                    ),
                  ),
                ],
              ),
            );
          }

          final query = _searchController.text;
          final matches = notifications
              .where(
                (n) =>
                    activityMatchesSearch(n, query) ||
                    // Older maintenance entries show their driver and alert
                    // on a line of their own.
                    activityMatchesSearch(
                      n,
                      query,
                      extraText: MaintenanceLogTrackingLine.textFor(
                        n,
                        vehicles: context.read<VehicleProvider>(),
                        employees: context.read<EmployeeProvider>().employees,
                        onlyWhenMissing: true,
                      ),
                    ),
              )
              .toList();
          if (matches.isEmpty) {
            return Center(
              child: Text(
                'No activity matches "${query.trim()}"',
                style: GoogleFonts.inter(color: Colors.grey, fontSize: 16.sp),
              ),
            );
          }

          return ListView.separated(
            padding: EdgeInsets.all(24.w),
            itemCount: matches.length,
            separatorBuilder: (c, i) => SizedBox(height: 12.h),
            itemBuilder: (context, index) {
              final notification = matches[index];
              return _buildNotificationCard(context, notification);
            },
          );
        },
      ),
    );
  }

  Widget _buildNotificationCard(
    BuildContext context,
    NotificationEntity notification,
  ) {
    // Determine icon and color based on type
    IconData icon;
    Color color;

    switch (notification.type) {
      case NotificationType.registration:
        icon = Icons.person_add;
        color = Colors.green;
        break;
      case NotificationType.invoice:
        icon = Icons.receipt;
        color = Colors.blue;
        break;
      case NotificationType.activity:
        final lowerTitle = notification.title.toLowerCase();
        if (lowerTitle.contains('delete') || lowerTitle.contains('remove') || lowerTitle.contains('cancel')) {
          icon = Icons.delete_outline;
          color = Colors.red;
        } else if (lowerTitle.contains('add') || lowerTitle.contains('create') || lowerTitle.contains('new')) {
          icon = Icons.add_circle_outline;
          color = Colors.green;
        } else if (lowerTitle.contains('update') || lowerTitle.contains('edit') || lowerTitle.contains('change')) {
          icon = Icons.edit_outlined;
          color = Colors.blue;
        } else {
          icon = Icons.bolt;
          color = Colors.indigo;
        }
        break;
      case NotificationType.expiry:
        icon = Icons.warning_amber_rounded;
        color = Colors.red;
        break;
      case NotificationType.system:
      default:
        icon = Icons.info;
        color = Colors.orange;
        break;
    }

    return Card(
      elevation: 0,
      color: notification.isRead ? Colors.white : Colors.blue.withOpacity(0.05),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey.withOpacity(0.1)),
      ),
      child: ListTile(
        contentPadding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 12.h),
        leading: CircleAvatar(
          backgroundColor: color.withOpacity(0.1),
          child: Icon(icon, color: color),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                notification.title,
                style: GoogleFonts.inter(
                  fontWeight: notification.isRead
                      ? FontWeight.normal
                      : FontWeight.bold,
                  fontSize: 16.sp,
                ),
              ),
            ),
            if (notification.userName != null) ...[
              SizedBox(width: 8.w),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                decoration: BoxDecoration(
                  color: Colors.grey[200],
                  borderRadius: BorderRadius.circular(6.r),
                ),
                child: Text(
                  notification.userName!,
                  style: GoogleFonts.inter(
                    fontSize: 11.sp,
                    fontWeight: FontWeight.w500,
                    color: Colors.grey[800],
                  ),
                ),
              ),
            ],
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(height: 4.h),
            Text(
              notification.message,
              style: GoogleFonts.inter(
                fontSize: 14.sp,
                color: Colors.grey[700],
              ),
            ),
            MaintenanceLogTrackingLine(
              entry: notification,
              onlyWhenMissing: true,
              style: GoogleFonts.inter(
                fontSize: 13.sp,
                fontWeight: FontWeight.w600,
                color: Colors.indigo[700],
              ),
            ),
            SizedBox(height: 4.h),
            Row(
              children: [
                Text(
                  DateFormat('MMM dd, yyyy hh:mm a').format(notification.timestamp),
                  style: GoogleFonts.inter(
                    fontSize: 12.sp,
                    color: Colors.grey[500],
                  ),
                ),
                SizedBox(width: 8.w),
                Text(
                  '(${timeago.format(notification.timestamp)})',
                  style: GoogleFonts.inter(
                    fontSize: 11.sp,
                    color: Colors.grey[400],
                  ),
                ),
              ],
            ),
          ],
        ),
        trailing: Wrap(
          spacing: 8,
          children: [
            if (!notification.isRead)
              IconButton(
                icon: const Icon(Icons.mark_email_read, color: Colors.blue),
                tooltip: 'Mark as read',
                onPressed: () {
                  context.read<NotificationProvider>().markAsRead(
                    notification.id,
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
