import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../../core/utils/app_snack_bar.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// Why a tafweed with these dates can't be saved, or null when they are fine.
String? tafweedDatesError(DateTime issued, DateTime expiry) =>
    _day(expiry).isAfter(_day(issued))
    ? null
    : 'The Tafweed expiry date must be after the issue date.';

/// Checks a new [expiry] against the [current] one on record, and returns
/// whether it may be saved.
///
/// A renewal never moves the date back, so an earlier date is refused. Admins
/// are asked instead, because the date on record may itself be the mistake.
Future<bool> checkNotEarlierThanCurrent(
  BuildContext context, {
  required String document,
  required DateTime? current,
  required DateTime expiry,
}) async {
  if (current == null || !_day(expiry).isBefore(_day(current))) return true;

  final format = DateFormat('dd MMM yyyy');
  final problem =
      'The new $document expiry date (${format.format(expiry)}) is earlier '
      'than the one on record (${format.format(current)}).';

  if (!(context.read<AuthProvider>().user?.isAdmin ?? false)) {
    AppSnackBar.showError(context, problem);
    return false;
  }

  final correct = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Earlier expiry date'),
      content: Text(
        '$problem\n\nContinue only if the date on record is wrong.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Go Back'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Save as Correction'),
        ),
      ],
    ),
  );
  return correct ?? false;
}
