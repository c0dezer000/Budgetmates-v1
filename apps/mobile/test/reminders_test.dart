import 'package:budgetmates/data/records.dart';
import 'package:budgetmates/reminders.dart';
import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:flutter_test/flutter_test.dart';

Schedule _bill(String name, Day first, {Repeat repeat = Repeat.once}) =>
    Schedule(
      id: name,
      name: name,
      flow: Flow.bill,
      amount: 100,
      first: first,
      repeat: repeat,
    );

Records _records(
  List<Schedule> bills, {
  Set<int> remind = const {1, 0},
  int at = 540,
  bool lock = false,
}) => Records(
  'Test',
  Plan(opening: 1000, buffer: 0, schedules: bills),
  prefs: Preferences(remind: remind, remindAt: at, lock: lock),
);

void main() {
  // 8:00 in the morning of Jan 2 in Manila.
  final now = DateTime.utc(2027, 1, 2);
  final due = Day(2027, 1, 3);

  test('a reminder comes at the chosen Manila time', () {
    final a = alertsFor(_records([_bill('Rent', due)]), now);
    expect(a.map((x) => x.at), [
      DateTime.utc(2027, 1, 2, 1),
      DateTime.utc(2027, 1, 3, 1),
    ]);
    expect(a.map((x) => x.title), ['Bill due tomorrow', 'Bill due today']);
    expect(a.first.body, 'Rent · Jan 3, 2027');
  });

  test('a time that already passed today is skipped', () {
    final a = alertsFor(_records([_bill('Rent', due)], at: 479), now);
    expect(a.single.title, 'Bill due today');
  });

  test('several bills share one reminder, without amounts', () {
    final a = alertsFor(
      _records(
        [
          for (final n in ['A', 'B', 'C', 'D', 'E']) _bill(n, due + 2),
        ],
        remind: {3},
      ),
      now,
    );
    expect(a.single.title, '5 bills due in 3 days');
    expect(a.single.body, 'A, B, C and 2 more · Jan 5, 2027');
    expect(a.single.body.contains('₱'), isFalse);
  });

  test('names stay out when the app is locked', () {
    final a = alertsFor(_records([_bill('Rent', due)], lock: true), now);
    expect(a.first.body, 'Open Budgetmates to see it.');
  });

  test('off means none, and a long plan stays within the phone limit', () {
    expect(alertsFor(_records([_bill('A', due)], remind: {}), now), isEmpty);
    final many = alertsFor(
      _records([_bill('A', due, repeat: Repeat.weekly)], remind: {0, 1, 3, 7}),
      now,
    );
    expect(many.length, 60);
    expect(many.first.at, DateTime.utc(2027, 1, 2, 1));
  });
}
