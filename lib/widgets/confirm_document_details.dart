import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/widgets/confirm_save_dialog.dart';

/// What was entered for one document, as a section of the confirmation shown
/// before it is saved. The date on record stands next to the new one, so a
/// wrong year is easy to see. Empty fields are left out.
ConfirmDetailSection documentConfirmSection({
  required String title,
  List<ConfirmDetailEntry> details = const [],
  DateTime? issueDate,
  DateTime? currentExpiry,
  required DateTime? newExpiry,
  String noExpiryText = 'Not set',
  String? file,
  double? financeAmount,
}) {
  final dateFormat = DateFormat('dd MMM yyyy');
  return ConfirmDetailSection(
    title: title,
    icon: Icons.description_outlined,
    entries: [
      ...details,
      if (issueDate != null)
        ConfirmDetailEntry(
          label: 'Issue date',
          value: dateFormat.format(issueDate),
        ),
      if (currentExpiry != null)
        ConfirmDetailEntry(
          label: 'Current expiry',
          value: dateFormat.format(currentExpiry),
        ),
      ConfirmDetailEntry(
        label: 'New expiry',
        value: newExpiry == null ? noExpiryText : dateFormat.format(newExpiry),
      ),
      ConfirmDetailEntry(label: 'New file', value: file),
      if (financeAmount != null)
        ConfirmDetailEntry(
          label: 'Log to Finance',
          value: 'SAR ${financeAmount.toStringAsFixed(2)}',
        ),
    ],
  );
}
