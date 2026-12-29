import 'package:budgetmates/main.dart';
import 'package:budgetmates/style.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  testWidgets('new installation contains no sample account', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(Budgetmates(store: MemoryRecords()));
    await tester.pumpAndSettle();
    expect(find.text('Set up my budget'), findsOneWidget);
    expect(find.text('₱2,800'), findsNothing);
  });
  for (final width in [320, 390, 430]) {
    for (final mode in Brightness.values) {
      testWidgets('payday $width $mode', (tester) async {
        tester.view.physicalSize = Size(width.toDouble(), 1100);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final store = MemoryRecords(records());
        await tester.pumpWidget(
          MaterialApp(
            theme: theme(mode),
            builder: (c, child) => MediaQuery(
              data: MediaQuery.of(c).copyWith(
                disableAnimations: true,
                textScaler: const TextScaler.linear(1.4),
              ),
              child: child!,
            ),
            home: Payday(store: store),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('₱2,800'), findsOneWidget);
        expect(tester.takeException(), isNull);
        if (const bool.fromEnvironment('GOLDENS')) {
          await expectLater(
            find.byType(Payday),
            matchesGoldenFile('goldens/$width-${mode.name}.png'),
          );
        }
        await tester.tap(find.text('Expense'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).first, 'Groceries');
        await tester.enterText(find.byType(TextField).last, '350');
        await tester.tap(find.text('Save expense'));
        await tester.pumpAndSettle();
        expect(find.text('₱2,450'), findsOneWidget);
        await tester.tap(find.byIcon(Icons.swap_horiz));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Groceries'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Reverse entry'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Confirm'));
        await tester.pumpAndSettle();
        // Both entries stay in history.
        expect(find.text('Groceries'), findsNWidgets(2));
        expect(find.textContaining('Reversed · '), findsOneWidget);
        expect(find.textContaining('Undo · '), findsOneWidget);
        await tester.tap(find.byIcon(Icons.home_outlined));
        await tester.pumpAndSettle();
        expect(find.text('₱2,800'), findsOneWidget);
        await tester.tap(find.text('Try price'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '4000');
        await tester.pumpAndSettle();
        expect(find.text('Buffer gap ₱1,200'), findsOneWidget);
        expect(store.saves, 2);
        expect(store.value!.plan.cash, 1500000);
      });
    }
  }
}
