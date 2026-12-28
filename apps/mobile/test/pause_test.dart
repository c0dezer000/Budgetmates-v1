import 'package:budgetmates/format.dart';
import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:flutter_test/flutter_test.dart';

import 'driver.dart';
import 'helpers.dart';

void main() {
  /// ₱1,000 a week from today.
  MemoryRecords weekly() => MemoryRecords(
    records(
      bills: [
        Schedule(
          id: 'gym',
          name: 'Gym',
          flow: Flow.bill,
          amount: 100000,
          first: today(),
          repeat: Repeat.weekly,
        ),
      ],
    ),
  );

  testWidgets('a yearly bill can be added and is saved as yearly', (t) async {
    final store = MemoryRecords(records(bills: []));
    await t.open(store);
    await t.go('Add bill');
    await t.fill('Name', 'Insurance');
    await t.fill('Amount', '5000');
    await t.go(find.textContaining('Due · Choose date'));
    await t.go('OK');
    await t.go('Every year');
    await t.go('Save bill');
    final s = store.value!.plan.schedules.single;
    expect((s.repeat.everyMonths, s.repeat.everyDays), (12, null));
    expect(find.textContaining('Every year'), findsOneWidget);
    // Editing starts from the same choice.
    await t.go('Insurance');
    await t.go('Edit');
    await t.go('This and later dates');
    await t.go('Save changes');
    expect(find.text('Nothing has changed yet.'), findsOneWidget);
  });

  testWidgets('setup offers no yearly pay', (t) async {
    await t.open(MemoryRecords());
    await t.go('Set up my budget');
    expect(find.text('Every month'), findsOneWidget);
    expect(find.text('Every year'), findsNothing);
  });

  testWidgets('a pause leaves dates out, and all can come back', (t) async {
    final store = weekly();
    await t.open(store);
    // Two of them are due before payday: 15,000 - 1,000 - 2,000.
    expect(find.text('₱12,000'), findsOneWidget);
    await t.go('Gym');
    await t.go('Pause');
    await t.go('Pause');
    expect(find.text('Choose a date.'), findsOneWidget);
    expect(store.saves, 0);
    await store.save(
      store.value!.copy(
        plan: store.value!.plan.pause('gym@${today()}', today() + 14),
      ),
    );
    await t.quit();
    await t.open(store);
    expect(find.text('₱14,000'), findsOneWidget);
    await t.planner();
    await t.go(find.textContaining('Skipped · ${dateLabel(today())}'));
    await t.go('Bring back all from here');
    expect(store.value!.plan.skipped('gym'), isEmpty);
    await t.home();
    expect(find.text('₱12,000'), findsOneWidget);
  });

  testWidgets('choosing a day in the pause form pauses until then', (t) async {
    final store = weekly();
    await t.open(store);
    await t.go('Gym');
    await t.go('Pause');
    await t.go(find.textContaining('Starts again'));
    await t.go('OK');
    await t.go('Pause');
    expect(store.value!.plan.skipped('gym'), hasLength(1));
  });

  testWidgets('the pause form fits every size', (t) async {
    await t.everySize(weekly, () async {
      await t.go('Gym');
      await t.go('Pause');
    });
  });
}
