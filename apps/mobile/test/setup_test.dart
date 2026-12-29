import 'package:budgetmates/format.dart';
import 'package:budgetmates/main.dart';
import 'package:budgetmates/style.dart';
import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import 'driver.dart' show fieldOf;
import 'helpers.dart';

extension on WidgetTester {
  Future<MemoryRecords> start({double width = 390, double text = 1}) async {
    view.physicalSize = Size(width, 1600);
    view.devicePixelRatio = 1;
    addTearDown(view.reset);
    final store = MemoryRecords();
    await pumpWidget(
      MaterialApp(
        theme: theme(Brightness.light),
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: Payday(store: store),
      ),
    );
    await pumpAndSettle();
    await go('Set up my budget');
    await fill('First name or alias', 'Test');
    await fill('Available cash today', '15000');
    await fill('Buffer to keep untouched', '1000');
    return store;
  }

  Future<void> show(Finder f) async {
    await scrollUntilVisible(f, 150, scrollable: find.byType(Scrollable).first);
    await pumpAndSettle();
  }

  Future<void> go(String label) async {
    await show(find.text(label));
    await tap(find.text(label));
    await pumpAndSettle();
  }

  Future<void> fill(String label, String value) async {
    final field = fieldOf(label);
    await show(field);
    await enterText(field, value);
    await pumpAndSettle();
  }
}

/// The next 15th or 30th after today, worked out day by day.
Day next15or30() {
  for (var day = today() + 1; ; day += 1) {
    if (day.dayOfMonth == 15 ||
        day.dayOfMonth == 30 ||
        (day.endsMonth && day.dayOfMonth < 30)) {
      return day;
    }
  }
}

void main() {
  testWidgets('twice a month on 15 and 30 is ready to use', (tester) async {
    final store = await tester.start();
    expect(
      find.textContaining('Next payday: ${dateLabel(next15or30())}'),
      findsOneWidget,
    );
    await tester.fill('Amount on the first payday', '10000');
    await tester.fill('Amount on the second payday', '10000');
    await tester.go('Create personal plan');
    final plan = store.value!.plan;
    expect(plan.nextPayday, isNull);
    expect(plan.schedules.single.repeat.monthDays, [15, 30]);
    expect(plan.schedules.single.flow, Flow.income);
    expect(find.text('Before ${dateLabel(next15or30())}'), findsOneWidget);
    expect(find.text('₱14,000'), findsOneWidget);
  });

  testWidgets('each payday can have its own amount and day', (tester) async {
    final store = await tester.start();
    await tester.fill('First payday of the month', '10');
    await tester.fill('Second payday of the month', '25');
    await tester.fill('Amount on the first payday', '12000');
    await tester.fill('Amount on the second payday', '9500.50');
    await tester.go('Create personal plan');
    final pays = store.value!.plan.schedules;
    expect([for (final s in pays) s.amount], [1200000, 950050]);
    expect([for (final s in pays) s.repeat.monthDays.single], [10, 25]);
  });

  testWidgets('without amounts it keeps only the next date', (tester) async {
    final store = await tester.start();
    await tester.go('Create personal plan');
    final plan = store.value!.plan;
    expect(plan.schedules, isEmpty);
    expect(plan.nextPayday, next15or30());
  });

  testWidgets('wrong days and half-filled amounts are not saved', (
    tester,
  ) async {
    final store = await tester.start();
    for (final wrong in ['', '0', '32', '30']) {
      await tester.fill('First payday of the month', wrong);
      await tester.go('Create personal plan');
      expect(store.saves, 0, reason: wrong);
      expect(find.textContaining('two different days'), findsOneWidget);
    }
    await tester.fill('First payday of the month', '15');
    for (final wrong in ['', '0', 'x']) {
      await tester.fill('Amount on the first payday', '100');
      await tester.fill('Amount on the second payday', wrong);
      await tester.go('Create personal plan');
      expect(store.saves, 0, reason: wrong);
      expect(find.textContaining('every payday amount'), findsOneWidget);
    }
  });

  testWidgets('monthly pay', (tester) async {
    final store = await tester.start();
    await tester.go('Every month');
    await tester.fill('Payday of the month', '31');
    await tester.fill('Amount each payday', '20000');
    await tester.go('Create personal plan');
    final pay = store.value!.plan.schedules.single;
    expect(pay.repeat.monthDays, [31]);
    expect(pay.first.endsMonth, isTrue);
  });

  testWidgets('pay every two weeks from a chosen date', (tester) async {
    final store = await tester.start();
    await tester.go('Every 2 weeks');
    await tester.fill('Amount each payday', '8000');
    await tester.go('Create personal plan');
    expect(store.saves, 0);
    await tester.go('Next payday · Choose date');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.go('Create personal plan');
    final pay = store.value!.plan.schedules.single;
    expect(pay.repeat.everyDays, 14);
    expect(pay.first, today() + 1);
  });

  testWidgets('irregular pay asks only for the next date', (tester) async {
    final store = await tester.start();
    await tester.go('Not regular');
    expect(find.textContaining('Amount'), findsNothing);
    await tester.go('Next payday · Choose date');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.go('Create personal plan');
    expect(store.value!.plan.nextPayday, today() + 1);
    expect(store.value!.plan.schedules, isEmpty);
  });

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('setup fits $width with large text', (tester) async {
      await tester.start(width: width, text: 1.4);
      for (final often in ['Every month', 'Every week', 'Twice a month']) {
        await tester.go(often);
        expect(tester.takeException(), isNull);
      }
    });
  }
}
