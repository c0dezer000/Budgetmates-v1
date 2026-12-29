import 'package:budgetmates/cash.dart';
import 'package:budgetmates/data/records.dart';
import 'package:budgetmates/format.dart';
import 'package:budgetmates/main.dart';
import 'package:budgetmates/style.dart';
import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import 'helpers.dart';

extension on WidgetTester {
  Future<void> open(
    MemoryRecords store, {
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

  Future<void> go(String label) async {
    final f = find.text(label).last;
    await ensureVisible(f);
    await pumpAndSettle();
    await tap(f);
    await pumpAndSettle();
  }

  Finder sheet(String text) =>
      find.descendant(of: find.byType(BottomSheet), matching: find.text(text));
}

/// Pay of 9,000 on payday, so the month can be shown.
Records paid({int cash = 1500000}) {
  final r = records(cash: cash);
  return r.copy(
    plan: r.plan.addSchedule(
      Schedule(
        id: 'pay',
        name: 'Salary',
        flow: Flow.income,
        amount: 900000,
        first: today() + 13,
      ),
    ),
  );
}

void main() {
  testWidgets('the breakdown lists each date until payday', (tester) async {
    await tester.open(MemoryRecords(records()));
    await tester.go('See breakdown');
    expect(tester.sheet('Until payday'), findsWidgets);
    expect(tester.sheet('Available'), findsOneWidget);
    expect(tester.sheet('₱2,800'), findsOneWidget);
    for (final (day, closing) in [
      (3, '₱9,000'),
      (8, '₱6,800'),
      (10, '₱3,800'),
    ]) {
      expect(tester.sheet(dateLabel(today() + day)), findsOneWidget);
      expect(tester.sheet(closing), findsOneWidget);
    }
    expect(tester.sheet('−₱6,000'), findsOneWidget);
  });

  testWidgets('today and the month can be chosen', (tester) async {
    await tester.open(MemoryRecords(paid()));
    await tester.go('See breakdown');
    await tester.go('Today');
    expect(tester.sheet('Nothing is due today.'), findsOneWidget);
    expect(tester.sheet('Available'), findsNothing);
    await tester.go('Month');
    expect(tester.sheet('Expected pay'), findsOneWidget);
    expect(tester.sheet('Salary'), findsOneWidget);
    expect(tester.sheet('₱12,800'), findsWidgets);
    expect(find.textContaining('if your pay arrives on time'), findsOneWidget);
  });

  testWidgets('a payday without an amount asks for it', (tester) async {
    await tester.open(MemoryRecords(records()));
    await tester.go('See breakdown');
    await tester.go('Month');
    expect(find.textContaining('Add your regular pay'), findsOneWidget);
    expect(tester.sheet('Expected pay'), findsNothing);
    await tester.go('Add pay');
    expect(find.widgetWithText(TextField, 'Name'), findsOneWidget);
  });

  testWidgets('the first tight date names its bill', (tester) async {
    await tester.open(MemoryRecords(records(cash: 1100000)));
    await tester.go('See breakdown');
    final day = dateLabel(today() + 10);
    expect(
      tester.sheet('First below buffer on $day, after Essentials'),
      findsOne,
    );
    expect(tester.sheet('Cash first runs out on $day'), findsOne);
  });

  testWidgets('a shortage on payday ends when pay arrives', (tester) async {
    await tester.open(MemoryRecords(paid(cash: 1100000)));
    await tester.go('See every date');
    expect(tester.sheet('Cash short ₱200'), findsOneWidget);
    expect(
      tester.sheet('Cash short ₱200 until your pay arrives'),
      findsOneWidget,
    );
  });

  testWidgets('a date opens the bill behind it', (tester) async {
    final store = MemoryRecords(records());
    await tester.open(store);
    await tester.go('See breakdown');
    await tester.tap(tester.sheet('Monitor'));
    await tester.pumpAndSettle();
    expect(tester.sheet('Record full payment today'), findsOneWidget);
    expect(store.saves, 0);
  });

  testWidgets('Home draws cash by date and says it in words', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.open(MemoryRecords(paid()));
    expect(find.text('Cash by date'), findsOneWidget);
    expect(find.byType(CashCurve), findsOneWidget);
    final low = dateLabel(today() + 10);
    expect(find.text('Lowest cash · $low'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('Lowest ₱3,800 on $low')),
      findsOneWidget,
    );
    await tester.go('See every date');
    expect(tester.sheet('Expected pay'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('hidden amounts hide the curve and every date', (tester) async {
    await tester.open(MemoryRecords(paid()));
    await tester.tap(find.byTooltip('Hide amounts'));
    await tester.pumpAndSettle();
    expect(find.byType(CashCurve), findsNothing);
    await tester.go('See breakdown');
    await tester.go('Month');
    expect(find.textContaining('₱'), findsNothing);
  });

  testWidgets('no payday draws nothing', (tester) async {
    final r = records();
    await tester.open(
      MemoryRecords(
        r.copy(plan: r.plan.withSettings(buffer: 0, nextPayday: today())),
      ),
    );
    expect(find.byType(CashCurve), findsNothing);
    expect(find.text('Set your payday'), findsOneWidget);
  });

  for (final width in [320.0, 390.0, 430.0]) {
    for (final mode in Brightness.values) {
      testWidgets('cash by date fits $width, ${mode.name}', (tester) async {
        await tester.open(
          MemoryRecords(paid(cash: 1100000)),
          width: width,
          text: 1.4,
          mode: mode,
        );
        await tester.go('See every date');
        expect(tester.takeException(), isNull);
        await tester.go('Until payday');
        await tester.go('Today');
        expect(tester.takeException(), isNull);
      });
    }
  }
}
