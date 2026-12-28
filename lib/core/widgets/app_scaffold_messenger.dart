import 'package:flutter/material.dart';

import '../utils/message_duration.dart';

/// Keeps every [SnackBar] shown through `ScaffoldMessenger.of(context)` on
/// screen for at least [messageDuration]. Flutter's default is 4 seconds.
///
/// `AppSnackBar` doesn't go through here; it uses [messageDuration] itself.
class AppScaffoldMessenger extends ScaffoldMessenger {
  const AppScaffoldMessenger({super.key, required super.child});

  @override
  ScaffoldMessengerState createState() => _AppScaffoldMessengerState();
}

class _AppScaffoldMessengerState extends ScaffoldMessengerState {
  @override
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showSnackBar(
    SnackBar snackBar, {
    AnimationStyle? snackBarAnimationStyle,
  }) {
    final content = snackBar.content;
    final minimum = messageDuration(content is Text ? content.data ?? '' : '');
    return super.showSnackBar(
      snackBar.duration >= minimum ? snackBar : _lasting(snackBar, minimum),
      snackBarAnimationStyle: snackBarAnimationStyle,
    );
  }

  SnackBar _lasting(SnackBar bar, Duration duration) => SnackBar(
    key: bar.key,
    content: bar.content,
    backgroundColor: bar.backgroundColor,
    elevation: bar.elevation,
    margin: bar.margin,
    padding: bar.padding,
    width: bar.width,
    shape: bar.shape,
    hitTestBehavior: bar.hitTestBehavior,
    behavior: bar.behavior,
    action: bar.action,
    actionOverflowThreshold: bar.actionOverflowThreshold,
    showCloseIcon: bar.showCloseIcon,
    closeIconColor: bar.closeIconColor,
    duration: duration,
    persist: bar.persist,
    animation: bar.animation,
    onVisible: bar.onVisible,
    dismissDirection: bar.dismissDirection,
    clipBehavior: bar.clipBehavior,
  );
}
