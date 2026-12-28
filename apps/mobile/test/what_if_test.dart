import 'package:budgetmates/data/records.dart';
import 'package:budgetmates/format.dart';
import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import 'driver.dart';
import 'helpers.dart';

MemoryRecords paid({bool goal = false}) {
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
      bill('Rent', 600000, 3),
      bill('Food', 500000, 8),
      bill('Insurance', 1200000, 70),
    ],
  );
  return MemoryRecords(
    !goal
        ? r
        : r.copy(
            plan: r.plan.reserve('r', today(), 'g', 'Trip', 100000),
            goals: [Goal('g', 'Trip', 900000, today() + 90)],
          ),
  );
}

void main() {
  Future<void> open(WidgetTester t) async {
    await t.go(find.byIcon(Icons.calendar_month_outlined).last);
    await t.go('What if?');
  }

  testWidgets('trying bad news shows the change, and saves nothing', (t) async {
    final store = paid();
    await t.open(store);
    await open(t);
    expect(find.text('Your bills and buffer stay covered.'), findsOneWidget);
    // 15,000 - 6,000 - 5,000.
    expect(find.text('₱4,000'), findsOneWidget);
    await t.fill('Emergency today (optional)', '5000');
    expect(find.text('−₱1,000'), findsOneWidget);
    expect(find.text('₱4,000'), findsOneWidget);
    expect(find.textContaining('Cash runs out on'), findsOneWidget);
    expect(find.text('Ways to recover'), findsOneWidget);
    expect(find.textContaining('That is enough.'), findsNWidgets(2));
    expect(store.saves, 0);
  });

  testWidgets('a way to recover opens the bill', (t) async {
    await t.open(paid());
    await open(t);
    await t.fill('Emergency today (optional)', '5000');
    await t.go('Change Rent');
    expect(find.text('6000'), findsOneWidget);
  });

  testWidgets('money of a goal is offered', (t) async {
    await t.open(paid(goal: true));
    await open(t);
    await t.fill('Emergency today (optional)', '3000');
    expect(
      find.textContaining('You set aside ₱1,000 for Trip'),
      findsOneWidget,
    );
    await t.go('Open Trip');
    expect(find.text('Take money back'), findsOneWidget);
  });

  testWidgets('missing pay is named', (t) async {
    await t.open(MemoryRecords(records()));
    await open(t);
    expect(find.textContaining('Still missing in your plan'), findsOneWidget);
    expect(find.textContaining('does not guess your pay'), findsOneWidget);
    await t.go('Add pay');
    await t.fill('Name', 'Salary');
    await t.fill('Amount', '10000');
    final other = (today() + 13).dayOfMonth == 5 ? 20 : 5;
    await t.fill('Other day of the month', '$other');
    await t.go('Save pay');
    expect(find.textContaining('Still missing'), findsNothing);
    expect(find.text('Your bills and buffer stay covered.'), findsOneWidget);
  });

  testWidgets('a wrong amount is not treated as 0', (t) async {
    await t.open(paid());
    await open(t);
    await t.fill('Emergency today (optional)', '5.001');
    expect(find.text('Check the emergency amount.'), findsOneWidget);
    expect(find.textContaining('stay covered'), findsNothing);
  });

  testWidgets('a big bill can be saved for', (t) async {
    final store = paid();
    await t.open(store);
    await t.go(find.byIcon(Icons.calendar_month_outlined).last);
    await t.go('Insurance');
    await t.go('Save for this bill');
    await t.go('Save goal');
    final g = store.value!.goals.single;
    expect((g.name, g.target, g.day), ('Insurance', 1200000, today() + 70));
  });

  testWidgets('a compared item can wait as a goal', (t) async {
    final store = paid();
    await t.open(store);
    await t.go('Try price');
    await t.fill('Cash price', '20000');
    await t.go('Compare ways to buy');
    await t.go('Keep it as a goal');
    await t.fill('Name', 'Phone');
    await t.go('Save goal');
    final g = store.value!.goals.single;
    expect((g.name, g.target, g.day > today()), ('Phone', 2000000, true));
    expect(store.value!.plan.cash, 1500000);
  });

  testWidgets('what-if amounts stay hidden, and it fits every size', (t) async {
    await t.open(paid());
    await t.go(find.byTooltip('Hide amounts'));
    await open(t);
    await t.fill('Emergency today (optional)', '5000');
    expect(find.textContaining(RegExp('₱[0-9]')), findsNothing);
    await t.quit();
    await t.everySize(() => paid(goal: true), () async {
      await open(t);
      await t.fill('Emergency today (optional)', '5000');
      await t.go('Open Trip');
    });
  });
}
