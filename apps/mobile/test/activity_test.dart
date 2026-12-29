import 'dart:async';

import 'package:budgetmates/format.dart';
import 'package:budgetmates/main.dart';
import 'package:budgetmates/style.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'driver.dart' show fieldOf;
import 'helpers.dart';

extension on WidgetTester {
  Future<void> activity(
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
    await tap(find.byIcon(Icons.swap_horiz));
    await pumpAndSettle();
  }

  Future<void> go(String label) async {
    await ensureVisible(find.text(label).last);
    await pumpAndSettle();
    await tap(find.text(label).last);
    await pumpAndSettle();
  }

  Future<void> filters() async {
    await tap(find.byTooltip('Filters'));
    await pumpAndSettle();
  }

  Future<void> search(String text) async {
    await enterText(fieldOf('Search activity'), text);
    await pumpAndSettle();
  }

  Future<void> fill(String label, String text) async {
    await enterText(find.widgetWithText(TextField, label), text);
    await pumpAndSettle();
  }
}

/// Lunch today, groceries last month, a paid bill, income and a correction.
MemoryRecords history() {
  final r = records(), now = today(), before = now.addMonths(-1);
  final p = r.plan
      .spend('g', before, 'Groceries', 120050)
      .receive('i', now + -1, 'Side job', 90000)
      .spend('l', now, 'Lunch', 35000)
      .settle('m', 'bill-Monitor@${now + 8}', now, 220000)
      .correctCash('c', now, 1200000);
  return MemoryRecords(r.copy(plan: p));
}

