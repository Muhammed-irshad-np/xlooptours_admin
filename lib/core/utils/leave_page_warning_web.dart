// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;

/// While [shouldWarn] returns true, the browser asks the user to confirm
/// before the tab is refreshed or closed. The wording is the browser's own.
/// Call the returned function to stop.
void Function() warnBeforeLeavingPage(bool Function() shouldWarn) {
  final subscription = html.window.onBeforeUnload.listen((event) {
    if (!shouldWarn()) return;
    event.preventDefault();
    // Safari and older browsers look at this value instead.
    if (event is html.BeforeUnloadEvent) event.returnValue = 'unsaved';
  });
  return subscription.cancel;
}
