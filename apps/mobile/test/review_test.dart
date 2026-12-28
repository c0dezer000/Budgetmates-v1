import 'dart:async';
import 'dart:convert';

import 'package:budgetmates/budget.dart';
import 'package:budgetmates/main.dart';
import 'package:budgetmates/style.dart';
import 'package:budgetmates/vault.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Holds each write until the test lets it finish or fail.
class SlowStore implements PlanStore {
  Budget? value;
  int writes = 0;
  Completer<void> gate = Completer<void>();
  SlowStore(this.value);
  @override
  Future<Budget?> load() async => value;
  @override
  Future<void> write(Budget? next) async {
    writes++;
    await gate.future;
    value = next;
  }
}

/// Reads a stored plan the way the device store does.
class RawStore implements PlanStore {
  final String raw;
  RawStore(this.raw);
  @override
  Future<Budget?> load() async => Budget.decode(raw);
  @override
  Future<void> write(Budget? value) async => fail('Must not overwrite');
}

Budget plan({int cash = 1500000, int buffer = 100000, int bill = 600000}) =>
    Budget('Test', cash, buffer, today().add(const Duration(days: 13)), [
      Item(Kind.bill, 'Rent', bill, today().add(const Duration(days: 3))),
    ]);

String damaged(void Function(Map<String, dynamic> m, List<dynamic> items) f) {
  final m = jsonDecode(plan().encode()) as Map<String, dynamic>;
  f(m, m['items'] as List<dynamic>);
  return jsonEncode(m);
}

Map<String, dynamic> payment({Object? link, String kind = 'expense'}) => {
  'kind': kind,
  'title': 'Rent',
  'amount': 600000,
  'day': today().toIso8601String(),
  'voided': false,
  'billIndex': link,
};

Future<void> open(WidgetTester tester, PlanStore store) async {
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
      'payment for a missing bill': damaged((m, i) => i.add(payment(link: 99))),
      'payment with a negative link': damaged(
        (m, i) => i.add(payment(link: -1)),
      ),
      'payment linked to itself': damaged((m, i) => i.add(payment(link: 1))),
      'income linked to a bill': damaged(
        (m, i) => i.add(payment(link: 0, kind: 'income')),
      ),
      'negative bill': damaged(
        (m, i) => (i.first as Map<String, dynamic>)['amount'] = -600000,
      ),
      'zero bill': damaged(
        (m, i) => (i.first as Map<String, dynamic>)['amount'] = 0,
      ),
      'negative buffer': damaged((m, i) => m['buffer'] = -1),
      'negative opening cash': damaged((m, i) => m['opening'] = -1),
    };
    cases.forEach((name, raw) {
      test(
        name,
        () => expect(() => Budget.decode(raw), throwsA(isFormatException)),
      );
    });
    test('a paid, reversed and paid again bill still opens', () {
      var b = plan();
      b = b.settle(b.bills.first, today());
      b = b.reverse(b.ledger.first);
      b = b.settle(b.bills.first, today());
      expect(Budget.decode(b.encode()).cash, 900000);
    });
    testWidgets('shows Retry and never overwrites', (tester) async {
      await open(tester, RawStore(cases['payment for a missing bill']!));
      expect(tester.takeException(), isNull);
      expect(find.text('Could not open plan · Retry'), findsOneWidget);
    });
  });

  group('cash shortfall and buffer gap stay separate', () {
    testWidgets('cash runs out', (tester) async {
      await open(tester, SlowStore(plan(bill: 1700000)));
      expect(find.text('Cash short'), findsOneWidget);
      expect(find.text('₱2,000'), findsOneWidget);
      expect(find.text('Buffer gap'), findsNothing);
      await tester.tap(find.textContaining('See breakdown'));
      await tester.pumpAndSettle();
      expect(find.text('Buffer gap'), findsOneWidget);
      expect(find.text('₱3,000'), findsOneWidget);
    });
    testWidgets('cash runs out with no buffer', (tester) async {
      await open(tester, SlowStore(plan(bill: 1700000, buffer: 0)));
      await tester.tap(find.textContaining('See breakdown'));
      await tester.pumpAndSettle();
      expect(find.text('Cash short'), findsNWidgets(2));
      expect(find.text('Buffer gap'), findsNothing);
    });
    testWidgets('only the buffer is touched', (tester) async {
      await open(tester, SlowStore(plan(bill: 1450000)));
      expect(find.text('Buffer gap'), findsOneWidget);
      expect(find.text('Cash short'), findsNothing);
    });
    testWidgets('purchase with no buffer', (tester) async {
      await open(tester, SlowStore(plan(buffer: 0)));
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
    await open(tester, SlowStore(plan()));
    await tester.tap(find.byTooltip('Hide amounts'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Plan settings'));
    await tester.pumpAndSettle();
    expect(find.text('1000.00'), findsNothing);
  });

  testWidgets('double tap saves once', (tester) async {
    final store = SlowStore(plan());
    await open(tester, store);
    await fillExpense(tester);
    await tester.tap(find.text('Save expense'));
    await tester.tap(find.text('Save expense'), warnIfMissed: false);
    await tester.pump();
    store.gate.complete();
    await tester.pumpAndSettle();
    expect(store.writes, 1);
    expect(store.value!.ledger.length, 1);
    expect(store.value!.cash, 1465000);
  });

  testWidgets('failed save keeps the entry and can be retried', (tester) async {
    final store = SlowStore(plan());
    await open(tester, store);
    await fillExpense(tester);
    await tester.tap(find.text('Save expense'));
    await tester.pump();
    store.gate.completeError(Exception('storage'));
    await tester.pumpAndSettle();
    expect(find.text('Could not save. Please retry.'), findsOneWidget);
    expect(find.text('Lunch'), findsOneWidget);
    expect(store.value!.ledger, isEmpty);
    store.gate = Completer<void>()..complete();
    await tester.tap(find.text('Save expense'));
    await tester.pumpAndSettle();
    expect(store.value!.ledger.length, 1);
  });
}