void main() {
  void see(List<String> shown) {
    for (final t in [
      'Lunch',
      'Groceries',
      'Side job',
      'Monitor',
      'Cash correction',
    ]) {
      expect(
        find.text(t),
        shown.contains(t) ? findsOneWidget : findsNothing,
        reason: t,
      );
    }
  }

  testWidgets('entries are grouped by day, newest first', (tester) async {
    await tester.activity(history());
    double top(String t) => tester.getTopLeft(find.text(t)).dy;
    final old = dateLabel(today().addMonths(-1));
    expect(top('Today'), lessThan(top('Lunch')));
    expect(top('Lunch'), lessThan(top('Yesterday')));
    expect(top('Yesterday'), lessThan(top('Side job')));
    expect(top('Side job'), lessThan(top(old)));
    expect(top(old), lessThan(top('Groceries')));
  });

  testWidgets('search finds names, amounts and dates', (tester) async {
    await tester.activity(history());
    await tester.search('  LUN ');
    see(['Lunch']);
    await tester.search('1,200.50');
    see(['Groceries']);
    await tester.search('₱350');
    see(['Lunch']);
    await tester.search(dateLabel(today().addMonths(-1)));
    see(['Groceries']);
    await tester.search('nothing like this');
    see([]);
    expect(find.textContaining('Nothing matches'), findsOneWidget);
    await tester.go('Clear search');
    see(['Lunch', 'Groceries', 'Side job', 'Monitor', 'Cash correction']);
  });

  testWidgets('hidden amounts cannot be found by guessing', (tester) async {
    final store = history();
    await tester.activity(store);
    await tester.tap(find.byIcon(Icons.home_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Hide amounts'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.swap_horiz));
    await tester.pumpAndSettle();
    await tester.search('350');
    see([]);
  });

  testWidgets('filters by kind and by month', (tester) async {
    await tester.activity(history());
    expect(find.text('Undone'), findsNothing);
    await tester.filters();
    for (final (name, shown) in [
      ('Spent', ['Lunch', 'Groceries', 'Monitor']),
      ('Received', ['Side job']),
      ('Bills and pay', ['Monitor']),
      ('Corrections', ['Cash correction']),
      ('Undone', <String>[]),
      ('All', ['Lunch', 'Groceries', 'Side job', 'Monitor', 'Cash correction']),
    ]) {
      await tester.go(name);
      see(shown);
    }
    await tester.go('Last month');
    expect(find.text('Groceries'), findsOneWidget);
    expect(find.text('Lunch'), findsNothing);
    await tester.go('This month');
    expect(find.text('Lunch'), findsOneWidget);
    expect(find.text('Groceries'), findsNothing);
  });

  testWidgets('a wrong amount is corrected and history stays', (tester) async {
    final store = history();
    await tester.activity(store);
    final cash = store.value!.plan.cash!;
    await tester.go('Lunch');
    await tester.go('Correct entry');
    await tester.fill('Amount', '300');
    expect(find.textContaining('Cash goes up by ₱50'), findsOneWidget);
    await tester.go('Save correction');
    final p = store.value!.plan;
    expect(store.saves, 1);
    expect(p.cash, cash + 5000);
    expect(p.journal.entries.length, 7);
    expect(find.byType(BottomSheet), findsNothing);
    // The old entry, its undo and the new one.
    expect(find.text('Lunch'), findsNWidgets(3));
    expect(find.textContaining('Replaced · '), findsOneWidget);
    await tester.filters();
    await tester.go('Corrections');
    expect(find.text('Lunch'), findsNWidgets(3));
  });

  testWidgets('the replaced entry shows what happened to it', (tester) async {
    final store = history();
    await tester.activity(store);
    await tester.go('Lunch');
    await tester.go('Correct entry');
    await tester.fill('Name', 'Dinner');
    await tester.go('Received');
    await tester.go('Save correction');
    expect(store.value!.plan.journal.entries.last.cash, 35000);
    await tester.tap(find.textContaining('Replaced · '));
    await tester.pumpAndSettle();
    expect(find.textContaining('Replaced by Dinner, ₱350'), findsOneWidget);
    expect(find.text('Correct entry'), findsNothing);
    expect(find.text('Reverse entry'), findsNothing);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await tester.go('Dinner');
    expect(find.textContaining('Corrects Lunch, ₱350'), findsOneWidget);
  });

  testWidgets('a bill payment is corrected within the bill', (tester) async {
    final store = history();
    await tester.activity(store);
    await tester.go('Monitor');
    await tester.go('Correct entry');
    expect(find.widgetWithText(TextField, 'Name'), findsNothing);
    await tester.fill('Amount', '2200.01');
    await tester.go('Save correction');
    expect(find.text('Enter an amount up to ₱2,200.'), findsOneWidget);
    expect(store.saves, 0);
    await tester.fill('Amount', '2000');
    expect(find.textContaining('₱200 will still be due'), findsOneWidget);
    await tester.go('Save correction');
    final p = store.value!.plan;
    expect(p.left(p.occurrence('bill-Monitor@${today() + 8}')!), 20000);
  });

  testWidgets('nothing is saved without a change or a valid amount', (
    tester,
  ) async {
    final store = history();
    await tester.activity(store);
    await tester.go('Lunch');
    await tester.go('Correct entry');
    await tester.go('Save correction');
    expect(find.text('Nothing has changed yet.'), findsOneWidget);
    for (final wrong in ['', '0', 'x']) {
      await tester.fill('Amount', wrong);
      await tester.go('Save correction');
      expect(find.text('Enter a name and a positive amount.'), findsOneWidget);
    }
    expect(store.saves, 0);
  });

  testWidgets('a double tap corrects once', (tester) async {
    final store = history()..gate = Completer<void>();
    await tester.activity(store);
    await tester.go('Lunch');
    await tester.go('Correct entry');
    await tester.fill('Amount', '300');
    await tester.tap(find.text('Save correction'));
    await tester.tap(find.text('Save correction'), warnIfMissed: false);
    await tester.pump();
    store.gate!.complete();
    await tester.pumpAndSettle();
    expect(store.saves, 1);
    expect(store.value!.plan.journal.entries.length, 7);
  });

  testWidgets('a cash correction can be reversed, not corrected', (
    tester,
  ) async {
    await tester.activity(history());
    await tester.go('Cash correction');
    expect(find.text('Correct entry'), findsNothing);
    expect(find.text('Reverse entry'), findsOneWidget);
  });

  testWidgets('a long history shows the newest first and loads more', (
    tester,
  ) async {
    final r = records();
    var p = r.plan;
    for (var i = 0; i < 120; i++) {
      p = p.spend('e$i', today(), 'Item $i', 100);
    }
    await tester.activity(MemoryRecords(r.copy(plan: p)));
    expect(find.text('Item 119'), findsOneWidget);
    expect(find.text('Item 0', skipOffstage: false), findsNothing);
    await tester.go('Show older');
    expect(find.text('Item 0', skipOffstage: false), findsOneWidget);
  });

  for (final width in [320.0, 390.0, 430.0]) {
    for (final mode in Brightness.values) {
      testWidgets('activity fits $width, ${mode.name}', (tester) async {
        await tester.activity(history(), width: width, text: 1.4, mode: mode);
        await tester.filters();
        expect(tester.takeException(), isNull);
        await tester.go('Lunch');
        await tester.go('Correct entry');
        expect(tester.takeException(), isNull);
      });
    }
  }
}
