/// Splits an alert message into its description and the tracking tail
/// (" • Alert ID: … • Driver: …") that maintenance alerts end with, so a
/// card can cut the description short and still show the tail in full.
({String body, String? tracking}) splitAlertTracking(String message) {
  var cut = -1;
  for (final marker in const [' • Alert ID: ', ' • Driver: ']) {
    final i = message.indexOf(marker);
    if (i >= 0 && (cut < 0 || i < cut)) cut = i;
  }
  if (cut < 0) return (body: message, tracking: null);
  return (
    body: message.substring(0, cut),
    tracking: message.substring(cut + ' • '.length),
  );
}
