import 'package:budgetmates/format.dart';
import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import 'driver.dart';
import 'helpers.dart';

/// ₱15,000 now and every 2 weeks, with ₱6,000 of bills in between.
MemoryRecords paid() => MemoryRecords(
  records(
    bills: [
      Schedule(
        id: 'pay',
        name: 'Salary',
        flow: Flow.income,
        amount: 1500000,
        first: today() + 13,
        repeat: Repeat.everyTwoWeeks,
      ),
      Schedule(
        id: 'rent',
        name: 'Rent',
        flow: Flow.bill,
        amount: 600000,
        first: today() + 3,
        repeat: Repeat.everyTwoWeeks,
      ),
    ],
  ),
);

const due = 'Day of the month it is due';
const keepDay = 'Day the monthly cost is due';

void main() {
  Future<void> compare(WidgetTester t, {String price = '20000'}) async {
    await t.go('Try price');
    await t.fill('Cash price', price);
    await t.go('Compare ways to buy');
  }

  Future<void> offer(WidgetTester t) async {
    await t.fill('Number of installments', '10');
    await t.fill('Each installment', '2200');
    await t.fill(due, '${today().dayOfMonth}');
  }

  testWidgets('three ways side by side, and nothing is saved', (t) async {
    final store = paid();
    await t.open(store);
    await compare(t);
    await offer(t);
    // 15,000 - 20,000 is short today. Two paydays later it is not.
    expect(find.textContaining('Cash runs out on'), findsOneWidget);
    expect(find.text('Fits your plan'), findsOneWidget);
    expect(find.text('Total to pay'), findsOneWidget);
    expect(find.text('₱22,000'), findsWidgets);
    expect(find.text('Save first'), findsOneWidget);
    expect(find.textContaining('Set aside on'), findsOneWidget);
    expect(store.saves, 0);
  });

  testWidgets('installments start on the due day that was typed', (t) async {
    await t.open(paid());
    await compare(t, price: '4000');
    await t.fill('Number of installments', '4');
    await t.fill('Each installment', '1100');
    // Today's date is never filled in for the person.
    expect(t.widget<TextField>(fieldOf(due)).controller!.text, '');
    expect(
      find.text('Enter the day of the month it is due, from 1 to 31.'),
      findsOneWidget,
    );
    expect(find.text('Total to pay'), findsNothing);
    final first = today() + 7;
    await t.fill(due, '${first.dayOfMonth}');
    expect(find.text('₱4,400'), findsWidgets);
    expect(find.text(dateLabel(first)), findsOneWidget);
    expect(find.text(dateLabel(first.addMonths(3))), findsOneWidget);
  });

  testWidgets('good times to pay are listed', (t) async {
    await t.open(paid());
    await compare(t);
    await t.go('Good times to pay cash');
    expect(find.textContaining('From '), findsOneWidget);
    await t.fill('Cash price', '900000');
    expect(find.text('None in the next 90 days.'), findsOneWidget);
  });

  testWidgets('moving the day changes the answer', (t) async {
    await t.open(paid());
    await compare(t);
    expect(find.text('Fits your plan'), findsNothing);
    t.widget<Slider>(find.byType(Slider)).onChanged!(60);
    await t.pumpAndSettle();
    expect(
      find.text('If you buy it ${dateLabel(today() + 60)}'),
      findsOneWidget,
    );
    expect(find.text('Fits your plan'), findsOneWidget);
  });

  testWidgets('a real installment purchase is recorded once', (t) async {
    final store = paid();
    await t.open(store);
    await compare(t);
    await offer(t);
    await t.fill('Down payment', '500');
    await t.fill('Monthly cost to keep it (optional)', '100');
    await t.fill(keepDay, '9');
    await t.go('I took this plan');
    await t.go('Record purchase');
    expect(find.text('Enter what you bought.'), findsOneWidget);
    expect(store.saves, 0);
    await t.fill('What you bought', 'Phone');
    await t.tap(find.text('Record purchase'));
    await t.tap(find.text('Record purchase'), warnIfMissed: false);
    await t.pumpAndSettle();
    final p = store.value!.plan;
    expect(store.saves, 1);
    expect(p.cash, 1450000);
    expect(p.netWorth.owed, 2200000);
    expect(p.schedules.map((s) => s.name), [
      'Salary',
      'Rent',
      'Phone',
      'Phone running cost',
    ]);
  });

  testWidgets('missing pay is named, not guessed', (t) async {
    await t.open(MemoryRecords(records()));
    await compare(t);
    expect(find.textContaining('Still missing in your plan'), findsOneWidget);
    expect(find.text('I paid cash'), findsNothing);
  });

  testWidgets('missing pay can be added without losing the offer', (t) async {
    final store = MemoryRecords(records());
    await t.open(store);
    await compare(t, price: '4000');
    await offer(t);
    expect(find.textContaining('does not guess your pay'), findsOneWidget);
    await t.go('Add pay');
    await t.fill('Name', 'Salary');
    await t.fill('Amount', '10000');
    final other = (today() + 13).dayOfMonth == 5 ? 20 : 5;
    await t.fill('Other day of the month', '$other');
    await t.go('Save pay');
    expect(store.value!.plan.schedules.last.amount, 1000000);
    // Back on the same comparison, now with an answer.
    expect(find.text('None in a year'), findsNothing);
    expect(find.textContaining('does not guess your pay'), findsNothing);
    expect(find.text('Total to pay'), findsOneWidget);
    expect(find.text('₱22,000'), findsWidgets);
    expect(find.text('I paid cash'), findsOneWidget);
    expect(store.saves, 1);
  });

  testWidgets('a cost to keep it needs a due day, cash alone does not', (
    t,
  ) async {
    await t.open(paid());
    await compare(t, price: '100');
    expect(find.text('I paid cash'), findsOneWidget);
    await t.fill('Monthly cost to keep it (optional)', '50');
    const needed = 'Enter the day the monthly cost is due, from 1 to 31.';
    expect(find.text(needed), findsOneWidget);
    await t.fill(keepDay, '32');
    expect(find.text(needed), findsOneWidget);
    expect(find.text('I paid cash'), findsNothing);
    await t.fill(keepDay, '5');
    expect(find.text('I paid cash'), findsOneWidget);
  });

  testWidgets('installments and the cost to keep it have their own days', (
    t,
  ) async {
    // The laptop of the brief: ₱4,200 on the 25th and ₱500 on the 27th.
    final store = paid();
    await t.open(store);
    await compare(t, price: '45000');
    await t.fill('Monthly cost to keep it (optional)', '500');
    await t.fill(keepDay, '27');
    await t.fill('Number of installments', '12');
    await t.fill('Each installment', '4200');
    await t.fill(due, '25');
    await t.go('I took this plan');
    await t.fill('What you bought', 'Laptop');
    await t.go('Record purchase');
    final [loan, keep] = store.value!.plan.schedules.skip(2).toList();
    expect(loan.amount, 420000);
    expect(loan.repeat.monthDays, [25]);
    expect(keep.amount, 50000);
    expect(keep.repeat.monthDays, [27]);
  });

  testWidgets('missing pay fits every size', (t) async {
    await t.everySize(() => MemoryRecords(records()), () => compare(t));
  });

  testWidgets('a wrong offer is explained', (t) async {
    await t.open(paid());
    await compare(t);
    await t.fill('Each installment', '2200');
    expect(find.text('Enter 1 to 120 installments.'), findsOneWidget);
    await t.fill('Number of installments', '10');
    await t.fill('Down payment', '20000');
    expect(find.textContaining('must be less than the price'), findsOneWidget);
  });

  testWidgets('comparing fits every size', (t) async {
    await t.everySize(paid, () async {
      await compare(t);
      await offer(t);
      await t.go('I took this plan');
    });
  });
}
