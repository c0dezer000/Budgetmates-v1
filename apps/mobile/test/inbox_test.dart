import 'package:budgetmates/data/records.dart';
import 'package:budgetmates/format.dart';
import 'package:budgetmates/inbox.dart';
import 'package:flutter_test/flutter_test.dart';

import 'driver.dart';
import 'helpers.dart';

void main() {
  Finder bell(int n) => find.byTooltip(n == 0 ? 'Alerts' : 'Alerts, $n new');
  MemoryRecords late() => MemoryRecords(
    records(bills: [bill('Dues', 50000, -2), bill('Water', 30000, 2)]),
  );

  testWidgets('alerts count, and reading one never pays the bill', (t) async {
    final store = late();
    await t.open(store);
    await t.go(bell(2));
    expect(find.textContaining('Overdue since'), findsOneWidget);
    final plan = store.value!.plan;
    await t.go(find.text('Mark read').first);
    expect(find.text('Unread (1)'), findsOneWidget);
    expect(identical(store.value!.plan, plan), isTrue);
    await t.go('Read (1)');
    await t.go('Mark unread');
    expect(store.value!.inbox.values.single.read, isFalse);
    await t.go(find.byTooltip('Close'));
    expect(bell(2), findsOneWidget);
  });

  testWidgets('a snoozed alert comes back on its day', (t) async {
    final store = late();
    await t.open(store);
    await t.go(bell(2));
    await t.go(find.text('Tomorrow').first);
    await t.go(find.byTooltip('Close'));
    expect(bell(1), findsOneWidget);
    expect(unreadCount(store.value!, today() + 1), greaterThan(1));
  });

  testWidgets('paying from an alert ends it', (t) async {
    final store = late();
    await t.open(store);
    await t.go(bell(2));
    await t.go('Dues');
    await t.go('Record full payment today');
    // The bill is gone. A backup is now worth making.
    expect(find.textContaining('Overdue since'), findsNothing);
    // There is no amount, so none is shown as zero.
    expect(find.text('₱0'), findsNothing);
    await t.go('Save a backup');
    await t.fill('New password', 'long enough 1');
    await t.fill('Type it again', 'long enough 1');
    await t.go('Save a backup');
    expect(store.value!.prefs.backedUp, today());
    await t.go(find.byTooltip('Close'));
    expect(find.text('Save a backup'), findsNothing);
  });

  test('a backup is suggested again after a month', () {
    final r = records();
    final used = r.copy(plan: r.plan.spend('e', today(), 'x', 5));
    bool asks(Records r) => notices(r, today()).any((n) => n.alert == null);
    expect(asks(r), isFalse);
    expect(asks(used), isTrue);
    Records saved(int ago) =>
        used.copy(prefs: Preferences(backedUp: today() + -ago));
    expect(asks(saved(29)), isFalse);
    expect(asks(saved(30)), isTrue);
  });

  test('choices about alerts that are gone are forgotten', () {
    final r = records().copy(inbox: {'late:old': (read: true, until: null)});
    expect(marked(r, today(), 'nothing', read: true).inbox, isEmpty);
  });

  testWidgets('hidden amounts stay hidden in alerts and income', (t) async {
    await t.open(late());
    await t.go(find.byTooltip('Hide amounts'));
    await t.go(bell(2));
    expect(find.textContaining('₱'), findsNothing);
    await t.go(find.byTooltip('Close'));
    await t.planner();
    await t.go('Income by month');
    expect(find.textContaining('₱'), findsNothing);
  });

  testWidgets('alerts and income fit every size', (t) async {
    await t.everySize(late, () async {
      await t.go(bell(2));
      await t.go(find.byTooltip('Close'));
      await t.planner();
      await t.go('Income by month');
      await t.go('Add pay');
    });
  });
}
