import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rental_car/app/theme/app_theme.dart';
import 'package:rental_car/core/widgets/custom_confirmation_dialog.dart';

void main() {
  testWidgets('confirm returns true', (WidgetTester tester) async {
    bool? result;
    await _pumpDialogHarness(tester, (value) => result = value);

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();

    expect(result, isTrue);
  });

  testWidgets('cancel returns false', (WidgetTester tester) async {
    bool? result;
    await _pumpDialogHarness(tester, (value) => result = value);

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(result, isFalse);
  });

  testWidgets('barrier tap returns false', (WidgetTester tester) async {
    bool? result;
    await _pumpDialogHarness(tester, (value) => result = value);

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();

    expect(result, isFalse);
  });

  testWidgets('system back returns false', (WidgetTester tester) async {
    bool? result;
    await _pumpDialogHarness(tester, (value) => result = value);

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(result, isFalse);
  });

  testWidgets('destructive confirm uses the theme error color', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () {
                showCustomConfirmationDialog(
                  context,
                  title: 'Confirm action',
                  message: 'This action cannot be undone.',
                  isDestructive: true,
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final button = tester.widget<ElevatedButton>(
      find.descendant(
        of: find.byType(CustomConfirmationDialog),
        matching: find.byType(ElevatedButton),
      ),
    );
    expect(
      button.style!.backgroundColor!.resolve(const {}),
      AppTheme.light.colorScheme.error,
    );
    expect(
      button.style!.foregroundColor!.resolve(const {}),
      AppTheme.light.colorScheme.onError,
    );
  });

  testWidgets('long content does not overflow at 360px width', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () {
                showCustomConfirmationDialog(
                  context,
                  title: List.filled(
                    30,
                    'A very long confirmation title',
                  ).join(' '),
                  message: List.filled(
                    80,
                    'A long confirmation message that should wrap safely.',
                  ).join(' '),
                  icon: Icons.warning_amber,
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(tester.widget<Text>(find.byType(Text).at(1)).maxLines, 3);
  });
}

Future<void> _pumpDialogHarness(
  WidgetTester tester,
  ValueChanged<bool> onResult,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              final result = await showCustomConfirmationDialog(
                context,
                title: 'Confirm action',
                message: 'Are you sure?',
              );
              onResult(result);
            },
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
}
