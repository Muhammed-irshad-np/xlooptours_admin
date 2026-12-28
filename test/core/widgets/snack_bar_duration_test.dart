import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/core/utils/app_snack_bar.dart';
import 'package:xloop_invoice/core/widgets/app_scaffold_messenger.dart';

Future<void> _open(WidgetTester tester, void Function(BuildContext) show) {
  return tester.pumpWidget(
    ScreenUtilInit(
      designSize: const Size(800, 600),
      child: MaterialApp(
        builder: (_, child) => AppScaffoldMessenger(child: child!),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => show(context),
              child: const Text('Show'),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  final cases = <String, void Function(BuildContext)>{
    'app message': (c) => AppSnackBar.showSuccess(c, 'Saved'),
    'Flutter snackbar': (c) => ScaffoldMessenger.of(
      c,
    ).showSnackBar(const SnackBar(content: Text('Saved'))),
  };

  for (final MapEntry(key: name, value: show) in cases.entries) {
    testWidgets('$name stays for 5 seconds, then goes', (tester) async {
      await _open(tester, show);
      await tester.tap(find.text('Show'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 4500));
      expect(find.text('Saved'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Saved'), findsNothing);
    });
  }
}
