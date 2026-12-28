import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:test/test.dart';

void main() {
  final today = Day.parse('2027-01-02');
  final refused = throwsA(isA<ArgumentError>());
  Plan tv() => Plan(opening: 1500000, buffer: 0).addLoan(
    'tv',
    'TV',
    today,
    first: Day.parse('2027-01-10'),
    amount: 100000,
    times: 3,
  );

  test('adding twice changes nothing', () {
    final p = tv();
    expect(
      identical(
        p.addLoan('tv', 'TV', today, first: today, amount: 1, times: 1),
        p,
      ),
      isTrue,
    );
    expect(p.cash, 1500000);
  });

  test('each plan says what is next and when it ends', () {
    final p = tv().settle('a', 'tv-due@2027-01-10', today, 100000);
    final l = loans(p).single;
    expect((l.account.name, l.owed, l.left.length), ('TV', 200000, 2));
    expect(
      (l.next!.day, l.end),
      (Day.parse('2027-02-10'), Day.parse('2027-03-10')),
    );
    expect(l.matches, isTrue);
  });

  test('a total that does not match its dates is noticed', () {
    final l = loans(tv().correctBalance('c', today, 'debt:tv', 350000)).single;
    expect(l.matches, isFalse);
    expect(
      debtFree(tv().correctBalance('c', today, 'debt:tv', 350000), today),
      isNull,
    );
  });

  test('paying off happens once and closes the dates', () {
    final p = tv().payOff('x', today, 'debt:tv', 270000);
    expect(identical(p.payOff('x', today, 'debt:tv', 270000), p), isTrue);
    expect(() => p.payOff('y', today, 'debt:tv', 1), refused);
    expect(() => p.settle('s', 'tv-due@2027-01-10', today, 1), refused);
    expect(() => tv().payOff('x', today, 'debt:tv', 0), refused);
    expect(() => tv().payOff('x', today, 'cash', 5), refused);
    expect(loans(p), isEmpty);
    final id = p.journal.entries.last.id;
    expect(() => p.amend(id, today, amount: 5), refused);
    expect(p.refundable(id), 0);
    expect(p.journal.entries.last.moves, isFalse);
    expect(p.journal.entries.last.isCorrection, isFalse);
  });

  test('older payments stay while the early payment counts', () {
    final p = tv()
        .settle('a', 'tv-due@2027-01-10', today, 100000)
        .payOff('x', today, 'debt:tv', 200000);
    expect(() => p.reverse('a', today), refused);
    expect(p.canReverse('a'), isFalse);
    final open = p.reverse(Entry.payingOff('debt:tv', 'x'), today);
    expect(open.canReverse('a'), isTrue);
    expect(open.reverse('a', today).netWorth.owed, 300000);
  });

  test('a paid off plan leaves the monthly costs', () {
    expect(monthlyBills(tv(), today), 25000);
    expect(monthlyBills(tv().payOff('x', today, 'debt:tv', 1), today), 0);
  });

  test('a fee needs a payment to join', () {
    final p = tv().payOff('x', today, 'debt:tv', 270000);
    expect(() => p.addFee('f', today, 'debt:tv', 5000), refused);
    expect(() => tv().addFee('f', today, 'debt:tv', 0), refused);
  });
}
