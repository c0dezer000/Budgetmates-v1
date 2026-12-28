import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:budgetmates/main.dart';
import 'package:budgetmates/vault.dart';
import 'package:budgetmates/budget.dart';
import 'package:budgetmates/style.dart';

class Memory implements PlanStore {
  Budget? value;
  Memory([this.value]);
  @override
  Future<Budget?> load() async => value;
  @override
  Future<void> write(Budget? next) async {
    value = next;
  }
}

Budget sample() {
  DateTime day(int n) => today().add(Duration(days: n));
  return Budget('Test', 1500000, 100000, day(13), [
    Item(Kind.bill, 'Rent', 600000, day(3)),
    Item(Kind.bill, 'Monitor', 220000, day(8)),
    Item(Kind.bill, 'Essentials', 300000, day(10)),
    Item(Kind.bill, 'Excluded on payday', 120000, day(13)),
  ]);
}

void main() {
  test('forecast, centavos, payment, duplicate and reversal', () {
    final b = sample();
    expect(cents('0.08'), 8);
    expect(cents('1.001'), isNull);
    expect(peso(-121055), '−₱1,210.55');
    expect(b.room, 280000);
    expect(b.breach(400000, today()), b.bills[2].day);
    final paid = b.settle(b.bills.first, today());
    expect(paid.room, 280000);
    expect(paid.cash, 900000);
    expect(paid.settle(b.bills.first, today()), same(paid));
    final loaded = Budget.decode(paid.encode());
    expect(loaded.bills.length, 3);
    expect(loaded.reverse(loaded.ledger.first).bills.length, 4);
    expect(loaded.reverse(loaded.ledger.first).cash, b.cash);
  });
  testWidgets('new installation contains no sample account', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(Budgetmates(store: Memory()));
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
        final store = Memory(sample());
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
        await tester.tap(find.byIcon(Icons.swap_vert));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Groceries'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Reverse entry'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Confirm'));
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.home_outlined));
        await tester.pumpAndSettle();
        expect(find.text('₱2,800'), findsOneWidget);
        await tester.tap(find.text('Try price'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '4000');
        await tester.pumpAndSettle();
        expect(find.text('Buffer gap ₱1,200'), findsOneWidget);
        expect(store.value!.room, 280000);
      });
    }
  }
}
