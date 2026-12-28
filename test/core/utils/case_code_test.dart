import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/core/utils/case_code.dart';

void main() {
  test('codes are written in one way', () {
    for (final typed in ['aw1', 'AW1', 'Aw-1', 'AW-1']) {
      expect(formatCaseCode(typed), 'AW-1', reason: typed);
    }
  });

  test('older spellings of a code count as the same code', () {
    expect(sameCaseCode('in-01', 'IN-01'), isTrue);
    expect(sameCaseCode('aw1', 'AW-1'), isTrue);
    expect(sameCaseCode('AW-1', 'AW-11'), isFalse);
  });

  test('the cursor stays where the user is typing', () {
    const typed = TextEditingValue(
      text: 'aw1x',
      selection: TextSelection.collapsed(offset: 3),
    );
    final result = const CaseCodeFormatter().formatEditUpdate(
      TextEditingValue.empty,
      typed,
    );
    expect(result.text, 'AW-1X');
    expect(result.selection.baseOffset, 4);
  });
}
