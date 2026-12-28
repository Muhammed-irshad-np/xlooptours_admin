import 'package:flutter/material.dart';

/// True when [a] and [b] read the same: letter case and extra spaces are
/// ignored, so "acme  travel " matches "Acme Travel".
bool sameText(String? a, String? b) => _plain(a) == _plain(b);

String _plain(String? text) =>
    (text ?? '').trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// Only letters and digits, in upper case, so "ABC 123" matches "abc-123".
/// For phone numbers and plate numbers, which are typed in many styles.
String compactCode(String? text) => (text ?? '').toUpperCase().replaceAll(
  RegExp(r'[^\p{L}\p{N}]', unicode: true),
  '',
);

/// Warns that a similar record already exists and lets the user decide.
/// Returns true when they choose to save anyway.
Future<bool> confirmSaveDuplicate(
  BuildContext context, {
  required String title,
  required String message,
}) async {
  final proceed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      icon: const Icon(Icons.warning_amber_rounded, color: Colors.orange),
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Go Back'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Continue'),
        ),
      ],
    ),
  );
  return proceed ?? false;
}
