import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/core/widgets/duplicate_check.dart';

void main() {
  test('plate and phone numbers match however they are typed', () {
    expect(compactCode('abc 123'), compactCode('ABC-123'));
    expect(compactCode('+966 50 000 0000'), compactCode('+966500000000'));
    expect(compactCode('أ ب ج 1234'), compactCode('أبج1234'));
  });

  test('different plates do not match', () {
    expect(compactCode('ABC 123'), isNot(compactCode('ABC 124')));
    expect(compactCode('أبج 1234'), isNot(compactCode('دهو 1234')));
  });

  test('text matches without regard to case or extra spaces', () {
    expect(sameText(' acme  travel', 'Acme Travel'), isTrue);
    expect(sameText('Acme Travel', 'Acme Tours'), isFalse);
  });
}
