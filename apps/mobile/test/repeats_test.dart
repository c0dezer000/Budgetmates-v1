import 'dart:async';

import 'package:budgetmates/data/records.dart';
import 'package:budgetmates/format.dart';
import 'package:budgetmates/main.dart';
import 'package:budgetmates/style.dart';
import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import 'driver.dart' show fieldOf;
import 'helpers.dart';

/// Regular pay every two weeks, so results do not depend on the month.
Schedule pay(int inDays, [int amount = 1000000]) => Schedule(
  id: 'pay',
  name: 'Salary',
  flow: Flow.income,
  amount: amount,
  first: today() + inDays,
  repeat: Repeat.everyTwoWeeks,
);

MemoryRecords paid(int inDays, {List<Schedule>? bills}) {
  final r = records(bills: bills);
  return MemoryRecords(r.copy(plan: r.plan.addSchedule(pay(inDays))));
}

/// A phone that cannot finish deleting yet.
class HalfDeleted extends MemoryRecords {
  bool stuck = true;
  HalfDeleted(super.value);
  @override
  Future<void> erase() async {
    value = null;
    if (stuck) throw StateError('storage');
  }

  @override
  Future<Records?> load() async {
    if (value == null && stuck) {
      throw const RecordsProblem('Deleting did not finish');
    }
    return value;
  }
}

extension on WidgetTester {
  Future<void> open(
    RecordStore store, {
    double width = 390,
    double text = 1,
    Brightness mode = Brightness.light,
  }) async {
    view.physicalSize = Size(width, 2000);
    view.devicePixelRatio = 1;
    addTearDown(view.reset);
    await pumpWidget(
      MaterialApp(
        theme: theme(mode),
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(
            disableAnimations: true,
            textScaler: TextScaler.linear(text),
          ),
          child: child!,
        ),
        home: Payday(store: store),
      ),
    );
    await pumpAndSettle();
  }

  Future<void> go(Object what) async {
    final found = what is String
        ? find.text(what)
        : what is IconData
        ? find.byIcon(what)
        : what as Finder;
    await ensureVisible(found.last);
    await pumpAndSettle();
    await tap(found.last);
    await pumpAndSettle();
  }

  Future<void> fill(String label, String text) async {
    await enterText(fieldOf(label), text);
    await pumpAndSettle();
  }

  /// Taps outside the open sheet.
  Future<void> close() async {
    await tapAt(const Offset(10, 10));
    await pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
  }

  Future<void> planner() => go(Icons.calendar_month_outlined);
  Future<void> activity() => go(Icons.swap_horiz);
  Future<void> home() => go(Icons.home_outlined);
}

