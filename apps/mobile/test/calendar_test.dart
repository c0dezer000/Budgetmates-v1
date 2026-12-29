import 'package:budgetmates/format.dart';
import 'package:budgetmates/main.dart';
import 'package:budgetmates/style.dart';
import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import 'helpers.dart';

extension on WidgetTester {
  Future<void> calendar(
    MemoryRecords store, {
    double width = 390,
    double text = 1,
    Brightness mode = Brightness.light,
  }) async {
    view.physicalSize = Size(width, 2400);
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
    await tap(find.byIcon(Icons.calendar_month_outlined));
    await pumpAndSettle();
    await go('Calendar');
  }

  Future<void> go(String label) async {
    await ensureVisible(find.text(label).last);
    await pumpAndSettle();
    await tap(find.text(label).last);
    await pumpAndSettle();
  }

  /// Opens the month of [day] and taps it.
  Future<void> pick(Day day) async {
    final now = today();
    final ahead = (day.year - now.year) * 12 + day.month - now.month;
    for (var i = 0; i < ahead; i++) {
      await tap(find.byTooltip('Next month'));
      await pumpAndSettle();
    }
    await tap(find.byKey(ValueKey('$day')));
    await pumpAndSettle();
  }
}

/// Pay on two days a month, far enough ahead that every month is known.
MemoryRecords regular({int cash = 1500000}) {
  final r = records(cash: cash);
  return MemoryRecords(
    r.copy(
      plan: r.plan.addSchedule(
        Schedule(
          id: 'pay',
          name: 'Salary',
          flow: Flow.income,
          amount: 900000,
          first: today() + 13,
          repeat: Repeat.weekly,
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('the list stays first, and the calendar can be opened', (
    tester,
  ) async {
    await tester.calendar(regular());
    expect(find.text(monthLabel(today())), findsOneWidget);
    expect(find.byKey(ValueKey('${today()}')), findsOneWidget);
    await tester.go('List');
    expect(find.text(monthLabel(today())), findsNothing);
    expect(find.text('Rent'), findsOneWidget);
  });

  testWidgets('a day shows cash before, what is due and cash after', (
    tester,
  ) async {
    await tester.calendar(regular());
    final day = today() + 8;
    await tester.pick(day);
    expect(find.text(dateLabel(day)), findsOneWidget);
    expect(find.text('Cash before'), findsOneWidget);
    expect(find.text('₱9,000'), findsOneWidget);
    expect(find.text('Monitor'), findsOneWidget);
    expect(find.text('₱6,800'), findsOneWidget);
    await tester.go('Monitor');
    expect(find.text('Record full payment today'), findsOneWidget);
  });

  testWidgets('a tight day says so in words', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.calendar(regular(cash: 1100000));
    final day = today() + 10;
    await tester.pick(day);
    expect(find.text('Cash short ₱200'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        RegExp('^${dateLabel(day)}, 1 bill due, cash short'),
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('months move, and Today comes back', (tester) async {
    await tester.calendar(regular());
    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();
    final next = Day(today().year, today().month, 1).addMonths(1);
    expect(find.text(monthLabel(next)), findsOneWidget);
    await tester.go('Go to today');
    expect(find.text(monthLabel(today())), findsOneWidget);
    expect(find.text('Go to today'), findsNothing);
  });

  testWidgets('a bill can be added on the chosen day', (tester) async {
    final store = regular();
    await tester.calendar(store);
    final day = today() + 5;
    await tester.pick(day);
    expect(find.text('Nothing is due or recorded.'), findsOneWidget);
    await tester.go('Add bill on this day');
    expect(find.text('Due · ${dateLabel(day)}'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Water');
    await tester.enterText(find.widgetWithText(TextField, 'Amount'), '500');
    await tester.go('Save bill');
    expect(store.value!.plan.schedules.last.first, day);
    // The calendar stays on that day and shows the new bill.
    expect(find.text('Water'), findsOneWidget);
  });

  testWidgets('cash after an unknown pay is not guessed', (tester) async {
    await tester.calendar(MemoryRecords(records()));
    await tester.pick(today() + 14);
    expect(find.text('Cash before'), findsNothing);
    expect(
      find.textContaining('from ${dateLabel(today() + 13)} on'),
      findsOneWidget,
    );
  });

  testWidgets('hidden amounts stay hidden', (tester) async {
    await tester.calendar(regular());
    await tester.tap(find.byIcon(Icons.home_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Hide amounts'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.calendar_month_outlined));
    await tester.pumpAndSettle();
    await tester.go('Calendar');
    await tester.pick(today() + 8);
    expect(find.text('Monitor'), findsOneWidget);
    expect(find.textContaining('₱'), findsNothing);
  });

  for (final width in [320.0, 390.0, 430.0]) {
    for (final mode in Brightness.values) {
      testWidgets('the calendar fits $width, ${mode.name}', (tester) async {
        await tester.calendar(
          regular(cash: 1100000),
          width: width,
          text: 1.4,
          mode: mode,
        );
        await tester.pick(today() + 10);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
