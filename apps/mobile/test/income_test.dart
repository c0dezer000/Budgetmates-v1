import 'package:budgetmates/format.dart';
import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:flutter_test/flutter_test.dart';

import 'driver.dart';
import 'helpers.dart';

void main() {
  testWidgets('a one-time uncertain pay never moves the limit', (t) async {
    final store = MemoryRecords(records());
    await t.open(store);
    await t.planner();
    await t.go('Income by month');
    await t.go('Add pay');
    await t.fill('Name', 'Side work');
    await t.fill('Amount', '3000');
    await t.go('Once');
    await t.go('I can count on this pay');
    expect(find.textContaining('Nothing counts on this pay'), findsOneWidget);
    await t.fill('Before deductions (optional)', '2999');
    await t.go('Save pay');
    expect(
      find.textContaining('cannot be less than what arrives'),
      findsOneWidget,
    );
    await t.fill('Before deductions (optional)', '3500');
    await t.go('Save pay');
    final s = store.value!.plan.schedules.last;
    expect((s.reliable, s.gross, s.amount), (false, 350000, 300000));
    expect(store.value!.plan.nextPayday, today() + 13);
    expect(find.textContaining('May come · '), findsWidgets);
    await t.go(find.byTooltip('Close'));
    await t.home();
    expect(find.text('₱2,800'), findsOneWidget);
  });

  testWidgets('income shows late, received and extra money', (t) async {
    final r = records(bills: []);
    final store = MemoryRecords(
      r.copy(
        plan: r.plan
            .addSchedule(
              Schedule(
                id: 'pay',
                name: 'Salary',
                flow: Flow.income,
                amount: 100000,
                first: today(),
                repeat: Repeat.monthly([today().dayOfMonth]),
              ),
            )
            .settle('p', 'pay@${today()}', today(), 40000)
            .receive('g', today(), 'Gift', 5000),
      ),
    );
    await t.open(store);
    await t.planner();
    await t.go('Income by month');
    expect(find.text('₱450'), findsOneWidget);
    expect(find.text('₱400'), findsOneWidget);
    expect(find.text('₱600'), findsWidgets);
    expect(find.text('Other income received'), findsOneWidget);
    await t.go(find.byTooltip('Previous month'));
    expect(find.text('No income in this month.'), findsOneWidget);
  });

  testWidgets('a refund comes back to its account and blocks undo', (t) async {
    final r = records();
    final store = MemoryRecords(
      r.copy(
        plan: r.plan
            .addAccount(
              const Account('debt:v', 'Visa', AccountKind.credit),
              today(),
            )
            .spend('s', today(), 'Shoes', 90000, account: 'debt:v'),
      ),
    );
    await t.open(store);
    await t.activity();
    await t.go('Shoes');
    await t.go('Record a refund');
    await t.fill('Amount returned', '900.01');
    await t.go('Record refund');
    expect(find.textContaining('Enter an amount up to ₱900'), findsOneWidget);
    await t.fill('Amount returned', '400');
    await t.go('Record refund');
    expect(store.value!.plan.netWorth.owed, 50000);
    expect(find.textContaining('Refund · '), findsOneWidget);
    await t.go(find.text('Shoes').last);
    expect(find.textContaining('₱400 came back'), findsOneWidget);
    expect(find.text('Reverse entry'), findsNothing);
    expect(find.text('Correct entry'), findsNothing);
    await t.go(find.byTooltip('Close'));
    await t.go(find.text('Shoes').first);
    expect(find.textContaining('Refund for the ₱900'), findsOneWidget);
    expect(find.text('Record a refund'), findsNothing);
    await t.go('Reverse entry');
    await t.go('Confirm');
    expect(store.value!.plan.netWorth.owed, 90000);
  });
}
