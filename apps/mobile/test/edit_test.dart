import 'dart:async';

import 'package:budgetmates/data/records.dart';
import 'package:budgetmates/format.dart';
import 'package:budgetmates/main.dart';
import 'package:budgetmates/style.dart';
import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import 'helpers.dart';

/// ₱500 every week, in 2, 9 and 16 days. Payday is in 13 days.
MemoryRecords weekly({int? times}) => MemoryRecords(
  records(
    bills: [
      Schedule(
        id: 'net',
        name: 'Internet',
        flow: Flow.bill,
        amount: 50000,
        first: today() + 2,
        repeat: Repeat.weekly,
        times: times,
      ),
    ],
  ),
);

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
    await enterText(find.widgetWithText(TextField, label), text);
    await pumpAndSettle();
  }

  Future<void> planner() => go(Icons.calendar_month_outlined);
  Future<void> home() => go(Icons.home_outlined);
}

void main() {
  String net(int n) => 'net@${today() + n}';
  Occurrence? due(MemoryRecords s, int n) => s.value!.plan.occurrence(net(n));

  testWidgets('only this date gets a new amount', (tester) async {
    final store = weekly();
    await tester.open(store);
    expect(find.text('₱13,000'), findsOneWidget);
    await tester.go('Internet');
    await tester.go('Edit');
    expect(find.widgetWithText(TextField, 'Name'), findsNothing);
    await tester.go('Save changes');
    expect(find.text('Nothing has changed yet.'), findsOneWidget);
    await tester.fill('Amount', '800');
    await tester.go('Save changes');
    expect((due(store, 2)!.amount, due(store, 9)!.amount), (80000, 50000));
    expect(find.text('₱12,700'), findsOneWidget);
    await tester.go('Internet');
    expect(
      find.textContaining('Usually ₱500 on ${dateLabel(today() + 2)}'),
      findsOneWidget,
    );
  });

  testWidgets('this and later dates change together', (tester) async {
    final store = weekly();
    await tester.open(store);
    await tester.go('Internet');
    await tester.go('Edit');
    await tester.go('This and later dates');
    await tester.fill('Name', 'Fiber');
    await tester.fill('Amount', '700');
    await tester.go('Save changes');
    expect(find.text('Internet'), findsNothing);
    expect(find.textContaining('Every week'), findsOneWidget);
    expect(find.text('₱12,600'), findsOneWidget);
    expect(store.value!.plan.schedules.last.first, today() + 2);
  });

  testWidgets('a typed amount stays when the choice switches', (tester) async {
    final store = weekly();
    store.value = store.value!.copy(
      plan: store.value!.plan.changeDate(net(2), amount: 80000),
    );
    await tester.open(store);
    await tester.go('Internet');
    await tester.go('Edit');
    String amount() => tester
        .widget<TextField>(find.widgetWithText(TextField, 'Amount'))
        .controller!
        .text;
    expect(amount(), '800');
    await tester.go('This and later dates');
    expect(amount(), '500');
    await tester.fill('Amount', '650');
    await tester.go('Only this date');
    expect(amount(), '650');
  });

  testWidgets('a date moves, but not past the next one', (tester) async {
    final store = weekly();
    await tester.open(store);
    await tester.go('Internet');
    await tester.go('Edit');
    await tester.go(find.textContaining('Due · '));
    final picker = tester.widget<CalendarDatePicker>(
      find.byType(CalendarDatePicker),
    );
    Day day(DateTime d) => Day(d.year, d.month, d.day);
    expect(day(picker.firstDate), today());
    expect(day(picker.lastDate), today() + 9);
    picker.onDateChanged(
      DateTime(
        (today() + 5).year,
        (today() + 5).month,
        (today() + 5).dayOfMonth,
      ),
    );
    await tester.pumpAndSettle();
    await tester.go('OK');
    await tester.go('Save changes');
    expect(due(store, 2)!.day, today() + 5);
    expect(due(store, 9)!.day, today() + 9);
  });

  testWidgets('a skipped date leaves the limit and can come back', (
    tester,
  ) async {
    final store = weekly();
    await tester.open(store);
    await tester.go('Internet');
    await tester.go('Edit');
    await tester.go('Skip this date');
    expect(find.text('₱13,500'), findsOneWidget);
    expect(due(store, 2), isNull);
    await tester.planner();
    expect(find.text('Skipped'), findsOneWidget);
    await tester.go(find.textContaining('Skipped · '));
    await tester.go('Bring back this date');
    expect(find.text('Skipped'), findsNothing);
    await tester.home();
    expect(find.text('₱13,000'), findsOneWidget);
    expect(store.value!.plan.schedules.single.changes, isEmpty);
  });

  testWidgets('a skipped payday moves the limit to the next one', (
    tester,
  ) async {
    final r = records();
    final store = MemoryRecords(
      r.copy(
        plan: r.plan.addSchedule(
          Schedule(
            id: 'pay',
            name: 'Salary',
            flow: Flow.income,
            amount: 1000000,
            first: today() + 13,
            repeat: Repeat.everyTwoWeeks,
          ),
        ),
      ),
    );
    await tester.open(store);
    await tester.planner();
    await tester.go('Salary');
    await tester.go('Edit');
    expect(find.text('Edit pay'), findsOneWidget);
    await tester.go('Skip this date');
    expect(
      availableUntilPayday(store.value!.plan, today()).payday,
      today() + 27,
    );
  });

  testWidgets('a part paid date keeps what was paid', (tester) async {
    final store = weekly();
    store.value = store.value!.copy(
      plan: store.value!.plan.settle('p', net(2), today(), 20000),
    );
    await tester.open(store);
    await tester.go('Internet');
    await tester.go('Edit');
    expect(find.text('This and later dates'), findsNothing);
    expect(find.text('Skip this date'), findsNothing);
    await tester.fill('Amount', '100');
    await tester.go('Save changes');
    expect(find.textContaining('Enter at least that'), findsOneWidget);
    expect(store.saves, 0);
    await tester.fill('Amount', '400');
    await tester.go('Save changes');
    final plan = store.value!.plan;
    expect(plan.left(plan.occurrence(net(2))!), 20000);
  });

  testWidgets('a one-time bill can be renamed and repeated', (tester) async {
    final store = MemoryRecords(records(bills: [bill('Dues', 50000, 3)]));
    await tester.open(store);
    await tester.go('Dues');
    await tester.go('Edit');
    expect(find.text('Only this date'), findsNothing);
    await tester.fill('Name', 'Club dues');
    await tester.go('Every week');
    await tester.go('Save changes');
    expect(find.text('Dues'), findsNothing);
    expect(find.text('Club dues'), findsOneWidget);
    expect(find.text('₱13,000'), findsOneWidget);
  });

  testWidgets('the number of payments left stays right', (tester) async {
    final store = weekly(times: 3);
    store.value = store.value!.copy(
      plan: store.value!.plan.settle('p', net(2), today(), 50000),
    );
    await tester.open(store);
    await tester.go('Internet');
    await tester.go('Edit');
    await tester.go('This and later dates');
    await tester.fill('Amount', '600');
    await tester.go('Save changes');
    final s = store.value!.plan.schedules.last;
    expect((s.times, s.first), (2, today() + 9));
    expect(store.value!.plan.settled(due(store, 2)!), 50000);
  });

  testWidgets('twice a month and month ends keep their days', (tester) async {
    for (final days in [
      [15, 31],
      [30],
      [31],
    ]) {
      final repeat = Repeat.monthly(days);
      final store = MemoryRecords(
        records(
          bills: [
            Schedule(
              id: 'b',
              name: 'Loan',
              flow: Flow.bill,
              amount: 5,
              // February is short, so 30 and 31 fall on its last day.
              first: repeat.firstAfter(Day(today().year + 1, 2, 20)),
              repeat: repeat,
            ),
          ],
        ),
      );
      await tester.open(store);
      await tester.planner();
      await tester.go('Loan');
      await tester.go('Edit');
      await tester.go('This and later dates');
      await tester.fill('Amount', '9');
      await tester.go('Save changes');
      expect(store.value!.plan.schedules.last.repeat.monthDays, days);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('an overdue bill can move to a coming day', (tester) async {
    final store = MemoryRecords(records(bills: [bill('Dues', 50000, -4)]));
    await tester.open(store);
    await tester.go('Dues');
    await tester.go('Edit');
    await tester.go(find.textContaining('Due · '));
    await tester.go('OK');
    await tester.go('Save changes');
    expect(find.textContaining('Overdue'), findsNothing);
    expect(nextDue(store.value!.plan, today()).single.due, today());
  });

  testWidgets('hidden amounts stay hidden, and a failed save keeps the form', (
    tester,
  ) async {
    final store = weekly();
    await tester.open(store);
    await tester.go(find.byTooltip('Hide amounts'));
    await tester.go('Internet');
    await tester.go('Edit');
    expect(find.text('Save changes'), findsNothing);
    expect(find.textContaining('₱'), findsNothing);
    await tester.pumpAndSettle(const Duration(seconds: 5));
    await tester.go(find.byTooltip('Show amounts'));
    store.gate = Completer();
    await tester.go('Internet');
    await tester.go('Edit');
    await tester.fill('Amount', '800');
    await tester.tap(find.text('Save changes'));
    await tester.pump();
    store.gate!.completeError(Exception('storage'));
    await tester.pumpAndSettle();
    expect(find.text('Could not save. Please retry.'), findsOneWidget);
    expect(due(store, 2)!.amount, 50000);
    store.gate = null;
    await tester.go('Save changes');
    expect(due(store, 2)!.amount, 80000);
  });

  testWidgets('the edit form fits small screens and large text', (
    tester,
  ) async {
    for (final mode in Brightness.values) {
      for (final width in [320.0, 390.0, 430.0]) {
        await tester.open(weekly(), width: width, text: 1.6, mode: mode);
        await tester.go('Internet');
        await tester.go('Edit');
        await tester.go('This and later dates');
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    }
  });
}
