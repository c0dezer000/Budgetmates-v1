import 'dart:math';

import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:test/test.dart';

Day d(String s) => Day.parse(s);
final today = d('2027-01-02');

Schedule bill(
  String id,
  String first,
  int amount, {
  Repeat? repeat,
  int? times,
}) => Schedule(
  id: id,
  name: id,
  flow: Flow.bill,
  amount: amount,
  first: d(first),
  repeat: repeat ?? Repeat.once,
  times: times,
);
Schedule pay(String first, int amount, [Repeat repeat = Repeat.once]) =>
    Schedule(
      id: 'pay',
      name: 'Pay',
      flow: Flow.income,
      amount: amount,
      first: d(first),
      repeat: repeat,
    );
List<String> days(Schedule s, String end) => [
  for (final o in s.through(d(end))) '${o.day}',
];

void main() {
  group('days', () {
    test('rejects impossible days', () {
      for (final s in ['2027-02-29', '2027-13-01', '2027-1-1', '2027-00-10']) {
        expect(() => Day.parse(s), throwsFormatException, reason: s);
      }
      expect('${Day.parse('2028-02-29')}', '2028-02-29');
    });
    test('Manila midnight', () {
      expect('${Day.manila(DateTime.utc(2027, 1, 1, 15, 59))}', '2027-01-01');
      expect('${Day.manila(DateTime.utc(2027, 1, 1, 16))}', '2027-01-02');
    });
    test('adding months across a year end and short months', () {
      expect('${d('2027-01-31').addMonths(1)}', '2027-02-28');
      expect('${d('2027-12-15').addMonths(1)}', '2028-01-15');
    });
  });

  group('schedules', () {
    test('day 31 uses short month ends and returns to 31', () {
      final s = bill('b', '2027-01-31', 1, repeat: Repeat.monthly([31]));
      expect(days(s, '2027-04-30'), [
        '2027-01-31',
        '2027-02-28',
        '2027-03-31',
        '2027-04-30',
      ]);
    });
    test('weekly and every two weeks', () {
      expect(
        days(bill('w', '2027-01-01', 1, repeat: Repeat.weekly), '2027-01-20'),
        ['2027-01-01', '2027-01-08', '2027-01-15'],
      );
      expect(
        days(
          bill('w', '2027-01-01', 1, repeat: Repeat.everyTwoWeeks),
          '2027-02-01',
        ),
        ['2027-01-01', '2027-01-15', '2027-01-29'],
      );
    });
    test('IDs stay unique when two days share one date', () {
      final s = bill('b', '2027-02-01', 1, repeat: Repeat.monthly([30, 31]));
      final ids = [for (final o in s.through(d('2027-03-31'))) o.id];
      expect(ids, [
        'b@2027-02-30',
        'b@2027-02-31',
        'b@2027-03-30',
        'b@2027-03-31',
      ]);
      final p = Plan(opening: 100, buffer: 0, schedules: [s]);
      expect(p.occurrence('b@2027-02-31')!.day, d('2027-02-28'));
      expect(
        p
            .settle('e', 'b@2027-02-31', today, 1)
            .left(p.occurrence('b@2027-02-30')!),
        1,
      );
    });
    test('uneven last payment and end date', () {
      final s = Schedule(
        id: 'i',
        name: 'i',
        flow: Flow.installment,
        amount: 100,
        first: d('2027-01-10'),
        repeat: Repeat.monthly([10]),
        times: 3,
        finalAmount: 40,
      );
      expect(
        [for (final o in s.through(d('2028-01-01'))) o.amount],
        [100, 100, 40],
      );
      final e = Schedule(
        id: 'e',
        name: 'e',
        flow: Flow.bill,
        amount: 1,
        first: d('2027-01-10'),
        repeat: Repeat.monthly([10]),
        until: d('2027-02-10'),
      );
      expect(days(e, '2028-01-01'), ['2027-01-10', '2027-02-10']);
    });
    test('rejects bad input', () {
      expect(() => bill('b', '2027-01-01', 0), throwsArgumentError);
      expect(() => bill('a@b', '2027-01-01', 1), throwsArgumentError);
      expect(() => Repeat.monthly([]), throwsArgumentError);
      expect(() => Repeat.monthly([32]), throwsArgumentError);
    });
  });

  group('history', () {
    final p = Plan(
      opening: 1000,
      buffer: 0,
      schedules: [bill('b', '2027-01-05', 500), pay('2027-01-15', 900)],
    );
    test('same ID with a different amount is refused', () {
      final one = p.spend('x', today, 'Lunch', 100);
      expect(identical(one.spend('x', today, 'Lunch', 100), one), isTrue);
      expect(
        () => one.spend('x', today, 'Lunch', 200),
        throwsA(isA<EntryConflict>()),
      );
    });
    test('undo is linked, dated and happens once', () {
      final undone = p.spend('x', today, 'Lunch', 100).reverse('x', today + 1);
      expect(undone.cash, 1000);
      expect(undone.journal.entries.last.reverses, 'x');
      expect(undone.journal.entries.last.day, today + 1);
      expect(identical(undone.reverse('x', today + 5), undone), isTrue);
      expect(() => undone.reverse('reverse:x', today), throwsArgumentError);
      expect(() => undone.reverse('nothing', today), throwsArgumentError);
    });
    test('a retry after undo does not bring the entry back', () {
      final undone = p.spend('x', today, 'Lunch', 100).reverse('x', today);
      expect(undone.spend('x', today, 'Lunch', 100).cash, 1000);
    });
    test('cannot pay more than is left', () {
      expect(
        () => p.settle('e', 'b@2027-01-05', today, 501),
        throwsArgumentError,
      );
      final half = p.settle('e', 'b@2027-01-05', today, 300);
      expect(
        () => half.settle('f', 'b@2027-01-05', today, 300),
        throwsArgumentError,
      );
      expect(
        identical(half.settle('e', 'b@2027-01-05', today, 300), half),
        isTrue,
      );
      expect(half.settle('f', 'b@2027-01-05', today, 200).cash, 500);
    });
    test('received pay replaces the expected pay', () {
      final got = p.settle('e', 'pay@2027-01-15', today, 900);
      expect(got.cash, 1900);
      expect(
        forecast(got, today, d('2027-02-01'))!.cashOn(d('2027-02-01')),
        1400,
      );
    });
    test('every account adds up to zero', () {
      var q = p.spend('a', today, 'A', 70).receive('b', today, 'B', 30);
      q = q.settle('c', 'b@2027-01-05', today, 500).reverse('a', today);
      q = q.correctCash('d', today, 777);
      expect(q.cash, 777);
      expect(identical(q.correctCash('d', today, 777), q), isTrue);
      final accounts = {
        for (final e in q.journal.entries)
          for (final l in e.lines) l.account,
      };
      expect(accounts.fold<int>(0, (n, a) => n + q.journal.balance(a)), 0);
    });
    test('unbalanced and forged entries are refused', () {
      expect(
        () => Entry(
          id: 'x',
          day: today,
          title: 'x',
          lines: [
            (account: 'cash', amount: 15),
            (account: 'expense', amount: -14),
          ],
        ),
        throwsArgumentError,
      );
      final one = p.spend('x', today, 'Lunch', 100);
      final fake = Entry(
        id: 'y',
        day: today,
        title: 'y',
        lines: [
          (account: 'cash', amount: 500),
          (account: 'expense', amount: -500),
        ],
        reverses: 'x',
      );
      expect(() => one.journal.post(fake), throwsArgumentError);
    });
    test('unknown links are named, not guessed', () {
      for (final id in ['z@2027-01-05', 'b@2027-01-06', 'b', 'b@2027-99-01']) {
        expect(p.occurrence(id), isNull, reason: id);
      }
    });
  });

  group('purchases', () {
    final p = Plan(
      opening: 1000,
      buffer: 100,
      schedules: [bill('b', '2027-01-05', 950), pay('2027-01-15', 5000)],
    );
    test('an earlier dip does not block a later purchase', () {
      final q = Purchase(day: today, price: 3000);
      expect(earliestSafeDay(p, today, q), d('2027-01-16'));
    });
    test('missing data gives no answer', () {
      final empty = Plan(schedules: [pay('2027-01-15', 1)]);
      final q = Purchase(day: today, price: 1);
      expect(checkPurchase(empty, today, q).safe, isNull);
      expect(checkPurchase(empty, today, q).missing, ['cash today', 'buffer']);
      expect(earliestSafeDay(empty, today, q), isNull);
    });
    test('down payment, fees and uneven last payment', () {
      final q = Purchase(
        day: today,
        price: 1000,
        down: 200,
        fees: 50,
        installments: (count: 3, amount: 300, dueDay: 25, finalAmount: 260),
      );
      expect(q.paid, 1110);
      expect(q.premium, 60);
    });
    test('past days and bad terms are refused', () {
      expect(
        () => checkPurchase(p, today, Purchase(day: today + -1, price: 1)),
        throwsArgumentError,
      );
      expect(() => Purchase(day: today, price: 0), throwsArgumentError);
      expect(
        () => Purchase(day: today, price: 5, down: 1),
        throwsArgumentError,
      );
    });
  });

  test('typed amounts and shown amounts', () {
    expect(parseCentavos('0.08'), 8);
    expect(parseCentavos(' 15000 '), 1500000);
    expect(parseCentavos('4.5'), 450);
    for (final s in ['', '1.001', '-5', '1,000', '1e3', '.5', '12345678901']) {
      expect(parseCentavos(s), isNull, reason: s);
    }
    expect(formatPesos(-121055), '−₱1,210.55');
    expect(formatPesos(123456700), '₱1,234,567');
    expect(formatPesos(5), '₱0.05');
  });

  test('unpaid list shows overdue items and the next of each bill', () {
    var p = Plan(
      opening: 9000,
      buffer: 0,
      schedules: [
        bill('net', '2026-12-20', 100, repeat: Repeat.monthly([20])),
        bill('rent', '2027-01-05', 500, repeat: Repeat.monthly([5])),
        pay('2027-01-15', 1),
      ],
    );
    List<String> ids() => [for (final e in nextDue(p, today)) e.id];
    expect(ids(), ['net@2026-12-20', 'rent@2027-01-05', 'net@2027-01-20']);
    p = p.settle('e', 'rent@2027-01-05', today, 500);
    expect(ids(), ['net@2026-12-20', 'net@2027-01-20', 'rent@2027-02-05']);
    p = p.endSchedule('net', today);
    expect(ids(), ['net@2026-12-20', 'rent@2027-02-05']);
    expect(p.cash, 8500);
    expect(() => p.endSchedule('x', today), throwsArgumentError);
    expect(() => p.addSchedule(p.schedules.first), throwsArgumentError);
  });

  test('a payday many years away is still found', () {
    final p = Plan(opening: 5, buffer: 0, schedules: [pay('2040-01-01', 1)]);
    expect(availableUntilPayday(p, today).payday, d('2040-01-01'));
  });

  test('savings totals from the v3 handoff', () {
    for (final (each, periods) in [(300000, 15), (500000, 9), (750000, 6)]) {
      expect(periodsNeeded(4500000, each), periods);
    }
    expect(periodsNeeded(fundingGap(11000000, 2000000), 1500000), 6);
    expect(periodsNeeded(100, 0), isNull);
    expect(contributions(100, 3), [34, 34, 32]);
  });

  test('300 random plans match a plain day-by-day count', () {
    final r = Random(7);
    for (var n = 0; n < 300; n++) {
      final repeats = [
        Repeat.once,
        Repeat.weekly,
        Repeat.everyTwoWeeks,
        Repeat.monthly([1 + r.nextInt(31)]),
      ];
      final schedules = [
        for (var i = 0; i < 6; i++)
          Schedule(
            id: 's$i',
            name: 's$i',
            flow: Flow.values[r.nextInt(4)],
            amount: 1 + r.nextInt(5000),
            first: today + r.nextInt(60),
            repeat: repeats[r.nextInt(4)],
            times: r.nextBool() ? null : 1 + r.nextInt(5),
          ),
      ];
      final buffer = r.nextInt(3000), opening = r.nextInt(9000);
      final p = Plan(opening: opening, buffer: buffer, schedules: schedules);
      final end = today + 150, f = forecast(p, today, end)!;
      final all = [
        for (final s in schedules)
          for (final o in s.through(end))
            // Pay due today counts only once it is recorded.
            if (s.flow != Flow.income || o.day > today) o,
      ];
      var cash = opening, low = opening;
      Day? below = opening < buffer ? today : null;
      for (var day = today; day <= end; day += 1) {
        final now = all.where((o) => o.day == day);
        for (final out in [true, false]) {
          for (final o in now) {
            if ((o.schedule.flow == Flow.income) == out) continue;
            cash += o.schedule.flow == Flow.income ? o.amount : -o.amount;
          }
          low = min(low, cash);
          if (cash < buffer) below ??= day;
        }
        expect(f.cashOn(day), cash);
      }
      expect(f.lowest, low);
      expect(f.firstBelowBuffer, below);
    }
  });

  test('a year of possible purchase days is searched quickly', () {
    final p = Plan(
      opening: 100000,
      buffer: 0,
      schedules: [
        pay('2027-01-15', 100, Repeat.monthly([15])),
        for (var i = 0; i < 30; i++)
          bill('b$i', '2027-01-20', 1, repeat: Repeat.monthly([1 + i % 28])),
      ],
    );
    final watch = Stopwatch()..start();
    expect(
      earliestSafeDay(p, today, Purchase(day: today, price: 9999999)),
      isNull,
    );
    expect(watch.elapsedMilliseconds, lessThan(5000));
    printOnFailure('${watch.elapsedMilliseconds} ms');
  });
}
