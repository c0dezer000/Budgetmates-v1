import 'package:budgetmates/data/records.dart';
import 'package:budgetmates/format.dart';
import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import 'driver.dart';
import 'helpers.dart';

MemoryRecords saving({int goals = 1}) {
  final r = records(
    bills: [
      bill('Rent', 600000, 3),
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
      goals: [
        Goal('g', 'Laptop', 1000000, today() + 60),
        if (goals > 1) Goal('h', 'Trip', 500000, today() + 90),
      ],
    ),
  );
}

void main() {
  Future<void> goals(WidgetTester t) => t.go(Icons.flag_outlined);
  Future<void> open(WidgetTester t) async {
    await t.go(find.byIcon(Icons.flag_outlined).first);
    await t.go('Laptop');
  }

  testWidgets('setting money aside lowers the limit, and it can come back', (
    t,
  ) async {
    final store = saving();
    await t.open(store);
    expect(find.text('₱8,000'), findsOneWidget);
    await open(t);
    await t.go('Set money aside');
    await t.fill('Amount', '9000');
    expect(
      find.textContaining('₱1,000 more than you can spare'),
      findsOneWidget,
    );
    await t.fill('Amount', '3000');
    expect(find.textContaining('goes down to ₱5,000'), findsOneWidget);
    await t.go('Set aside');
    expect(find.text('Still to save'), findsOneWidget);
    expect(find.text('₱7,000'), findsOneWidget);
    await t.go('Take money back');
    await t.fill('Amount', '1000');
    await t.go('Take back');
    await t.go(find.byTooltip('Close'));
    await t.home();
    expect(find.text('₱6,000'), findsWidgets);
    expect(store.value!.plan.savedFor('g'), 200000);
    expect(store.value!.plan.netWorth.total, 1500000);
  });

  testWidgets('removing a goal returns its money', (t) async {
    final store = saving();
    store.value = store.value!.copy(
      plan: store.value!.plan.reserve('r', today(), 'g', 'Laptop', 300000),
    );
    await t.open(store);
    await open(t);
    await t.go('Remove goal');
    expect(find.textContaining('₱3,000 goes back'), findsOneWidget);
    await t.go('Confirm');
    expect(store.value!.plan.cash, 1500000);
    expect(store.value!.goals.single.removed, isTrue);
    expect(find.text('Laptop'), findsNothing);
  });

  testWidgets('buying uses the goal money and closes the goal once', (t) async {
    final store = saving();
    store.value = store.value!.copy(
      plan: store.value!.plan.reserve('r', today(), 'g', 'Laptop', 300000),
    );
    await t.open(store);
    await open(t);
    await t.go('Compare ways to buy');
    expect(find.textContaining('Counts the ₱3,000'), findsOneWidget);
    expect(store.saves, 0);
    await t.go('I paid cash');
    await t.go('Record purchase');
    final p = store.value!.plan;
    expect((p.cash, p.savedFor('g'), store.saves), (500000, 0, 1));
    expect(store.value!.goals.single.removed, isTrue);
  });

  testWidgets('goal money is not offered for paying a bill', (t) async {
    final store = saving();
    store.value = store.value!.copy(
      plan: store.value!.plan.reserve('r', today(), 'g', 'Laptop', 300000),
    );
    await t.open(store);
    await t.go('Expense');
    expect(find.text('Paid from'), findsNothing);
  });

  testWidgets('goals are planned together, and the order is kept', (t) async {
    final store = saving(goals: 2);
    await t.open(store);
    await goals(t);
    await t.go('Plan goals together');
    await t.fill('Save on every payday', '5000');
    // Laptop takes 2 paydays, then Trip 1.
    expect(find.text('Reached ${dateLabel(today() + 27)}'), findsOneWidget);
    expect(find.text('Reached ${dateLabel(today() + 41)}'), findsOneWidget);
    await t.go(find.byTooltip('Move Trip up'));
    expect(store.value!.goals.map((g) => g.name), ['Trip', 'Laptop']);
    expect(find.text('Reached ${dateLabel(today() + 13)}'), findsOneWidget);
  });

  testWidgets('an emergency fund starts from the entered bills', (t) async {
    await t.open(MemoryRecords(records()));
    await t.go(find.byIcon(Icons.flag_outlined).first);
    await t.go('Start an emergency fund');
    // One-time bills of 11,200 are 933.34 a month over a year.
    expect(find.textContaining('₱933.34 a month'), findsOneWidget);
    expect(find.text('2800.02'), findsOneWidget);
  });

  testWidgets('goal amounts stay hidden', (t) async {
    await t.open(saving(goals: 2));
    await t.go(find.byTooltip('Hide amounts'));
    await open(t);
    expect(find.textContaining('₱'), findsNothing);
    await t.go('Set money aside');
    expect(find.text('Set aside'), findsNothing);
  });

  testWidgets('goal screens fit every size', (t) async {
    await t.everySize(() => saving(goals: 2), () async {
      await open(t);
      await t.go('Set money aside');
      await t.go(find.byTooltip('Close'));
      await t.go('Edit goal');
      await t.go(find.byTooltip('Close'));
      await t.go(find.byTooltip('Close'));
      await t.go('Plan goals together');
      await t.fill('Save on every payday', '5000');
    });
  });
}
