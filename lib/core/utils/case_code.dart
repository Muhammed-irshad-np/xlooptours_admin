import 'package:flutter/services.dart';

/// Writes a case code the way every form shows it: in upper case, with a
/// hyphen between a letter and the number after it ("aw1" becomes "AW-1").
String formatCaseCode(String text) => text.toUpperCase().replaceAllMapped(
  RegExp(r'([A-Z])([0-9])'),
  (match) => '${match[1]}-${match[2]}',
);

/// True when both are the same case code, however they were typed: "aw1",
/// "AW1" and "Aw-1" all match.
bool sameCaseCode(String a, String b) => _plain(a) == _plain(b);

String _plain(String code) =>
    code.toUpperCase().replaceAll(RegExp(r'[\s\-]'), '');

/// Applies [formatCaseCode] while the user types.
class CaseCodeFormatter extends TextInputFormatter {
  const CaseCodeFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = formatCaseCode(newValue.text);
    if (text == newValue.text) return newValue;

    final cursor = newValue.selection.end;
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(
        offset: cursor < 0
            ? text.length
            : formatCaseCode(newValue.text.substring(0, cursor)).length,
      ),
    );
  }
}
