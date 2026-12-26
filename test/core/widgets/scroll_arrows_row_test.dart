import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/core/widgets/scroll_arrows_row.dart';

Future<void> _pump(WidgetTester tester, int items) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(
      body: ScrollArrowsRow(
        children: [
          for (var i = 0; i < items; i++)
            SizedBox(width: 200, height: 40, child: Text('Type $i')),
        ],
      ),
    ),
  ),
);

IconButton _button(WidgetTester tester, String tooltip) =>
    tester.widget<IconButton>(
      find.ancestor(of: find.byTooltip(tooltip), matching: find.byType(IconButton)),
    );

void main() {
  testWidgets('the buttons reach the items past the edge and back', (
    tester,
  ) async {
    await _pump(tester, 10); // 2000 wide on an 800 wide screen
    await tester.pumpAndSettle();
    expect(find.text('Type 9').hitTestable(), findsNothing);
    expect(_button(tester, 'Scroll left').onPressed, isNull);

    while (_button(tester, 'Scroll right').onPressed != null) {
      await tester.tap(find.byTooltip('Scroll right'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Type 9').hitTestable(), findsOneWidget);

    while (_button(tester, 'Scroll left').onPressed != null) {
      await tester.tap(find.byTooltip('Scroll left'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Type 0').hitTestable(), findsOneWidget);
  });

  testWidgets('no buttons when everything fits', (tester) async {
    await _pump(tester, 2);
    await tester.pumpAndSettle();
    expect(find.byType(IconButton), findsNothing);

    // More types can load later.
    await _pump(tester, 10);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Scroll right'), findsOneWidget);
  });
}
