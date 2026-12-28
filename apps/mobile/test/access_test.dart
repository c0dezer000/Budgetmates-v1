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
  for (final (name, icon) in [
    ('Home', Icons.home_outlined),
    ('Activity', Icons.swap_horiz),
    ('Planner', Icons.calendar_month_outlined),
    ('Goals', Icons.flag_outlined),
    ('Assistant', Icons.auto_awesome_outlined),
  ]) {
    testWidgets('$name can be used by everyone', (t) async {
      await t.everySize(busy, () async {
        await t.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text(name),
          ),
        );
        await t.pumpAndSettle();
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
