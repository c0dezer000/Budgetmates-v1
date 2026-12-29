import 'package:budgetmates/data/records.dart';
import 'package:budgetmates/format.dart';
import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import 'driver.dart';
import 'helpers.dart';

MemoryRecords busy() {
  final r = records(
    bills: [
      bill('Rent', 600000, 3),
      bill('Late', 1000, -2),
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
      plan: r.plan
          .spend('e', today(), 'Lunch', 25000)
          .reserve('r', today(), 'g', 'Laptop', 100000),
      goals: [Goal('g', 'Laptop', 4500000, today() + 90)],
    ),
  );
}

void main() {
  for (final (i, name) in [
    'Home',
    'Activity',
    'Planner',
    'Goals',
    'Assistant',
  ].indexed) {
    testWidgets('$name can be used by everyone', (t) async {
      await t.everySize(busy, () async {
        // Narrow phones only show the name of the open tab.
        await t.tap(find.byType(NavigationDestination).at(i));
        await t.pumpAndSettle();
        final bar = t.widget<NavigationBar>(find.byType(NavigationBar));
        expect(bar.selectedIndex, i);
        expect(
          find.text(
            const [
              'Hello, Test',
              'Search activity',
              'Until payday',
              'Laptop',
              'Assistant',
            ][i],
            skipOffstage: false,
          ),
          findsWidgets,
        );
      });
    });
  }

  testWidgets('a new install can be used by everyone', (t) async {
    await t.everySize(() => MemoryRecords(null), () async {});
  });

  testWidgets('settings can be used by everyone', (t) async {
    await t.everySize(busy, () => t.go(find.byTooltip('Plan settings')));
  });
}
