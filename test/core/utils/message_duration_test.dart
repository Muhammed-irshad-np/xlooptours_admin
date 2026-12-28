import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/core/utils/message_duration.dart';

void main() {
  test('at least 5 seconds, longer for long messages, at most 15', () {
    expect(messageDuration('Saved').inSeconds, 5);
    expect(messageDuration('a' * 60).inSeconds, 5);
    expect(messageDuration('a' * 100).inSeconds, 9);
    expect(messageDuration('a' * 1000).inSeconds, 15);
  });
}
