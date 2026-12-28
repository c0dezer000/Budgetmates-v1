import 'package:budgetmates/data/records.dart';
import 'package:budgetmates/format.dart';
import 'package:budgetmates/main.dart';
import 'package:budgetmates/style.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// Checks the app against design/Budgetmates-Screens.png.
extension on WidgetTester {
  Future<void> open(
    MemoryRecords store, {
    double width = 390,
    double text = 1,
    Brightness mode = Brightness.light,
  }) async {
    view.physicalSize = Size(width, 1100);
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

  Future<void> go(Finder f) async {
    await ensureVisible(f.last);
    await pumpAndSettle();
    await tap(f.last);
    await pumpAndSettle();
  }

  Future<void> tab(String name) => go(
    find.descendant(of: find.byType(NavigationBar), matching: find.text(name)),
  );

  /// The white card around a row.
  Finder card(String title) => find
      .ancestor(of: find.text(title), matching: find.byType(Material))
      .first;

  void expectCard(String title, String amount) {
    final colors = Theme.of(element(find.text(title).first)).colorScheme;
    expect(widget<Material>(card(title)).color, colors.surface);
    final box = getRect(card(title)), money = getRect(find.text(amount).first);
    expect(box.right - money.right, lessThan(20), reason: 'amount is right');
    expect(money.left, greaterThan(getRect(find.text(title).first).left + 40));
    expect((money.center.dy - box.center.dy).abs(), lessThan(2));
  }
}

MemoryRecords full() {
  final r = records();
  return MemoryRecords(
    r.copy(
      plan: r.plan.spend('e1', today(), 'Lunch', 35000),
      goals: [Goal('g1', 'Laptop', 4500000, today() + 90)],
    ),
  );
}

void main() {
  testWidgets('bills, entries and goals are separate white cards', (
    tester,
  ) async {
    await tester.open(full());
    tester.expectCard('Rent', '₱6,000');
    tester.expectCard('Monitor', '₱2,200');
    final rent = tester.getRect(tester.card('Rent'));
    final monitor = tester.getRect(tester.card('Monitor'));
    expect(monitor.top - rent.bottom, inInclusiveRange(6, 12));
    await tester.tab('Activity');
    tester.expectCard('Lunch', '₱350');
    await tester.tab('Planner');
    tester.expectCard('Essentials', '₱3,000');
    await tester.tab('Goals');
    tester.expectCard('Laptop', '₱45,000');
  });

  for (final mode in Brightness.values) {
    testWidgets('white bottom bar and settings circle, ${mode.name}', (
      tester,
    ) async {
      await tester.open(full(), mode: mode);
      final colors = theme(mode).colorScheme;
      final bar = find
          .descendant(
            of: find.byType(NavigationBar),
            matching: find.byType(Material),
          )
          .first;
      expect(tester.widget<Material>(bar).color, colors.surface);
      final circle = find
          .descendant(
            of: find.byWidgetPredicate(
              (w) => w is IconButton && w.tooltip == 'Plan settings',
            ),
            matching: find.byType(Material),
          )
          .first;
      expect(tester.widget<Material>(circle).color, colors.surface);
    });
  }

  testWidgets('the purchase sheet matches the design', (tester) async {
    await tester.open(MemoryRecords(records()));
    await tester.go(find.text('Try price'));
    await tester.enterText(find.byType(TextField), '4000');
    await tester.pumpAndSettle();
    final warning = find.textContaining('First below buffer on');
    final red = Theme.of(tester.element(warning)).colorScheme.error;
    expect(tester.widget<Text>(warning).style?.color, red);
    final right = tester.getRect(find.byType(TextField)).right;
    for (final amount in ['−₱200', '₱1,000', '₱2,800']) {
      final value = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text(amount),
      );
      expect(tester.getRect(value).right, moreOrLessEquals(right, epsilon: 1));
    }
    expect(find.text('Protected buffer'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Close preview'), findsOne);
    await tester.go(find.byTooltip('Close'));
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('every sheet has a close button', (tester) async {
    await tester.open(full());
    for (final open in [
      find.text('Expense'),
      find.text('See breakdown'),
      find.byTooltip('Plan settings'),
      find.text('Rent'),
    ]) {
      await tester.go(open);
      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.go(find.byTooltip('Close'));
      expect(find.byType(BottomSheet), findsNothing);
    }
  });

  testWidgets('the welcome screen matches the design', (tester) async {
    await tester.open(MemoryRecords());
    expect(find.text('Know what you\ncan spend.'), findsOneWidget);
    expect(
      tester.getRect(find.byIcon(Icons.arrow_forward_rounded)).left,
      greaterThan(tester.getRect(find.text('Set up my budget')).right),
    );
  });

  for (final width in [320.0, 390.0, 430.0]) {
    for (final mode in Brightness.values) {
      testWidgets('every tab fits $width with large text, ${mode.name}', (
        tester,
      ) async {
        await tester.open(full(), width: width, text: 1.4, mode: mode);
        for (final icon in [
          Icons.swap_horiz,
          Icons.calendar_month_outlined,
          Icons.flag_outlined,
          Icons.auto_awesome_outlined,
          Icons.home_outlined,
        ]) {
          await tester.go(
            find.descendant(
              of: find.byType(NavigationBar),
              matching: find.byIcon(icon),
            ),
          );
          expect(tester.takeException(), isNull);
        }
        // Every quick action stays on one line.
        for (final name in ['Expense', 'Income', 'Add bill', 'Try price']) {
          expect(tester.getSize(find.text(name)).height, lessThan(30));
        }
        await tester.go(find.text('Try price'));
        await tester.enterText(find.byType(TextField), '4000');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }
}
