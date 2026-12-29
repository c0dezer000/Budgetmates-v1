import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:test/test.dart';

void main() {
  final today = Day.parse('2027-01-02');
  Matcher refused = throwsA(isA<ArgumentError>());
  Plan start() => Plan(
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
        id: 'rent',
        name: 'Rent',
        flow: Flow.bill,
        amount: 600000,
        first: Day.parse('2027-01-05'),
        repeat: Repeat.monthly([5]),
      ),
    ],
  );

  test('money set aside leaves the limit but not the net worth', () {
    final p = start().reserve('r', today, 'g', 'Laptop', 300000);
    expect(p.savedFor('g'), 300000);
    expect(availableUntilPayday(p, today).amount, 500000);
    expect(p.netWorth.total, 1500000);
    expect(identical(p.reserve('r', today, 'g', 'Laptop', 300000), p), isTrue);
  });

  test('never more than there is, in both directions', () {
    expect(() => start().reserve('r', today, 'g', 'x', 1500001), refused);
    expect(() => start().reserve('r', today, 'g', 'x', 0), refused);
    final p = start().reserve('r', today, 'g', 'x', 300000);
    expect(() => p.release('b', today, 'g', 300001), refused);
    final q = p.release('b', today, 'g', 100000);
    expect((q.savedFor('g'), q.cash), (200000, 1300000));
  });

  test('closing a goal gives everything back once', () {
    final p = start().reserve('r', today, 'g', 'Laptop', 300000);
    final done = p.closeGoal('c', today, 'g');
    expect((done.savedFor('g'), done.cash), (0, 1500000));
    expect(identical(done.closeGoal('c', today, 'g'), done), isTrue);
    expect(identical(start().closeGoal('c', today, 'g'), start()), isFalse);
    expect(start().closeGoal('c', today, 'g').cash, 1500000);
    // It can hold money again later.
    expect(done.reserve('s', today, 'g', 'Laptop', 5).savedFor('g'), 5);
  });

  test('goals one after another, or all together', () {
    // Paydays: Jan 15, Feb 1, Feb 15, Mar 1, Mar 15, ...
    List<String?> days(List<int> gaps, int each, bool together) => [
      for (final d in finishDays(
        start(),
        today,
        gaps,
        each,
        together: together,
      ))
        d?.toString(),
    ];
    expect(days([200000, 300000], 100000, false), ['2027-02-01', '2027-03-15']);
    expect(days([200000, 300000], 100000, true), ['2027-03-01', '2027-03-15']);
    // Money left over from one goal goes on to the next on the same payday.
    expect(days([50000, 50000], 100000, false), ['2027-01-15', '2027-01-15']);
    expect(days([0, 1], 1, false), ['2027-01-02', '2027-01-15']);
    // No money means no date, never an invented one.
    expect(days([100], 0, true), [null]);
    expect(finishDays(Plan(), today, [5], 5), [null]);
  });

  test('every centavo is given out exactly once', () {
    expect(
      finishDays(start(), today, [100, 100, 100], 100, together: true),
      List.filled(3, Day.parse('2027-02-15')),
    );
  });

  test('a month of bills, for an emergency fund', () {
    expect(monthlyBills(start(), today), 600000);
    expect(monthlyBills(Plan(), today), 0);
  });
}
