import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:xloop_invoice/features/finance/presentation/widgets/finance_dialog_helpers.dart';

/// The shared dialog Cancel button switches itself off after a tap so a
/// double tap can't pop twice. It must only stay off when the dialog
/// actually closed: on the expense review, Reject → Back left Cancel dead.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  /// A dialog that toggles between a "Back" step and a "Cancel" step at the
  /// same spot, like the expense review's reject flow.
  Future<void> openDialog(WidgetTester tester) async {
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(1440, 900),
        builder: (_, _) => MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showDialog(
                  context: context,
                  builder: (_) => const _TwoStepDialog(),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  TextButton button(WidgetTester tester, String label) => tester.widget(
        find.ancestor(of: find.text(label), matching: find.byType(TextButton)),
      );

  testWidgets('Cancel still closes the dialog after Back', (tester) async {
    await openDialog(tester);

    await tester.tap(find.text('Reject'));
    await tester.pump();
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();

    expect(button(tester, 'Cancel').onPressed, isNotNull);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(_TwoStepDialog), findsNothing);
  });

  testWidgets('a no-op tap while busy does not disable Cancel for good',
      (tester) async {
    await openDialog(tester);

    await tester.tap(find.text('Busy'));
    await tester.pump();
    await tester.tap(find.text('Cancel')); // no-op while busy
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pump();

    expect(button(tester, 'Cancel').onPressed, isNotNull);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(_TwoStepDialog), findsNothing);
  });
}

class _TwoStepDialog extends StatefulWidget {
  const _TwoStepDialog();

  @override
  State<_TwoStepDialog> createState() => _TwoStepDialogState();
}

class _TwoStepDialogState extends State<_TwoStepDialog> {
  bool _rejecting = false;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      content: const Text('review'),
      actions: [
        if (_rejecting)
          finDialogCancelButton(
            context,
            label: 'Back',
            onPressed: () => setState(() => _rejecting = false),
          )
        else
          finDialogCancelButton(
            context,
            onPressed: _busy ? () {} : () => Navigator.pop(context),
          ),
        TextButton(
          onPressed: () => setState(() => _rejecting = true),
          child: const Text('Reject'),
        ),
        TextButton(
          onPressed: () => setState(() => _busy = !_busy),
          child: Text(_busy ? 'Done' : 'Busy'),
        ),
      ],
    );
  }
}
