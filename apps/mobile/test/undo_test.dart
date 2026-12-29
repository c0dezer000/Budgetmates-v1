import 'package:budgetmates/format.dart';
import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import 'driver.dart';
import 'helpers.dart';

/// A phone in two payments of ₱1,000, the first one with a ₱50 late fee.
MemoryRecords phone({bool fee = false, bool paid = false}) {
  final base = records(bills: []), day = (today() + 5).dayOfMonth;
  var p = buy(
    base.plan,
    'x',
    'Phone',
    Purchase(
      day: today(),
      price: 200000,
      installments: (count: 2, amount: 100000, dueDay: day, finalAmount: null),
    ),
  );
  if (fee) p = p.addFee('f', today(), 'debt:x', 5000);
  if (paid) p = p.settle('s', loans(p).single.next!.id, today(), 105000);
  return MemoryRecords(base.copy(plan: p));
}

void main() {
  Future<void> reverse(WidgetTester t) async {
    await t.go('Reverse entry');
    await t.go('Confirm');
  }

  testWidgets('undoing a purchase also ends its payments', (t) async {
    final store = phone();
    await t.open(store);
    await t.activity();
    await t.go('Phone');
    expect(find.text('Correct entry'), findsNothing);
    await t.go('Reverse entry');
    expect(find.textContaining('its coming payments'), findsOneWidget);
    await t.go('Confirm');
    final p = store.value!.plan;
    expect(p.netWorth.owed, 0);
    expect(upcoming(p, today(), today() + 365).events, isEmpty);
    expect(p.journal.entries, hasLength(2));
    await t.planner();
    expect(find.text('Phone'), findsNothing);
  });

  testWidgets('undoing a late fee takes it off the payment', (t) async {
    final store = phone(fee: true);
    await t.open(store);
    await t.activity();
    await t.go('Phone fee');
    expect(find.text('Record a refund'), findsNothing);
    expect(find.text('Correct entry'), findsNothing);
    await reverse(t);
    final l = loans(store.value!.plan).single;
    expect((l.owed, l.matches), (200000, true));
  });

  testWidgets('what must be undone first is said', (t) async {
    await t.open(phone(fee: true, paid: true));
    await t.activity();
    await t.go('Phone fee');
    expect(
      find.textContaining('Reverse the payment that included this fee first.'),
      findsOneWidget,
    );
    expect(find.text('Reverse entry'), findsNothing);
  });

  testWidgets('stopped pay is missing, not a safe answer', (t) async {
    final base = records(bills: []);
    final p = Plan(opening: 100000, buffer: 10000)
        .addSchedule(
          Schedule(
            id: 'pay',
            name: 'Pay',
            flow: Flow.income,
            amount: 500000,
            first: today() + 5,
            repeat: Repeat.everyTwoWeeks,
          ),
        )
        .stopAt('pay@${today() + 5}');
    await t.open(MemoryRecords(base.copy(plan: p)));
    await t.go(find.byIcon(Icons.calendar_month_outlined).last);
    await t.go('What if?');
    expect(find.textContaining('stay covered'), findsNothing);
    expect(
      find.text('Still missing in your plan: next payday.'),
      findsOneWidget,
    );
    expect(find.text('Add pay'), findsWidgets);
  });
}
