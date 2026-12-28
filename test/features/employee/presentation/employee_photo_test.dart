import 'package:cached_network_image/cached_network_image.dart';
import 'package:cached_network_image_platform_interface/cached_network_image_platform_interface.dart'
    show ImageRenderMethodForWeb;
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:xloop_invoice/features/employee/domain/entities/employee_entity.dart';
import 'package:xloop_invoice/features/employee/presentation/providers/employee_provider.dart';
import 'package:xloop_invoice/features/notifications/domain/entities/notification_entity.dart';
import 'package:xloop_invoice/features/notifications/presentation/providers/notification_provider.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/vehicle_entity.dart';
import 'package:xloop_invoice/features/vehicle/presentation/providers/vehicle_provider.dart';
import 'package:xloop_invoice/screens/employee_details_screen.dart';
import 'package:xloop_invoice/widgets/employee_table.dart';

class _Vehicles extends ChangeNotifier implements VehicleProvider {
  @override
  List<VehicleEntity> get vehicles => const [];

  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Employees extends ChangeNotifier implements EmployeeProvider {
  @override
  dynamic noSuchMethod(Invocation i) =>
      '${i.memberName}'.contains('fetch') ? Future<void>.value() : null;
}

class _Notifications extends ChangeNotifier implements NotificationProvider {
  @override
  List<NotificationEntity> getNotificationsByRelatedId(String relatedId) =>
      const [];

  @override
  dynamic noSuchMethod(Invocation i) => null;
}

void main() {
  final omar = EmployeeEntity.empty().copyWith(
    id: 'e1',
    fullName: 'Omar',
    imageUrl: 'https://example.com/omar.jpg',
  );
  final pages = <String, Widget>{
    'Employees list': Scaffold(
      body: EmployeeTable(
        employees: [omar],
        filterKey: 'all',
        canDelete: false,
        onOpen: (_) {},
        onEdit: (_) {},
        onDelete: (_) {},
        onToggleStatus: (_, _) {},
      ),
    ),
    'Employee details': EmployeeDetailsScreen(employee: omar),
  };

  // With the default method some Flutter versions paint the photo black when
  // it is shown again after a search, a tab change or a page change.
  for (final MapEntry(key: name, value: page) in pages.entries) {
    testWidgets('$name draws the photo from its bytes on web', (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      tester.view.physicalSize = const Size(1400, 4000);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 0.5;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<VehicleProvider>(create: (_) => _Vehicles()),
            ChangeNotifierProvider<EmployeeProvider>(
              create: (_) => _Employees(),
            ),
            ChangeNotifierProvider<NotificationProvider>(
              create: (_) => _Notifications(),
            ),
          ],
          child: ScreenUtilInit(
            designSize: const Size(1400, 4000),
            child: MaterialApp(home: page),
          ),
        ),
      );
      final photo = tester
          .widgetList<Image>(find.byType(Image))
          .map((image) => image.image)
          .whereType<CachedNetworkImageProvider>()
          .single;
      expect(photo.imageRenderMethodForWeb, ImageRenderMethodForWeb.HttpGet);
    });
  }
}
