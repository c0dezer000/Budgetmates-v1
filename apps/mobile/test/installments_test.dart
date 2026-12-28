import 'package:budgetmates/format.dart';
import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import 'driver.dart';
import 'helpers.dart';

/// ₱15,000 with a TV: 3 payments of ₱1,000, the first in 5 days.
MemoryRecords owing() {
  final r = records(
    bills: [
      Schedule(
        id: 'pay',
        name: 'Salary',
        flow: Flow.income,
        amount: 1500000,
        first: today() + 13,
        repeat: Repeat.everyTwoWeeks,
      ),
    ],
  );
  return MemoryRecords(
    r.copy(
      plan: r.plan.addLoan(
        'tv',
        'TV',
        today(),
        first: today() + 5,
        amount: 100000,
        times: 3,
      ),
    ),
  );
}

void main() {
  Future<void> hub(WidgetTester t) async {
    await t.go(find.byIcon(Icons.calendar_month_outlined).last);
    await t.go('Installments');
  }

  testWidgets('a running plan is added once and lowers the limit', (t) async {
    final store = MemoryRecords(owing().value!);
    await t.open(store);
    expect(find.text('₱13,000'), findsOneWidget);
    await hub(t);
    await t.go('Add an installment plan');
    await t.go('Save plan');
    expect(find.text('Enter a name.'), findsOneWidget);
    await t.fill('Name', 'Phone');
    await t.fill('Each payment', '500');
    await t.fill('Payments left', '4');
    await t.fill('Last one, if different', '400');
    expect(find.text('₱1,900'), findsOneWidget);
    await t.go('Save plan');
    expect(find.text('Choose the next payment date.'), findsOneWidget);
    await t.go(find.textContaining('Next payment'));
    await t.go('OK');
    await t.tap(find.text('Save plan'));
    await t.tap(find.text('Save plan'), warnIfMissed: false);
    await t.pumpAndSettle();
    final p = store.value!.plan;
    expect((store.saves, p.cash, p.netWorth.owed), (1, 1500000, 490000));
    expect(find.text('₱4,900'), findsOneWidget);
  });

  testWidgets('paying the next one lowers what is left', (t) async {
    final store = owing();
    await t.open(store);
    await hub(t);
    expect(find.textContaining('3 left'), findsOneWidget);
    await t.go('TV');
    await t.go('Record next payment');
    await t.go('Record payment');
    expect(find.text('₱2,000'), findsWidgets);
    expect(store.value!.plan.cash, 1400000);
    expect(store.value!.plan.netWorth.owed, 200000);
  });

  testWidgets('paid off early, then undone', (t) async {
    final store = owing();
    await t.open(store);
    await hub(t);
    await t.go('TV');
    await t.go('I paid it all off early');
    await t.fill('Amount you paid', '3100');
    expect(find.textContaining('₱100 in fees'), findsOneWidget);
    await t.fill('Amount you paid', '2700');
    expect(find.textContaining('You saved ₱300'), findsOneWidget);
    await t.go('Record payment');
    expect(find.textContaining('Fully paid'), findsOneWidget);
    expect(store.value!.plan.cash, 1230000);
    await t.go(find.byTooltip('Close'));
    await t.go(find.byTooltip('Close'));
    await t.go(find.byIcon(Icons.swap_horiz).last);
    await t.go('TV paid off');
    expect(find.text('Correct entry'), findsNothing);
    await t.go('Reverse entry');
    await t.go('Confirm');
    expect(store.value!.plan.cash, 1500000);
    expect(loans(store.value!.plan).single.left, hasLength(3));
  });

  testWidgets('a late fee joins the next payment', (t) async {
    final store = owing();
    await t.open(store);
    await hub(t);
    await t.go('TV');
    await t.go('Add a late fee');
    await t.fill('Fee', '50');
    await t.go('Add fee');
    expect(find.text('₱3,050'), findsWidgets);
    expect(find.text('₱1,050'), findsWidgets);
    expect(store.value!.plan.cash, 1500000);
  });

  testWidgets('dates that do not match the balance are pointed out', (t) async {
    final store = owing();
    store.value = store.value!.copy(
      plan: store.value!.plan.correctBalance('c', today(), 'debt:tv', 350000),
    );
    await t.open(store);
    await hub(t);
    expect(find.text('Not known yet'), findsOneWidget);
    await t.go('TV');
    expect(find.textContaining('add up to ₱3,000'), findsOneWidget);
  });

  testWidgets('installment amounts stay hidden', (t) async {
    await t.open(owing());
    await t.go(find.byTooltip('Hide amounts'));
    await hub(t);
    await t.go('TV');
    expect(find.textContaining('₱'), findsNothing);
    await t.go('I paid it all off early');
    expect(find.text('Amount you paid'), findsNothing);
  });

  testWidgets('installment screens fit every size', (t) async {
    await t.everySize(owing, () async {
      await hub(t);
      await t.go('Add an installment plan');
      await t.go(find.byTooltip('Close'));
      await t.go('TV');
      await t.go('I paid it all off early');
    });
  });
}
