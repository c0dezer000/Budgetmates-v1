import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:test/test.dart';

void main() {
  final today = Day.parse('2027-01-02');
  Matcher refused = throwsA(isA<ArgumentError>());
  Plan start() => Plan(
    opening: 1000000,
    buffer: 100000,
  ).spend('e', today, 'Shoes', 90000, category: Category.shopping);

  test('a refund is linked, saved once and never more than was spent', () {
    final p = start().refund('r', 'e', today, 40000);
    final r = p.journal['r']!;
    expect((r.refunds, r.title, r.category), ('e', 'Shoes', Category.shopping));
    expect((r.arrives, r.isCorrection, r.moves), (true, false, false));
    expect(identical(p.refund('r', 'e', today, 40000), p), isTrue);
    expect(() => p.refund('s', 'e', today, 50001), refused);
    expect(() => p.refund('s', 'e', today, 0), refused);
    expect(() => p.refund('s', 'e', today + -1, 1), refused);
  });

  test('only spending that still counts can be refunded', () {
    final p = start().receive('i', today, 'Gift', 5);
    expect(() => p.refund('r', 'i', today, 5), refused);
    expect(() => p.refund('r', 'no', today, 5), refused);
    expect(() => p.reverse('e', today).refund('r', 'e', today, 5), refused);
    final back = p.refund('r', 'e', today, 5);
    expect(() => back.refund('s', 'r', today, 5), refused);
    expect(back.refundable('r'), 0);
  });

  test('an entry with a refund waits until the refund is undone', () {
    final p = start().refund('r', 'e', today, 40000);
    expect(() => p.reverse('e', today), refused);
    expect(() => p.amend('e', today, amount: 5), refused);
    expect(() => p.amend('r', today, amount: 5), refused);
    final q = p.reverse('r', today).reverse('e', today);
    expect(q.cash, 1000000);
  });

  test('a refunded bill stays paid', () {
    final p = Plan(
      opening: 1000000,
      buffer: 0,
      schedules: [
        Schedule(
          id: 'b',
          name: 'Net',
          flow: Flow.bill,
          amount: 100,
          first: today,
        ),
      ],
    ).settle('p', 'b@$today', today, 100).refund('r', 'p', today, 60);
    expect(p.left(p.occurrence('b@$today')!), 0);
    expect(p.cash, 999960);
  });

  test('gross pay is never less than what arrives', () {
    Schedule pay(int? gross, [Flow flow = Flow.income]) => Schedule(
      id: 'p',
      name: 'Pay',
      flow: flow,
      amount: 100,
      gross: gross,
      first: today,
      repeat: Repeat.weekly,
    );
    expect(pay(150).gross, 150);
    expect(() => pay(99), refused);
    expect(() => pay(150, Flow.bill), refused);
    final p = Plan(schedules: [pay(150)]).changeFrom(
      'p@${today + 7}',
      'n',
      name: 'Pay',
      amount: 200,
      day: today + 7,
      repeat: Repeat.weekly,
      reliable: false,
      gross: 260,
    );
    expect((p.schedules.last.gross, p.schedules.last.reliable), (260, false));
  });

  group('alerts', () {
    Schedule due(String id, int inDays, int amount, [Flow flow = Flow.bill]) =>
        Schedule(
          id: id,
          name: id,
          flow: flow,
          amount: amount,
          first: today + inDays,
        );
    Plan plan(List<Schedule> all, {Day? payday}) => Plan(
      opening: 1000000,
      buffer: 100000,
      nextPayday: payday ?? today + 13,
      schedules: all,
    );
    List<String> ids(Plan p) => [for (final a in alerts(p, today)) a.id];

    test('late, soon and missing pay, the most urgent first', () {
      final p = plan([
        due('late', -2, 100),
        due('now', 0, 100),
        due('soon', 3, 100),
        due('far', 4, 100),
        due('pay', -1, 100, Flow.income),
      ]);
      expect(ids(p), [
        'late:late@${today + -2}',
        'soon:now@$today',
        'soon:soon@${today + 3}',
        'pay:pay@${today + -1}',
      ]);
      final paid = p.settle('x', 'late@${today + -2}', today, 100);
      expect(ids(paid), isNot(contains('late:late@${today + -2}')));
    });

    test('a real shortage comes first and is not called a buffer gap', () {
      final short = alerts(plan([due('a', 5, 1100000)]), today).first;
      expect((short.kind, short.day), (AlertKind.cashShort, today + 5));
      expect(short.amount, 100000);
      final gap = alerts(plan([due('a', 5, 950000)]), today).first;
      expect((gap.kind, gap.amount), (AlertKind.bufferGap, 50000));
    });

    test('a missing payday is named, and a new plan has no alerts', () {
      expect(ids(plan([], payday: today)), ['payday']);
      expect(ids(plan([])), isEmpty);
    });
  });
}
