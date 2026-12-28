import 'dart:async';

import 'package:budgetmates/data/old_plan.dart';
import 'package:budgetmates/data/records.dart';
import 'package:budgetmates/format.dart';
import 'package:budgetmates/main.dart';
import 'package:budgetmates/style.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// A phone whose records cannot be opened.
class BrokenRecords implements RecordStore {
  @override
  Future<Records?> load() async =>
      throw const RecordsProblem('The records are damaged');
  @override
  Future<void> save(Records next) async => fail('Must not overwrite');
  @override
  Future<void> erase() async => fail('Must not erase');
}

MemoryRecords short({
  int cash = 1500000,
  int buffer = 100000,
  int due = 600000,
}) => MemoryRecords(
  records(cash: cash, buffer: buffer, bills: [bill('Rent', due, 3)]),
);

String damaged({
  int opening = 1500000,
  int buffer = 100000,
  int rent = 600000,
  Map<String, Object?>? extra,
}) => firstPlan(
  opening: opening,
  buffer: buffer,
  items: [item('bill', 'Rent', rent, '2027-01-05'), ?extra],
);
Map<String, Object?> payment(int link, [String kind = 'expense']) =>
    item(kind, 'Rent', 600000, '2027-01-02', bill: link);

Future<void> open(WidgetTester tester, RecordStore store) async {
  tester.view.physicalSize = const Size(390, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: theme(Brightness.light),
      home: Payday(store: store),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> fillExpense(WidgetTester tester) async {
  await tester.tap(find.text('Expense'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).first, 'Lunch');
  await tester.enterText(find.byType(TextField).last, '350');
}

void main() {
  group('damaged plan is refused', () {
    final cases = {
      'payment for a missing bill': damaged(extra: payment(99)),
      'payment with a negative link': damaged(extra: payment(-1)),
      'payment linked to itself': damaged(extra: payment(1)),
      'income linked to a bill': damaged(extra: payment(0, 'income')),
      'negative bill': damaged(rent: -600000),
      'zero bill': damaged(rent: 0),
      'negative buffer': damaged(buffer: -1),
      'negative opening cash': damaged(opening: -1),
    };
    test('the undamaged plan opens', () {
      expect(Budget.decode(damaged(extra: payment(0))).cash, 900000);
    });
    cases.forEach((name, raw) {
      test(
        name,
        () => expect(() => Budget.decode(raw), throwsA(isFormatException)),
      );
    });
    testWidgets('the app says why, offers Retry and never overwrites', (
      tester,
    ) async {
      await open(tester, BrokenRecords());
      expect(tester.takeException(), isNull);
      expect(find.textContaining('The records are damaged'), findsOneWidget);
      expect(find.text('Could not open plan · Retry'), findsOneWidget);
      expect(find.text('Set up my budget'), findsNothing);
    });
  });

  group('cash shortfall and buffer gap stay separate', () {
    testWidgets('cash runs out', (tester) async {
      await open(tester, short(due: 1700000));
      expect(find.text('Cash short'), findsOneWidget);
      expect(find.text('₱2,000'), findsOneWidget);
      expect(find.text('Buffer gap'), findsNothing);
      await tester.tap(find.textContaining('See breakdown'));
      await tester.pumpAndSettle();
      expect(find.text('Buffer gap'), findsOneWidget);
      expect(find.text('₱3,000'), findsOneWidget);
    });
    testWidgets('cash runs out with no buffer', (tester) async {
      await open(tester, short(due: 1700000, buffer: 0));
      await tester.tap(find.textContaining('See breakdown'));
      await tester.pumpAndSettle();
      expect(find.text('Cash short'), findsNWidgets(2));
      expect(find.text('Buffer gap'), findsNothing);
    });
    testWidgets('only the buffer is touched', (tester) async {
      await open(tester, short(due: 1450000));
      expect(find.text('Buffer gap'), findsOneWidget);
      expect(find.text('Cash short'), findsNothing);
    });
    testWidgets('purchase with no buffer', (tester) async {
      await open(tester, short(buffer: 0));
      await tester.tap(find.text('Try price'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '10000');
      await tester.pumpAndSettle();
      expect(find.text('Cash short ₱1,000'), findsOneWidget);
      expect(find.textContaining('uffer gap'), findsNothing);
      expect(find.textContaining('First below buffer'), findsNothing);
    });
  });

  testWidgets('hidden amounts stay hidden in settings', (tester) async {
    await open(tester, short());
    await tester.tap(find.byTooltip('Hide amounts'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Plan settings'));
    await tester.pumpAndSettle();
    expect(find.text('1000.00'), findsNothing);
  });

  testWidgets('double tap saves once', (tester) async {
    final store = short()..gate = Completer<void>();
    await open(tester, store);
    await fillExpense(tester);
    await tester.tap(find.text('Save expense'));
    await tester.tap(find.text('Save expense'), warnIfMissed: false);
    await tester.pump();
    store.gate!.complete();
    await tester.pumpAndSettle();
    expect(store.saves, 1);
    expect(store.value!.plan.journal.entries.length, 1);
    expect(store.value!.plan.cash, 1465000);
  });

  testWidgets('failed save keeps the entry and can be retried', (tester) async {
    final store = short()..gate = Completer<void>();
    await open(tester, store);
    await fillExpense(tester);
    await tester.tap(find.text('Save expense'));
    await tester.pump();
    store.gate!.completeError(Exception('storage'));
    await tester.pumpAndSettle();
    expect(find.text('Could not save. Please retry.'), findsOneWidget);
    expect(find.text('Lunch'), findsOneWidget);
    expect(store.value!.plan.journal.entries, isEmpty);
    store.gate = null;
    await tester.tap(find.text('Save expense'));
    await tester.pumpAndSettle();
    expect(store.value!.plan.journal.entries.length, 1);
  });

  testWidgets('pay a bill, undo it, then remove it', (tester) async {
    final store = short();
    await open(tester, store);
    Future<void> tap(Finder f) async {
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Rent'));
    await tap(find.text('Record full payment today'));
    expect(store.value!.plan.cash, 900000);
    expect(find.text('₱8,000'), findsOneWidget);
    await tap(find.byIcon(Icons.swap_horiz));
    await tap(find.text('Rent'));
    await tap(find.text('Reverse entry'));
    expect(find.textContaining('unpaid bill will be restored'), findsOneWidget);
    await tap(find.text('Confirm'));
    expect(store.value!.plan.cash, 1500000);
    await tap(find.byIcon(Icons.calendar_month_outlined));
    await tap(find.text('Rent'));
    await tap(find.text('Remove'));
    await tap(find.text('Confirm'));
    expect(find.text('Rent'), findsNothing);
    await tap(find.byIcon(Icons.home_outlined));
    expect(find.text('₱14,000'), findsOneWidget);
    expect(store.value!.plan.schedules.length, 1);
    expect(store.value!.plan.journal.entries.length, 2);
  });

  testWidgets('a bill due on payday lowers the amount', (tester) async {
    await open(
      tester,
      MemoryRecords(records(bills: [bill('Internet', 120000, 13)])),
    );
    expect(find.text('₱12,800'), findsOneWidget);
  });

  testWidgets('a payday that arrived asks for the next one', (tester) async {
    final r = records();
    await open(
      tester,
      MemoryRecords(
        r.copy(plan: r.plan.withSettings(buffer: 100000, nextPayday: today())),
      ),
    );
    expect(find.text('Payday reached'), findsOneWidget);
    expect(find.text('Set your payday'), findsOneWidget);
    expect(find.text('₱0'), findsNothing);
    await tester.tap(find.text('Try price'));
    await tester.pumpAndSettle();
    expect(find.text('Update your payday in settings first.'), findsOneWidget);
  });

  testWidgets('settings keep every record', (tester) async {
    final store = short();
    await open(tester, store);
    await tester.tap(find.byTooltip('Plan settings'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '500.50');
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(store.value!.plan.buffer, 50050);
    expect(store.value!.plan.schedules.length, 1);
    expect(find.text('₱8,499.50'), findsOneWidget);
  });
}
