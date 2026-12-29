import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:test/test.dart';

/// Mistakes the review of Phases 2 and 3 found.
final today = Day(2027, 1, 2);
Schedule pay(Day first, {Repeat? repeat, int amount = 200000}) => Schedule(
  id: 'pay',
  name: 'Pay',
  flow: Flow.income,
  amount: amount,
  first: first,
  repeat: repeat ?? Repeat.monthly([5, 20]),
);
Plan plan([List<Schedule> all = const []]) =>
    Plan(opening: 1000000, buffer: 10000, schedules: all);
Purchase phone({int down = 0, bool keep = false}) => Purchase(
  day: today,
  price: 200000,
  down: down,
  installments: (count: 2, amount: 100000, dueDay: 10, finalAmount: null),
  running: keep ? (amount: 5000, dueDay: 12) : null,
);
int coming(Plan p) => upcoming(
  p,
  today,
  today.addMonths(12),
).events.where((e) => e.amount < 0).fold(0, (n, e) => n - e.amount);

void main() {
  group('undoing an installment purchase', () {
    test('also ends its payments, and keeps the history', () {
      final p = buy(plan(), 'x', 'Phone', phone(keep: true));
      expect(coming(p), 200000 + 12 * 5000);
      final u = p.reverse('x-later', today + 1);
      expect(coming(u), 0);
      expect(u.netWorth.owed, 0);
      expect(loans(u), isEmpty);
      expect(u.journal.entries.map((e) => e.id), [
        'x-later',
        'reverse:x-later',
      ]);
      expect(u.account('debt:x')!.archived, isTrue);
      expect(u.schedules.map((s) => s.id), ['x-due', 'x-keep']);
      // A second tap changes nothing.
      expect(identical(u.reverse('x-later', today + 1), u), isTrue);
    });

    test('undoes the down payment with it, from either entry', () {
      final p = buy(plan(), 'x', 'Phone', phone(down: 30000));
      for (final id in ['x-now', 'x-later']) {
        final u = p.reverse(id, today);
        expect(u.cash, 1000000, reason: id);
        expect(u.netWorth.owed, 0, reason: id);
        expect(coming(u), 0, reason: id);
      }
    });

    test('follows a corrected down payment and a late fee', () {
      final p = buy(
        plan(),
        'x',
        'Phone',
        phone(down: 30000),
      ).amend('x-now', today, amount: 40000).addFee('f', today, 'debt:x', 500);
      final u = p.reverse('fix:x-now', today);
      expect((u.cash, u.netWorth.owed, coming(u)), (1000000, 0, 0));
    });

    test('waits for its payments to be undone first', () {
      for (final due in ['x-due@2027-01-10', 'x-keep@2027-01-12']) {
        final p = buy(
          plan(),
          'x',
          'Phone',
          phone(keep: true),
        ).settle('s', due, today, 5000);
        expect(p.canReverse('x-later'), isFalse, reason: due);
        expect(() => p.reverse('x-later', today), throwsArgumentError);
        final u = p.reverse('s', today).reverse('x-later', today);
        expect((u.cash, coming(u)), (1000000, 0), reason: due);
      }
    });

    test('ends the cost to keep a cash purchase', () {
      final p = buy(
        plan(),
        'x',
        'Fan',
        Purchase(day: today, price: 1000, running: (amount: 500, dueDay: 9)),
      );
      final u = p.reverse('x-now', today);
      expect((u.cash, coming(u)), (1000000, 0));
    });

    test('works for a plan that was already running', () {
      final p = plan().addLoan(
        'x',
        'Sofa',
        today,
        first: today + 8,
        amount: 100000,
        times: 3,
      );
      final u = p.reverse(Entry.opening('debt:x'), today);
      expect((u.netWorth.owed, coming(u)), (0, 0));
    });

    test('its amount cannot drift from its payments', () {
      final p = buy(plan(), 'x', 'Phone', phone());
      expect(p.canAmend('x-later'), isFalse);
      expect(
        () => p.amend('x-later', today, amount: 150000),
        throwsArgumentError,
      );
    });
  });

  group('undoing a late fee', () {
    Plan late() =>
        buy(plan(), 'x', 'Phone', phone()).addFee('f', today, 'debt:x', 5000);
    String fee(Plan p) => p.journal.entries.last.id;

    test('takes it off the payment too', () {
      final p = late();
      expect((p.netWorth.owed, coming(p)), (205000, 205000));
      expect(identical(p.addFee('f', today, 'debt:x', 5000), p), isTrue);
      final u = p.reverse(fee(p), today);
      expect((u.netWorth.owed, coming(u)), (200000, 200000));
      expect(loans(u).single.matches, isTrue);
      expect(u.schedules.single.changes, isEmpty);
    });

    test('after a part payment, as long as that still fits', () {
      final p = late();
      final part = p.settle('s', 'x-due@2027-01-10', today, 100000);
      final u = part.reverse(fee(p), today);
      expect((u.netWorth.owed, coming(u)), (100000, 100000));
      final full = p.settle('s', 'x-due@2027-01-10', today, 105000);
      expect(full.canReverse(fee(p)), isFalse);
      expect(() => full.reverse(fee(p), today), throwsArgumentError);
    });

    test('only that fee, on a skipped or moved date too', () {
      var p = late();
      final first = fee(p);
      p = p.addFee('g', today, 'debt:x', 700);
      p = p.changeDate('x-due@2027-01-10', day: today + 9);
      final u = p.reverse(first, today);
      expect((u.netWorth.owed, coming(u)), (200700, 200700));
      expect(u.occurrence('x-due@2027-01-10')!.day, today + 9);
      final s = p.skip('x-due@2027-01-10').reverse(first, today);
      expect(
        s.unskip('x-due@2027-01-10').occurrence('x-due@2027-01-10')!.amount,
        100700,
      );
    });

    test('a fee is undone, not corrected or refunded', () {
      final p = late();
      expect(p.canAmend(fee(p)), isFalse);
      expect(p.refundable(fee(p)), 0);
    });
  });

  group('pay to count on', () {
    test('a part-paid payday is not a day to save on', () {
      final p = plan([pay(Day(2027, 1, 5))])
          .settle('s', 'pay@2027-01-05', today, 50000);
      expect(paydaysBefore(p, today, Day(2027, 1, 15)), isEmpty);
      expect(saveFirst(p, today, 100000, Day(2027, 1, 15)), isNull);
      expect(paydaysBefore(p, today, Day(2027, 1, 21)), [Day(2027, 1, 20)]);
    });

    test('nothing past payday is judged when no pay is coming', () {
      final stopped = plan([pay(Day(2027, 1, 5))]).stopAt('pay@2027-01-05');
      final buying = Purchase(day: today, price: 100);
      for (final p in [
        stopped,
        plan(),
        plan([pay(today + -1, repeat: Repeat.once)]),
      ]) {
        final tried = tryOut(p, today, today + 30, const WhatIf());
        expect(tried.missing, ['next payday']);
        expect(tried.forecast, isNull);
        expect(checkPurchase(p, today, buying).missing, ['next payday']);
        expect(earliestSafeDay(p, today, buying), isNull);
        expect(goodTimes(p, today, buying, 30), isEmpty);
      }
    });

    test('pay that ends later is known, not missing', () {
      final p = plan([pay(Day(2027, 1, 5))])
          .endSchedule('pay', Day(2027, 1, 6));
      expect(missingForLater(p, today), isEmpty);
      expect(missingForLater(p, Day(2027, 1, 5)), ['next payday']);
    });
  });

  test('an undo means it never happened, a refund has its own day', () {
    // 1,000 now, 100 in on Jan 2 and 700 out on Jan 5.
    final p = Plan(opening: 100000, buffer: 0)
        .receive('in', today, 'Gift', 10000)
        .spend('out', Day(2027, 1, 5), 'Shoes', 70000);
    final now = Day(2027, 1, 10);
    int? on(Plan p, int d) => calendarMonth(p, now, now).days[d - 1].closing;
    expect(on(p.reverse('out', now), 6), 110000);
    expect(on(p.refund('r', 'out', Day(2027, 1, 9), 70000), 6), 40000);
    expect(on(p.refund('r', 'out', Day(2027, 1, 9), 70000), 9), 110000);
    // A correction counts from the day of the entry it corrects.
    expect(on(p.amend('out', now, amount: 60000), 6), 50000);
  });
}
