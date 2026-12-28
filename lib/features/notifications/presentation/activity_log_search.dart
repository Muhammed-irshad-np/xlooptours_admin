import 'package:intl/intl.dart';

import '../domain/entities/notification_entity.dart';

/// Whether an Activity Logs entry matches what was typed in the search box.
///
/// Every word has to appear somewhere in the title, the text, the name of the
/// user who did it, or the date, so "omar deleted november" works.
/// [extraText] is any other text shown on the entry.
bool activityMatchesSearch(
  NotificationEntity entry,
  String query, {
  String? extraText,
}) {
  final words = query.toLowerCase().split(RegExp(r'\s+'))
    ..removeWhere((w) => w.isEmpty);
  if (words.isEmpty) return true;

  final text = [
    entry.title,
    entry.message,
    entry.userName ?? '',
    extraText ?? '',
    // As shown on the entry, then with the full month name and in numbers.
    DateFormat('MMM dd, yyyy hh:mm a').format(entry.timestamp),
    DateFormat('d MMMM yyyy dd/MM/yyyy').format(entry.timestamp),
  ].join(' ').toLowerCase();
  return words.every(text.contains);
}
