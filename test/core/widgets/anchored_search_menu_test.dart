import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:xloop_invoice/widgets/searchable_dropdown.dart';

final _menu = find.byKey(const ValueKey('anchored-search-menu'));
final _field = find.byType(SearchableDropdown<String>);

/// The dropdown at [at] on a screen of [screen].
Future<List<String?>> _pump(
  WidgetTester tester, {
  required Alignment at,
  Size screen = const Size(1200, 800),
  double width = 400,
}) async {
  GoogleFonts.config.allowRuntimeFetching = false;
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final picked = <String?>[];
  await tester.pumpWidget(
    ScreenUtilInit(
      designSize: const Size(1440, 900),
      builder: (_, __) => MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: at,
            child: SizedBox(
              width: width,
              child: SearchableDropdown<String>(
                items: [for (var i = 0; i < 30; i++) 'City $i'],
                labelText: 'City',
                itemToString: (c) => c,
                onChanged: picked.add,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(_field);
  await tester.pumpAndSettle();
  return picked;
}

void main() {
  testWidgets('opens right under the field, as wide as the field', (
    tester,
  ) async {
    final picked = await _pump(tester, at: Alignment.topCenter);
    final field = tester.getRect(_field);
    final menu = tester.getRect(_menu);
    expect(menu.top, closeTo(field.bottom, 8));
    expect(menu.left, field.left);
    expect(menu.width, field.width);
    expect(menu.height, lessThanOrEqualTo(360));

    await tester.enterText(find.byType(TextField), 'city 27');
    await tester.pumpAndSettle();
    await tester.tap(find.text('City 27'));
    await tester.pumpAndSettle();
    expect(picked, ['City 27']);
    expect(_menu, findsNothing);
    expect(find.text('City 27'), findsOneWidget);
  });

  testWidgets('opens above the field when there is no room below', (
    tester,
  ) async {
    await _pump(tester, at: Alignment.bottomLeft);
    final field = tester.getRect(_field);
    expect(tester.getRect(_menu).bottom, closeTo(field.top, 8));

    // Still attached to the field when the list gets shorter.
    await tester.enterText(find.byType(TextField), 'city 27');
    await tester.pumpAndSettle();
    expect(tester.getRect(_menu).bottom, closeTo(field.top, 8));
  });

  testWidgets('stays on the screen', (tester) async {
    await _pump(
      tester,
      at: Alignment.centerRight,
      screen: const Size(360, 420),
      width: 120,
    );
    final menu = tester.getRect(_menu);
    expect(menu.left, greaterThanOrEqualTo(0));
    expect(menu.right, lessThanOrEqualTo(360));
    expect(menu.top, greaterThanOrEqualTo(0));
    expect(menu.bottom, lessThanOrEqualTo(420));
    expect(menu.width, 240);
  });

  testWidgets('follows the field when the window is resized', (tester) async {
    await _pump(tester, at: Alignment.topCenter);
    tester.view.physicalSize = const Size(900, 800);
    await tester.pumpAndSettle();
    expect(tester.getRect(_menu).left, tester.getRect(_field).left);
  });

  testWidgets('Escape or a click elsewhere changes nothing', (tester) async {
    final picked = await _pump(tester, at: Alignment.topLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_menu, findsNothing);

    await tester.tap(_field);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(1100, 700));
    await tester.pumpAndSettle();
    expect(_menu, findsNothing);
    expect(picked, isEmpty);
  });
}
