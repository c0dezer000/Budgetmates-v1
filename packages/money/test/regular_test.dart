import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:test/test.dart';

Day d(String s) => Day.parse(s);
final today = d('2027-01-15');

Schedule schedule(
  String id,
  Flow flow,
  int amount,
  String first,
  Repeat repeat,
) => Schedule(
  id: id,
  name: id,
  flow: flow,
  amount: amount,
  first: d(first),
  repeat: repeat,
);

/// Pay of 1,000 pesos on the 15th and 30th, and rent of 300 on the 20th.
Plan plan({Day? nextPayday}) => Plan(
  opening: 50000,
  buffer: 10000,
  nextPayday: nextPayday,
  schedules: [
    schedule('rent', Flow.bill, 30000, '2027-01-20', Repeat.monthly([20])),
    schedule(
      'pay',
      Flow.income,
      100000,
      '2027-01-15',
      Repeat.monthly([15, 30]),
    ),
  ],
);

void main() {
  test('pay received in part: the rest is not counted, payday moves on', () {
    final p = plan().settle('e', 'pay@2027-01-15', today, 60000);
    final a = availableUntilPayday(p, today);
    expect(p.cash, 110000);
    expect(a.payday, d('2027-01-30'));
    // 1,100 cash, less rent and buffer. The missing 400 adds nothing.
    expect(a.amount, 70000);
    expect([for (final o in a.window!.missedPay) o.id], ['pay@2027-01-15']);
  });

  test('pay received in full, early or on the day, moves payday on', () {
    for (final day in ['2027-01-14', '2027-01-15']) {
      final p = plan().settle('e', 'pay@2027-01-15', d(day), 100000);
      final a = availableUntilPayday(p, d(day));
      expect(a.payday, d('2027-01-30'), reason: day);
      expect(a.amount, 110000, reason: day);
      expect(a.window!.missedPay, isEmpty);
    }
  });

  test('regular pay replaces the payday without an amount', () {
    final start = Plan(opening: 1, buffer: 0, nextPayday: today + 5);
    final monthly = schedule(
      'pay',
      Flow.income,
      100,
      '2027-01-20',
      Repeat.monthly([20]),
    );
    final p = start.addSchedule(monthly);
    expect(p.nextPayday, isNull);
    expect(availableUntilPayday(p, today).payday, today + 5);
    final b = start.addSchedule(
      schedule('b', Flow.bill, 1, '2027-01-20', Repeat.once),
    );
    expect(b.nextPayday, today + 5);
  });

  test('pay list shows what never arrived and the next one', () {
    List<String> ids(Plan p, Day day) => [
      for (final e in nextPay(p, day)) '${e.id} ${e.amount}',
    ];
    expect(ids(plan(), d('2027-01-16')), [
      'pay@2027-01-15 100000',
      'pay@2027-01-30 100000',
    ]);
    final part = plan().settle('e', 'pay@2027-01-15', today, 60000);
    expect(ids(part, today), ['pay@2027-01-15 40000', 'pay@2027-01-30 100000']);
    final ended = plan().endSchedule('pay', d('2027-01-14'));
    expect(ids(ended, today), isEmpty);
    expect(availableUntilPayday(ended, today).missing, ['next payday']);
  });

  test('part payments of a repeating bill stay with their own date', () {
    var p = plan().settle('a', 'rent@2027-01-20', today, 10000);
    CashEvent due() => nextDue(p, today).single;
    expect((due().id, due().amount), ('rent@2027-01-20', -20000));
    expect(p.settled(p.occurrence('rent@2027-01-20')!), 10000);
    expect(
      () => p.settle('b', 'rent@2027-01-20', today, 20001),
      throwsArgumentError,
    );
    p = p.settle('b', 'rent@2027-01-20', today, 20000);
    expect((due().id, due().amount), ('rent@2027-02-20', -30000));
    p = p.reverse('b', today);
    expect((due().id, due().amount), ('rent@2027-01-20', -20000));
    expect(p.journal.entries.length, 3);
  });

  test('monthly dates chosen from a first date', () {
    List<int> on(String first, {int? other, bool lastDay = false}) =>
        Repeat.monthlyFrom(d(first), other: other, lastDay: lastDay).monthDays;
    expect(on('2027-01-15'), [15]);
    expect(on('2027-01-15', other: 30), [15, 30]);
    expect(on('2027-02-28', lastDay: true), [31]);
    expect(on('2027-02-28', other: 15, lastDay: true), [15, 31]);
    expect(() => on('2027-01-15', lastDay: true), throwsArgumentError);
    expect(() => on('2027-01-15', other: 15), throwsArgumentError);
    expect(() => on('2027-01-15', other: 32), throwsArgumentError);
    expect(d('2027-02-28').endsMonth, isTrue);
    expect(d('2028-02-28').endsMonth, isFalse);
  });

  test('a cash correction is marked, and undo restores the cash', () {
    var p = plan().correctCash('c', today, 45000);
    expect(p.cash, 45000);
    expect(p.journal['c']!.isCorrection, isTrue);
    expect(p.correctCash('c', today, 45000).journal.entries.length, 1);
    p = p.reverse('c', today);
    expect(p.cash, 50000);
    expect(p.journal.entries.length, 2);
    expect(p.spend('s', today, 'x', 1).journal['s']!.isCorrection, isFalse);
  });
}
