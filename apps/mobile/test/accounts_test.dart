import 'package:budgetmates/format.dart';
import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import 'driver.dart';
import 'helpers.dart';

/// ₱9,000 of the cash is in a bank, and ₱3,000 is owed on a card.
MemoryRecords several({List<Schedule>? bills}) {
  final r = records(bills: bills);
  return MemoryRecords(
    r.copy(
      plan: r.plan
          .addAccount(
            const Account('cash:b', 'BPI', AccountKind.bank, digits: '1234'),
            today(),
            balance: 900000,
            counted: true,
          )
          .addAccount(
            const Account('debt:v', 'Visa', AccountKind.credit),
            today(),
            balance: 300000,
          ),
    ),
  );
}

void main() {
  Plan plan(MemoryRecords s) => s.value!.plan;

  testWidgets('money already in cash is not counted twice', (t) async {
    final store = MemoryRecords(records());
    await t.open(store);
    await t.go('Accounts and net worth');
    await t.go('Add account');
    await t.fill('Name', 'BPI');
    await t.fill('Balance today', '9000');
    await t.go('Save account');
    expect(
      find.text('Choose whether this money is already in your cash.'),
      findsOneWidget,
    );
    expect(store.saves, 0);
    await t.go('Yes, already counted');
    await t.go('Save account');
    expect(plan(store).cash, 1500000);
    expect(plan(store).balanceOf('cash'), 600000);
    // The open list follows the saved plan.
    expect(find.text('₱9,000'), findsWidgets);
    await t.go(find.byTooltip('Close'));
    expect(find.text('₱2,800'), findsOneWidget);
  });

  testWidgets('uncounted money raises the limit, a card never does', (t) async {
    final store = MemoryRecords(records());
    await t.open(store);
    await t.go('Accounts and net worth');
    await t.go('Add account');
    await t.go('E-wallet');
    await t.fill('Name', 'GCash');
    await t.fill('Balance today', '200');
    await t.go('No, not counted yet');
    await t.go('Save account');
    await t.go('Add account');
    await t.go('Credit card or loan');
    await t.fill('Name', 'Visa');
    expect(find.text('Is this money already in your cash?'), findsNothing);
    await t.fill('You owe today', '5000');
    await t.go('Save account');
    await t.go(find.byTooltip('Close'));
    expect(find.text('₱3,000'), findsWidgets);
    expect(plan(store).netWorth, (
      liquid: 1520000,
      saved: 0,
      owed: 500000,
      total: 1020000,
    ));
  });

  testWidgets('a full account number is refused', (t) async {
    final store = MemoryRecords(records());
    await t.open(store);
    await t.go('Accounts and net worth');
    await t.go('Add account');
    await t.fill('Name', 'BPI');
    await t.fill('Balance today', '0');
    await t.fill('Last 4 digits (optional)', '123456789');
    await t.go('Save account');
    expect(find.textContaining('only the last 4 digits'), findsOneWidget);
    expect(store.saves, 0);
  });

  testWidgets('moving money records one move, not spending', (t) async {
    final store = several();
    await t.open(store);
    await t.go('Accounts and net worth');
    await t.go('Move money');
    await t.go(find.widgetWithText(ChoiceChip, 'Visa'));
    await t.fill('Amount', '1000');
    expect(find.textContaining('You will owe less'), findsOneWidget);
    await t.go('Save move');
    expect(plan(store).balanceOf('debt:v'), -200000);
    expect(plan(store).cash, 1400000);
    await t.go(find.byTooltip('Close'));
    await t.activity();
    expect(find.textContaining('Moved · '), findsOneWidget);
    await t.go('Cash to Visa');
    expect(find.text('Correct entry'), findsNothing);
    await t.go('Reverse entry');
    await t.go('Confirm');
    expect(plan(store).cash, 1500000);
  });

  testWidgets('spending from another account and fixing it', (t) async {
    final store = several();
    await t.open(store);
    await t.go('Expense');
    await t.fill('Name', 'Lunch');
    await t.fill('Amount', '350');
    await t.go('BPI ··1234');
    await t.go('Save expense');
    expect(plan(store).balanceOf('cash:b'), 865000);
    expect(find.text('₱2,450'), findsOneWidget);
    await t.activity();
    expect(find.textContaining('· BPI'), findsOneWidget);
    await t.go('Lunch');
    await t.go('Correct entry');
    await t.go('Visa');
    expect(find.textContaining('Cash goes up by ₱350'), findsOneWidget);
    await t.go('Save correction');
    expect(plan(store).netWorth.owed, 335000);
    await t.home();
    expect(find.text('₱2,800'), findsOneWidget);
  });

  testWidgets('income has no card to go into', (t) async {
    await t.open(several());
    await t.go('Income');
    expect(find.text('BPI ··1234'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Visa'), findsNothing);
  });

  testWidgets('a full payment asks for the account and day', (t) async {
    final store = several();
    await t.open(store);
    await t.go('Rent');
    await t.go('Record full payment today');
    await t.go('BPI ··1234');
    expect(find.textContaining('Date · '), findsOneWidget);
    await t.go('Record payment');
    expect(plan(store).balanceOf('cash:b'), 300000);
    expect(
      plan(store).left(plan(store).schedules.first.through(today() + 5).first),
      0,
    );
    expect(find.text('₱2,800'), findsOneWidget);
  });

  testWidgets('a card bill pays the card down', (t) async {
    final store = several(bills: []);
    await t.open(store);
    await t.go('Accounts and net worth');
    await t.go('Visa');
    expect(find.textContaining('No bill in Planner pays this'), findsOneWidget);
    await t.go(find.byTooltip('Close'));
    await t.go(find.byTooltip('Close'));
    await t.go('Add bill');
    await t.fill('Name', 'Visa bill');
    await t.fill('Amount', '2000');
    await t.go(find.textContaining('Due · Choose date'));
    await t.go('OK');
    await t.go(find.widgetWithText(ChoiceChip, 'Visa'));
    await t.go('Save bill');
    expect(availableUntilPayday(plan(store), today()).amount, 1200000);
    await t.go('Visa bill');
    await t.go('Record full payment today');
    // It cannot be paid with itself.
    expect(find.widgetWithText(ChoiceChip, 'Visa'), findsNothing);
    await t.go('Record payment');
    expect(plan(store).netWorth.owed, 100000);
    expect(availableUntilPayday(plan(store), today()).amount, 1200000);
  });

  testWidgets('correct, rename and archive an account', (t) async {
    final store = several();
    await t.open(store);
    await t.activity();
    await t.go('Correct cash');
    await t.go('BPI ··1234');
    expect(find.textContaining('must be 0 first'), findsOneWidget);
    await t.go('Correct balance');
    await t.fill('Balance now', '0');
    await t.go('Save correction');
    expect(plan(store).cash, 600000);
    await t.go('Edit name');
    await t.fill('Name', 'Old BPI');
    await t.fill('Last 4 digits (optional)', '');
    await t.go('Save changes');
    expect(find.text('Old BPI'), findsWidgets);
    await t.go('Archive');
    expect(plan(store).account('cash:b')!.archived, isTrue);
    await t.go('Bring back');
    expect(plan(store).account('cash:b')!.archived, isFalse);
  });

  testWidgets('hidden amounts stay hidden in accounts', (t) async {
    await t.open(several());
    await t.go(find.byTooltip('Hide amounts'));
    await t.go('Accounts and net worth');
    expect(find.textContaining('₱'), findsNothing);
    await t.go('BPI ··1234');
    expect(find.textContaining('₱'), findsNothing);
    await t.go('Correct balance');
    expect(find.text('Save correction'), findsNothing);
  });

  testWidgets('account screens fit every size', (t) async {
    await t.everySize(several, () async {
      await t.go('Accounts and net worth');
      await t.go('Move money');
      await t.go(find.byTooltip('Close'));
      await t.go('Add account');
      await t.fill('Balance today', '5');
      await t.go(find.byTooltip('Close'));
      await t.go('Visa');
    });
  });
}
