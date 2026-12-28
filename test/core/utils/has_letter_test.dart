import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/core/utils/has_letter.dart';

void main() {
  test('a name needs a letter, in English or Arabic', () {
    for (final name in ['Acme', '3M', 'سارة', 'شركة 5']) {
      expect(hasLetter(name), isTrue, reason: name);
    }
    for (final name in [null, '', '12345', '١٢٣', '12-34 #']) {
      expect(hasLetter(name), isFalse, reason: '$name');
    }
  });
}
