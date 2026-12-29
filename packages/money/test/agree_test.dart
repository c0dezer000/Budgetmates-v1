import 'dart:math';

import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:test/test.dart';

/// Every screen reads the same plan, so every total has to agree, whatever
/// the person entered.
void main() {
  final today = Day.parse('2027-01-02');

  Plan random(Random r) {
    var p = Plan(
      opening: r.nextInt(5000000),
      buffer: r.nextInt(300000),
      schedules: [
        Schedule(
          id: 'pay',
          name: 'Pay',
          flow: Flow.income,
          amount: 1 + r.nextInt(3000000),
          first: today + (1 + r.nextInt(20)),
          repeat: r.nextBool()
              ? Repeat.everyTwoWeeks
              : Repeat.monthly([15, 31]),
        ),
        for (var i = 0; i < r.nextInt(6); i++)
          Schedule(
            id: 'b$i',
            name: 'Bill $i',
            flow: Flow.bill,
            amount: 1 + r.nextInt(600000),
            first: today + (r.nextInt(60) - 10),
            repeat: [
              Repeat.once,
              Repeat.weekly,
              Repeat.monthly([1 + r.nextInt(31)]),
              Repeat.monthly([1 + r.nextInt(31)], every: 3),
            ][r.nextInt(4)],
          ),
      ],
    );
    for (var i = 0; i < r.nextInt(3); i++) {
      p = p.addLoan(
        'l$i',
        'Loan $i',
        today,
        first: today + r.nextInt(30),
        amount: 1 + r.nextInt(300000),
        times: 1 + r.nextInt(24),
        finalAmount: r.nextBool() ? 1 + r.nextInt(300000) : null,
      );
    }
    final cash = p.cash!;
    if (cash > 10) p = p.reserve('r', today, 'g', 'Goal', 1 + r.nextInt(cash));
    for (final l in loans(p)) {
      if (r.nextInt(3) == 0) {
        p = p.payOff('x', today, l.account.id, 1 + r.nextInt(500000));
      } else if (r.nextInt(3) == 0) {
        p = p.settle('s${l.account.id}', l.next!.id, today, 1);
      }
    }
    return p;
  }

  test('300 made-up plans: every total agrees', () {
    for (var seed = 0; seed < 300; seed++) {
      final p = random(Random(seed)), why = 'plan $seed';
      final worth = p.netWorth;
      expect(
        worth.total,
        worth.liquid! + worth.saved - worth.owed,
        reason: why,
      );
      expect(loans(p).every((l) => l.matches), isTrue, reason: why);
      expect(
        loanMonths(p, today).fold(0, (n, m) => n + m.due),
        worth.owed,
        reason: why,
      );
      // The day by day view, the calendar and the total are the same money.
      final end = today.monthEnd, f = forecast(p, today, end)!;
      expect(f.closing, p.cash! + f.cashIn - f.cashOut, reason: why);
      final month = calendarMonth(p, today, today);
      if (month.missing == null) {
        expect(month.days.last.closing, f.closing, reason: why);
      }
      final a = availableUntilPayday(p, today);
      expect(a.amount == 0 || a.bufferGap == 0, isTrue, reason: why);
      if (a.amount! > 0) {
        // Spending all of it keeps the buffer. One centavo more does not.
        Plan after(int n) => p.spend('e', today, 'e', n);
        expect(
          availableUntilPayday(after(a.amount!), today).bufferGap,
          0,
          reason: why,
        );
        expect(
          availableUntilPayday(after(a.amount! + 1), today).bufferGap,
          1,
          reason: why,
        );
      }
    }
  });

  test('undoing everything leads back to the start', () {
    for (var seed = 0; seed < 100; seed++) {
      var p = random(Random(seed));
      final start = p.opening! + 0;
      for (final e in p.journal.entries.reversed.toList()) {
        if (e.reverses == null && !e.isOpening) p = p.reverse(e.id, today);
      }
      expect(p.cash, start, reason: 'plan $seed');
      expect(p.savedFor('g'), 0);
      expect(loans(p).every((l) => l.matches), isTrue);
    }
  });

  test('good times agree with the check and the first safe day', () {
    var some = 0;
    for (var seed = 0; seed < 40; seed++) {
      final p = random(Random(seed));
      final q = Purchase(day: today, price: 900000);
      final windows = goodTimes(p, today, q, 60);
      final first = earliestSafeDay(p, today, q);
      expect(
        windows.firstOrNull?.from,
        first == null || first > today + 60 ? null : first,
      );
      if (windows.isNotEmpty) some++;
      for (var i = 0; i <= 60; i++) {
        final day = today + i;
        final dips = checkPurchase(p, today, q.on(day)).after!.dips;
        expect(
          windows.any((w) => day >= w.from && day <= w.to),
          dips.every((d) => d.recovered != null && d.recovered! < day),
          reason: 'plan $seed, $day',
        );
      }
    }
    expect(some, inInclusiveRange(5, 39));
  });

  test('good times name nothing when data is missing', () {
    expect(
      goodTimes(Plan(), today, Purchase(day: today, price: 1), 30),
      isEmpty,
    );
  });

  test('a heavy plan stays quick', () {
    var p = Plan(
      opening: 100000000,
      buffer: 0,
      schedules: [
        for (var i = 0; i < 60; i++)
          Schedule(
            id: 'b$i',
            name: 'Bill $i',
            flow: i == 0 ? Flow.income : Flow.bill,
            amount: 1000 + i,
            first: today + i % 28,
            repeat: Repeat.weekly,
          ),
      ],
    );
    final entries = [
      for (var i = 0; i < 10000; i++)
        Entry(
          id: 'e$i',
          day: today + -(i % 700),
          title: 'Entry $i',
          lines: const [
            (account: 'cash', amount: -100),
            (account: 'expense', amount: 100),
          ],
        ),
    ];
    final clock = Stopwatch()..start();
    final journal = Journal(entries);
    // Ten years of entries open at once, not one copy per entry.
    expect(clock.elapsedMilliseconds, lessThan(300));
    clock.reset();
    p = Plan(
      opening: p.opening,
      buffer: 0,
      schedules: p.schedules,
      journal: journal,
    );
    expect(availableUntilPayday(p, today).amount, greaterThan(0));
    calendarMonth(p, today, today);
    forecast(p, today, today.addMonths(12));
    expect(clock.elapsedMilliseconds, lessThan(1500));
    clock.reset();
    goodTimes(p, today, Purchase(day: today, price: 100), 90);
    expect(clock.elapsedMilliseconds, lessThan(1500));
  });
}
