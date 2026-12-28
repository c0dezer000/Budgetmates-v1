import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:test/test.dart';

/// The person of the brief, without the older installments.
Plan alex() => Plan(
  opening: 1500000,
  buffer: 100000,
  schedules: [
    Schedule(
      id: 'pay',
      name: 'Pay',
      flow: Flow.income,
      amount: 1500000,
      first: Day.parse('2027-01-15'),
      repeat: Repeat.monthly([1, 15]),
    ),
    Schedule(
      id: 'food',
      name: 'Essentials',
      flow: Flow.bill,
      amount: 1200000,
      first: Day.parse('2027-01-05'),
      repeat: Repeat.monthly([5]),
    ),
  ],
);

void main() {
  final today = Day.parse('2027-01-02');
  final cash = Purchase(
    day: today,
    price: 4500000,
    fees: 20000,
    running: (amount: 50000, dueDay: 27),
  );
  final loan = Purchase(
    day: today,
    price: 4500000,
    down: 100000,
    fees: 20000,
    installments: (count: 12, amount: 420000, dueDay: 25, finalAmount: 400000),
    running: (amount: 50000, dueDay: 27),
  );
  List<(Day, int)> events(Forecast f) => [
    for (final e in f.events) (e.day, e.amount),
  ];

  for (final (name, p) in [('cash', cash), ('installments', loan)]) {
    test('a real $name purchase matches its preview exactly', () {
      final plan = alex(), preview = checkPurchase(plan, today, p).after!;
      final bought = buy(plan, 'x', 'Laptop', p);
      final real = forecast(bought, today, preview.end)!;
      expect(real.lowest, preview.lowest);
      expect(real.closing, preview.closing);
      expect(
        events(real),
        events(preview).where((e) => e.$1 > today || e.$2 > 0),
      );
      // Checking alone changed nothing.
      expect(plan.journal.entries, isEmpty);
      expect(plan.schedules, hasLength(2));
    });
  }

  test('a double tap buys once', () {
    final once = buy(alex(), 'x', 'Laptop', loan);
    expect(identical(buy(once, 'x', 'Laptop', loan), once), isTrue);
    expect(once.schedules.map((s) => s.id).toSet(), hasLength(4));
  });

  test('a loan is owed once, and paying it ends at zero', () {
    var p = buy(alex(), 'x', 'Laptop', loan);
    // 11 x 4,200 + 4,000 is owed. 1,000 down and 200 delivery were paid.
    expect(p.netWorth.owed, 5020000);
    expect(p.cash, 1380000);
    expect(p.netWorth.total, 1500000 - loan.paid);
    final due = p.schedules.firstWhere((s) => s.pays != null);
    for (final o in due.through(loan.lastPayment!)) {
      p = p.settle('p${o.id}', o.id, o.day, o.amount);
    }
    expect(p.netWorth.owed, 0);
    // Repayments are not spending again.
    expect(p.netWorth.total, 1500000 - loan.paid);
  });

  test('an installment plan with nothing to pay today', () {
    final p = Purchase(
      day: today,
      price: 1200000,
      installments: (count: 6, amount: 220000, dueDay: 10, finalAmount: null),
    );
    final bought = buy(alex(), 'x', 'Monitor', p);
    expect(bought.cash, 1500000);
    expect(bought.netWorth.owed, 1320000);
    expect((p.premium, p.lastPayment), (120000, Day.parse('2027-06-10')));
    expect(p.firstPayment, Day.parse('2027-01-10'));
    expect(p.on(Day.parse('2027-01-10')).firstPayment, p.firstPayment);
  });

  test('saving first splits the price over the paydays before it', () {
    // Jan 15, Feb 1, Feb 15 and Mar 1 come before Mar 10.
    final s = saveFirst(alex(), today, 1000001, Day.parse('2027-03-10'))!;
    expect((s.paydays, s.each), (4, 250001));
    expect(saveFirst(alex(), today, 100, Day.parse('2027-01-15')), isNull);
    expect(saveFirst(Plan(opening: 1, buffer: 0), today, 100, today), isNull);
  });
}
