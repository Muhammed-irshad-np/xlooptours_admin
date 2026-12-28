import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/widgets/confirm_save_dialog.dart';

/// What was typed for one maintenance record or follow-up, as a section of
/// the confirmation shown before it is saved. Empty fields are left out.
ConfirmDetailSection maintenanceConfirmSection({
  required String title,
  required DateTime date,
  String? odometer,
  String? cost,
  String? workshop,
  String? notes,
  int files = 0,
  DateTime? nextDueDate,
  bool followUp = false,
  String? followUpReason,
  DateTime? followUpDate,
  String? followUpOdometer,
  bool logToFinance = false,
}) {
  final dateFormat = DateFormat('dd MMM yyyy');
  String? withUnit(String? value, String Function(String) format) {
    final text = value?.trim() ?? '';
    return text.isEmpty ? null : format(text);
  }

  return ConfirmDetailSection(
    title: title,
    icon: Icons.build_outlined,
    entries: [
      ConfirmDetailEntry(label: 'Date', value: dateFormat.format(date)),
      ConfirmDetailEntry(
        label: 'Odometer',
        value: withUnit(odometer, (v) => '$v km'),
      ),
      ConfirmDetailEntry(label: 'Cost', value: withUnit(cost, (v) => 'SAR $v')),
      if (logToFinance)
        const ConfirmDetailEntry(label: 'Log to Finance', value: 'Yes'),
      ConfirmDetailEntry(label: 'Workshop', value: workshop),
      ConfirmDetailEntry(label: 'Notes', value: notes),
      if (files > 0) ConfirmDetailEntry(label: 'Files', value: '$files'),
      if (nextDueDate != null)
        ConfirmDetailEntry(
          label: 'Next due date',
          value: dateFormat.format(nextDueDate),
        ),
      if (followUp) ...[
        ConfirmDetailEntry(
          label: 'Follow-up',
          value: withUnit(followUpReason, (v) => v) ?? 'Yes',
        ),
        if (followUpDate != null)
          ConfirmDetailEntry(
            label: 'Follow-up date',
            value: dateFormat.format(followUpDate),
          ),
        ConfirmDetailEntry(
          label: 'Follow-up odometer',
          value: withUnit(followUpOdometer, (v) => '$v km'),
        ),
      ],
    ],
  );
}
