import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:test/test.dart';

void main() {
  final today = Day.parse('2027-01-02');
  Day d(String s) => Day.parse('2027-$s');
  final monthly = Repeat.monthly([5]);
  Plan start({Repeat? repeat, int? times}) => Plan(
    opening: 2000000,
    buffer: 0,
    schedules: [
      Schedule(
        id: 'r',
        name: 'Rent',
        flow: Flow.bill,
        amount: 600000,
        first: d('01-05'),
        repeat: repeat ?? monthly,
        times: times,
      ),
    ],
  );
  const jan = 'r@2027-01-05', feb = 'r@2027-02-05';
  Matcher refused = throwsA(isA<ArgumentError>());
  Plan later(Plan p, String from, {int amount = 700000, String id = 'n'}) =>
      p.changeFrom(
        from,
        id,
        name: 'Rent',
        amount: amount,
        day: p.occurrence(from)!.day,
        repeat: monthly,
      );

  test('a paid date cannot be skipped or drop below what was paid', () {
    final p = start().settle('p', jan, today, 200000);
    expect(() => p.skip(jan), refused);
    expect(() => p.changeDate(jan, amount: 199999), refused);
    expect(p.left(p.changeDate(jan, amount: 200000).occurrence(jan)!), 0);
  });

  test('a date stays between its neighbours', () {
    final p = start();
    expect(p.dateRange(feb), (d('01-05'), d('03-05')));
    expect(p.dateRange(jan), (null, d('02-05')));
    expect(() => p.changeDate(feb, day: d('01-04')), refused);
    expect(() => p.changeDate(feb, day: d('03-06')), refused);
    final moved = p.changeDate(jan, day: d('01-30'));
    expect(moved.dateRange(feb), (d('01-30'), d('03-05')));
    // Every date is still found once, in order.
    expect(
      [for (final o in moved.schedules.single.through(d('03-31'))) '${o.day}'],
      ['2027-01-30', '2027-02-05', '2027-03-05'],
    );
  });

  test('going back to the usual values leaves no exception', () {
    final p = start().changeDate(jan, amount: 1, day: d('01-06'));
    expect(p.schedules.single.changes, isNotEmpty);
    final back = p.changeDate(jan, amount: 600000, day: d('01-05'));
    expect(back.schedules.single.changes, isEmpty);
  });

  test('skipped dates are listed until they come back', () {
    final p = start().skip(feb);
    expect(p.occurrence(feb), isNull);
    expect(p.skipped('r').map((o) => (o.id, o.day)), [(feb, d('02-05'))]);
    expect(p.unskip(feb).skipped('r'), isEmpty);
    expect(() => p.settle('x', feb, today, 5), refused);
  });

  test('a fixed count still ends in the same month after a skip', () {
    final p = start(times: 3).skip(feb);
    expect(
      [for (final o in p.schedules.single.through(d('12-31'))) '${o.day}'],
      ['2027-01-05', '2027-03-05'],
    );
  });

  test('a series with later payments is not cut in two', () {
    final p = start().settle('p', feb, today, 100);
    expect(p.canChangeFrom(jan), isFalse);
    expect(p.canChangeFrom('r@2027-03-05'), isTrue);
    expect(() => later(p, jan), refused);
    expect(() => later(p, feb), refused);
  });

  test('a change from a date on is saved once and keeps payments', () {
    final paid = start().settle('p', jan, today, 600000);
    final p = later(paid, feb);
    expect(identical(later(p, 'n@2027-02-05'), p), isTrue);
    expect(p.schedules.length, 2);
    expect(p.settled(p.occurrence(jan)!), 600000);
    expect(p.occurrence(feb), isNull);
    expect(p.occurrence('n@2027-02-05')!.amount, 700000);
    // Undoing the old payment makes the old bill due again.
    expect(p.reverse('p', today).left(p.occurrence(jan)!), 600000);
  });

  test('a one-time bill can become a repeating one', () {
    final p = start(repeat: Repeat.once).changeFrom(
      jan,
      'n',
      name: 'Dues',
      amount: 5,
      day: d('01-20'),
      repeat: Repeat.weekly,
    );
    expect(nextDue(p, today).map((e) => (e.name, e.due)), [
      ('Dues', d('01-20')),
    ]);
  });

  test('a far one-time bill moved later is still shown', () {
    final far = Plan(
      opening: 0,
      buffer: 0,
      schedules: [
        Schedule(
          id: 'f',
          name: 'Far',
          flow: Flow.bill,
          amount: 5,
          first: Day(2030, 1, 5),
        ),
      ],
    ).changeDate('f@2030-01-05', day: Day(2030, 6, 1));
    expect(nextDue(far, today).single.due, Day(2030, 6, 1));
  });

  test('a moved date is kept when only later amounts change', () {
    final p = later(start().changeDate(jan, day: d('01-20')), jan);
    expect(
      [
        for (final o in p.schedules.last.through(d('02-28')))
          ('${o.day}', o.amount),
      ],
      [('2027-01-20', 700000), ('2027-02-05', 700000)],
    );
  });

  test('two dates that fall on one short month end stay two', () {
    final p = start(repeat: Repeat.monthly([28, 30]));
    final both = [
      for (final o in p.schedules.single.through(d('02-28')))
        if (o.day.month == 2) o.id,
    ];
    expect(both, ['r@2027-02-28', 'r@2027-02-30']);
    expect(p.canChangeFrom(both.last), isFalse);
    final stopped = p.stopAt(both.last);
    expect(stopped.occurrence(both.first), isNotNull);
    expect(stopped.occurrence(both.last), isNull);
  });
}