void main() {
  testWidgets('regular pay replaces the plain payday', (tester) async {
    final store = MemoryRecords(records());
    await tester.open(store);
    await tester.planner();
    await tester.go('Add pay');
    await tester.fill('Name', 'Salary');
    await tester.fill('Amount', '10000');
    // The payday entered at setup is already chosen.
    expect(
      find.textContaining('Next pay · ${dateLabel(today() + 13)}'),
      findsOneWidget,
    );
    await tester.go('Every 2 weeks');
    await tester.go('Save pay');
    final plan = store.value!.plan;
    expect(plan.nextPayday, isNull);
    expect(plan.schedules.last.flow, Flow.income);
    expect(plan.schedules.last.first, today() + 13);
    expect(plan.schedules.last.repeat.everyDays, 14);
    expect(find.text('Salary'), findsOneWidget);
    expect(find.textContaining('Every 2 weeks'), findsOneWidget);
    await tester.home();
    expect(find.text('₱2,800'), findsOneWidget);
    // It is not due yet, so Home does not ask about it.
    expect(find.text('Salary'), findsNothing);
  });

  testWidgets('twice a month needs a valid second day', (tester) async {
    final store = MemoryRecords(records());
    await tester.open(store);
    await tester.planner();
    await tester.go('Add pay');
    await tester.fill('Name', 'Salary');
    await tester.fill('Amount', '10000');
    await tester.go('Twice a month');
    final first = today() + 13, other = first.dayOfMonth == 9 ? 24 : 9;
    for (final wrong in ['', '0', '32', 'x', '${first.dayOfMonth}']) {
      await tester.fill('Other day of the month', wrong);
      await tester.go('Save pay');
      expect(store.saves, 0, reason: wrong);
      expect(find.textContaining('from 1 to 31'), findsOneWidget);
    }
    await tester.fill('Other day of the month', '$other');
    await tester.go('Save pay');
    expect(
      store.value!.plan.schedules.last.repeat.monthDays,
      [first.dayOfMonth, other]..sort(),
    );
  });

  testWidgets('pay due today shows on Home and can be received', (
    tester,
  ) async {
    final store = paid(0);
    await tester.open(store);
    expect(find.text('Salary'), findsOneWidget);
    await tester.go('Salary');
    await tester.go('Record full pay received today');
    expect(store.value!.plan.cash, 2500000);
    expect(find.text('Salary'), findsNothing);
    expect(find.text('Before ${dateLabel(today() + 14)}'), findsOneWidget);
    // 25,000 less 11,200 in bills and the 1,000 buffer.
    expect(find.text('₱12,800'), findsOneWidget);
  });

  testWidgets('pay received in part does not count the rest', (tester) async {
    final store = paid(0);
    await tester.open(store);
    await tester.go('Salary');
    await tester.go('Received part');
    await tester.fill('Amount received', '6000');
    await tester.go('Record pay');
    expect(store.value!.plan.cash, 2100000);
    expect(find.text('₱8,800'), findsOneWidget);
    expect(find.text('₱4,000'), findsOneWidget);
    await tester.go('See breakdown');
    expect(find.textContaining('not counted'), findsOneWidget);
  });

  testWidgets('part payment leaves the rest due', (tester) async {
    final store = MemoryRecords(records());
    await tester.open(store);
    await tester.go('Rent');
    await tester.go('Pay part');
    for (final wrong in ['', '0', '6000.01']) {
      await tester.fill('Amount paid', wrong);
      await tester.go('Record payment');
      expect(store.saves, 0, reason: wrong);
      expect(find.textContaining('up to ₱6,000'), findsOneWidget);
    }
    await tester.fill('Amount paid', '2000');
    await tester.go('Record payment');
    expect(store.value!.plan.cash, 1300000);
    expect(find.text('₱4,000'), findsOneWidget);
    expect(find.textContaining('₱2,000 paid'), findsOneWidget);
    // Paying a bill never changes what is safe to spend.
    expect(find.text('₱2,800'), findsOneWidget);
    await tester.go('Rent');
    await tester.go('Record full payment today');
    expect(store.value!.plan.cash, 900000);
    expect(find.text('Rent'), findsNothing);
    expect(find.text('₱2,800'), findsOneWidget);
    expect(store.value!.plan.journal.entries.length, 2);
  });

  testWidgets('double tap records one part payment', (tester) async {
    final store = MemoryRecords(records())..gate = Completer<void>();
    await tester.open(store);
    await tester.go('Rent');
    await tester.go('Pay part');
    await tester.fill('Amount paid', '2000');
    await tester.tap(find.text('Record payment'));
    await tester.tap(find.text('Record payment'), warnIfMissed: false);
    await tester.pump();
    store.gate!.complete();
    await tester.pumpAndSettle();
    expect(store.saves, 1);
    expect(store.value!.plan.cash, 1300000);
  });

  testWidgets('failed part payment keeps the amount', (tester) async {
    final store = MemoryRecords(records())..gate = Completer<void>();
    await tester.open(store);
    await tester.go('Rent');
    await tester.go('Pay part');
    await tester.fill('Amount paid', '2000');
    await tester.tap(find.text('Record payment'));
    await tester.pump();
    store.gate!.completeError(Exception('storage'));
    await tester.pumpAndSettle();
    expect(find.text('Could not save. Please retry.'), findsOneWidget);
    store.gate = null;
    await tester.go('Record payment');
    expect(store.value!.plan.cash, 1300000);
  });

  testWidgets('repeating bill returns after payment, then stops', (
    tester,
  ) async {
    final store = MemoryRecords(records(bills: []));
    await tester.open(store);
    await tester.go('Add bill');
    await tester.fill('Name', 'Internet');
    await tester.fill('Amount', '1200');
    await tester.go(find.textContaining('Due · Choose date'));
    await tester.go('OK');
    await tester.go('Every week');
    await tester.go('Save bill');
    // Two fall due before payday, 13 days ahead.
    expect(find.text('₱11,600'), findsOneWidget);
    await tester.go('Internet');
    await tester.go('Record full payment today');
    expect(
      find.textContaining('Due · ${dateLabel(today() + 7)}'),
      findsOneWidget,
    );
    expect(find.text('₱11,600'), findsOneWidget);
    await tester.go('Internet');
    await tester.go('Stop repeating');
    await tester.go('Confirm');
    expect(find.text('Internet'), findsNothing);
    expect(find.text('₱12,800'), findsOneWidget);
    expect(store.value!.plan.schedules.length, 1);
    await tester.activity();
    expect(find.text('Internet'), findsOneWidget);
    // The paid date is still on record, so undo would restore it.
    await tester.go('Internet');
    await tester.go('Reverse entry');
    expect(find.textContaining('unpaid bill will be restored'), findsOneWidget);
  });

  testWidgets('a bill can repeat a fixed number of times', (tester) async {
    final store = MemoryRecords(records(bills: []));
    await tester.open(store);
    await tester.go('Add bill');
    await tester.fill('Name', 'Phone plan');
    await tester.fill('Amount', '500');
    await tester.go(find.textContaining('Due · Choose date'));
    await tester.go('OK');
    expect(find.text('Number of payments (optional)'), findsNothing);
    await tester.go('Every month');
    for (final wrong in ['0', '1.5', '1000']) {
      await tester.fill('Number of payments (optional)', wrong);
      await tester.go('Save bill');
      expect(store.saves, 0, reason: wrong);
    }
    await tester.fill('Number of payments (optional)', '3');
    await tester.go('Save bill');
    expect(store.value!.plan.schedules.single.times, 3);
  });

  testWidgets('cash correction adds an entry that can be undone', (
    tester,
  ) async {
    final store = MemoryRecords(records());
    await tester.open(store);
    await tester.activity();
    await tester.go('Correct cash');
    await tester.fill('Cash you have now', '15000');
    await tester.go('Save correction');
    expect(store.saves, 0);
    expect(find.textContaining('already matches'), findsOneWidget);
    await tester.fill('Cash you have now', '14500');
    expect(find.textContaining('−₱500'), findsOneWidget);
    await tester.go('Save correction');
    expect(store.value!.plan.cash, 1450000);
    expect(store.value!.plan.opening, 1500000);
    expect(find.textContaining('Corrected · '), findsOneWidget);
    await tester.home();
    expect(find.text('₱2,300'), findsOneWidget);
    await tester.activity();
    await tester.go('Cash correction');
    await tester.go('Reverse entry');
    await tester.go('Confirm');
    await tester.home();
    expect(find.text('₱2,800'), findsOneWidget);
    expect(store.value!.plan.journal.entries.length, 2);
  });

  testWidgets('hidden amounts stay hidden in the new forms', (tester) async {
    final store = paid(0);
    await tester.open(store);
    await tester.go(find.byTooltip('Hide amounts'));
    await tester.go('Rent');
    await tester.go('Pay part');
    expect(find.textContaining('₱'), findsNothing);
    expect(find.text('Record payment'), findsNothing);
    await tester.activity();
    await tester.go('Correct cash');
    expect(find.text('Save correction'), findsNothing);
    expect(find.textContaining('₱'), findsNothing);
  });

  testWidgets('settings do not ask for a payday when pay is regular', (
    tester,
  ) async {
    final store = paid(13);
    await tester.open(store);
    await tester.go(find.byTooltip('Plan settings'));
    expect(find.textContaining('Next payday · '), findsNothing);
    await tester.enterText(find.byType(TextField).last, '500');
    await tester.go('Save changes');
    expect(store.value!.plan.buffer, 50000);
    expect(store.value!.plan.nextPayday, isNull);
    expect(find.text('₱3,300'), findsOneWidget);
  });

  testWidgets('stopping pay asks for a payday again', (tester) async {
    final store = paid(13);
    await tester.open(store);
    await tester.planner();
    await tester.go('Salary');
    await tester.go('Stop repeating');
    await tester.go('Confirm');
    await tester.home();
    expect(find.text('Payday needed'), findsOneWidget);
    await tester.go('Set next payday');
    expect(find.textContaining('Next payday · '), findsOneWidget);
  });

  testWidgets('price check looks past payday and names a safe day', (
    tester,
  ) async {
    final store = paid(13);
    await tester.open(store);
    await tester.go('Try price');
    await tester.fill('Cash price', '4000');
    expect(find.text('Buffer gap ₱1,200'), findsOneWidget);
    expect(
      find.text('First below buffer on ${dateLabel(today() + 10)}'),
      findsOneWidget,
    );
    // On payday itself, cash goes out before pay comes in.
    expect(find.text('Earliest safe day'), findsOneWidget);
    expect(find.text(dateLabel(today() + 14)), findsOneWidget);
    await tester.fill('Cash price', '2000');
    expect(find.text('₱800 left to spend'), findsOneWidget);
    expect(find.text('Earliest safe day'), findsNothing);
    expect(store.saves, 0);
  });

  testWidgets('price check shows a gap that only comes after payday', (
    tester,
  ) async {
    // Safe until payday, but tuition after payday needs the cash.
    final store = paid(
      13,
      bills: [bill('Rent', 600000, 3), bill('Tuition', 1700000, 20)],
    );
    await tester.open(store);
    await tester.go('Try price');
    await tester.fill('Cash price', '3000');
    // 15,000 − 3,000 − 6,000 + 10,000 − 17,000 = −1,000.
    expect(find.text('Buffer gap ₱2,000'), findsOneWidget);
    expect(
      find.text('First below buffer on ${dateLabel(today() + 20)}'),
      findsOneWidget,
    );
    expect(find.text('−₱1,000'), findsOneWidget);
  });

  testWidgets('price check says when the plan is already short', (
    tester,
  ) async {
    final store = paid(
      13,
      bills: [bill('Rent', 600000, 3), bill('Tuition', 2000000, 20)],
    );
    await tester.open(store);
    await tester.go('Try price');
    await tester.fill('Cash price', '100');
    expect(find.textContaining('even without this purchase'), findsOneWidget);
  });

  testWidgets('lowest cash is the lowest of the whole check', (tester) async {
    // Weekly pay cannot keep up, so the second shortage is the worse one.
    final weekly = Schedule(
      id: 'pay',
      name: 'Salary',
      flow: Flow.income,
      amount: 100000,
      first: today() + 3,
      repeat: Repeat.weekly,
    );
    final r = records(
      cash: 100000,
      buffer: 10000,
      bills: [bill('One', 145000, 4), bill('Two', 145000, 11)],
    );
    final store = MemoryRecords(r.copy(plan: r.plan.addSchedule(weekly)));
    await tester.open(store);
    await tester.go('Try price');
    await tester.fill('Cash price', '500');
    expect(find.text('Buffer gap ₱500'), findsOneWidget);
    expect(find.text('−₱400'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Lowest cash · ${dateLabel(today() + 11)}'),
      ),
      findsOneWidget,
    );
    expect(
      find.text('First below buffer on ${dateLabel(today() + 4)}'),
      findsOneWidget,
    );
    expect(find.text('₱50 · ${dateLabel(today() + 4)}'), findsOneWidget);
  });

  testWidgets('a form opened during a save keeps that save', (tester) async {
    final store = MemoryRecords(records())..gate = Completer<void>();
    await tester.open(store);
    await tester.go(find.byTooltip('Plan settings'));
    await tester.enterText(find.byType(TextField).last, '2000');
    await tester.tap(find.text('Save changes'));
    await tester.pump();
    await tester.close();
    await tester.go('Expense');
    store.gate!.complete();
    await tester.pumpAndSettle();
    // The finished save closes only its own form.
    expect(find.text('Save expense'), findsOneWidget);
    await tester.fill('Name', 'Lunch');
    await tester.fill('Amount', '350');
    await tester.go('Save expense');
    expect(store.value!.plan.buffer, 200000);
    expect(find.text('₱1,450'), findsOneWidget);
  });

  testWidgets('a payment that finishes late never closes the app', (
    tester,
  ) async {
    final store = MemoryRecords(records())..gate = Completer<void>();
    await tester.open(store);
    await tester.go('Rent');
    await tester.tap(find.text('Record full payment today'));
    await tester.pump();
    await tester.close();
    store.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Hello, Test'), findsOneWidget);
    expect(store.value!.plan.cash, 900000);
  });

  testWidgets('a failed delete never leaves old records to save', (
    tester,
  ) async {
    final store = HalfDeleted(records());
    await tester.open(store);
    await tester.scrollUntilVisible(find.text('Delete local plan'), 200);
    await tester.go('Delete local plan');
    await tester.go('Delete plan');
    expect(find.text('Hello, Test'), findsNothing);
    expect(find.textContaining('Deleting did not finish'), findsOneWidget);
    store.stuck = false;
    await tester.go('Could not open plan · Retry');
    expect(find.text('Set up my budget'), findsOneWidget);
    expect(store.saves, 0);
  });

  for (final width in [320.0, 390.0, 430.0]) {
    for (final mode in Brightness.values) {
      testWidgets('new forms fit $width $mode with large text', (tester) async {
        await tester.open(paid(0), width: width, text: 1.4, mode: mode);
        await tester.go('Salary');
        await tester.go('Received part');
        await tester.fill('Amount received', '6000');
        await tester.go('Record pay');
        await tester.planner();
        await tester.go('Add pay');
        await tester.go('Twice a month');
        await tester.close();
        await tester.go('Add bill');
        await tester.go('Every month');
        await tester.close();
        await tester.activity();
        await tester.go('Correct cash');
        await tester.close();
        await tester.home();
        await tester.go('Try price');
        await tester.fill('Cash price', '40000');
        await tester.scrollUntilVisible(
          find.text('Earliest safe day'),
          100,
          scrollable: find
              .descendant(
                of: find.byType(BottomSheet),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(find.text('Earliest safe day'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
