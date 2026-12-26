import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:xloop_invoice/features/auth/domain/entities/user_entity.dart';
import 'package:xloop_invoice/features/auth/presentation/providers/auth_provider.dart';
import 'package:xloop_invoice/features/notifications/domain/entities/notification_entity.dart';
import 'package:xloop_invoice/features/notifications/presentation/providers/notification_provider.dart';

class _Admin extends ChangeNotifier implements AuthProvider {
  @override
  UserEntity? get user => const UserEntity(
    id: 'u1',
    email: 'admin@example.com',
    displayName: 'Test Admin',
    roleId: 'super_admin',
  );

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

class _Notifications extends ChangeNotifier implements NotificationProvider {
  _Notifications(this.log);

  final List<NotificationEntity> log;

  @override
  Future<bool> insertNotification(NotificationEntity notification) async {
    log.add(notification);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

/// The providers the Activity Logs need, with an admin signed in. What is
/// logged ends up in [log].
List<SingleChildWidget> activityLogProviders([List<NotificationEntity>? log]) =>
    [
      ChangeNotifierProvider<AuthProvider>(create: (_) => _Admin()),
      ChangeNotifierProvider<NotificationProvider>(
        create: (_) => _Notifications(log ?? []),
      ),
    ];
