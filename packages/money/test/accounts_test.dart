import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:test/test.dart';

void main() {
  final today = Day.parse('2027-01-02');
  Matcher refused = throwsA(isA<ArgumentError>());
  const bank = Account('cash:b', 'BPI', AccountKind.bank);
  const card = Account('debt:v', 'Visa', AccountKind.credit);
  Plan start() => Plan(opening: 1000000, buffer: 0)
      .addAccount(bank, today, balance: 200000, counted: true)
      .addAccount(card, today, balance: 50000);

  test('a plan always has its cash account first', () {
    expect(Plan().accounts.single.id, 'cash');
    expect(start().accounts.map((a) => a.id), ['cash', 'cash:b', 'debt:v']);
    expect(Plan().balanceOf('cash'), isNull);
  });

  test('an account cannot be of one kind and count as another', () {
    expect(
      () => Account.make('x', 'Visa', AccountKind.credit),
      returnsNormally,
    );
    expect(Account.make('x', 'Visa', AccountKind.credit).id, 'debt:x');
    expect(Account.make('x', 'Save', AccountKind.savings).id, 'saved:x');
    expect(Account.make('x', 'BPI', AccountKind.bank).spendable, isTrue);
    expect(
      Account.make('x', 'BPI', AccountKind.bank, setAside: true).spendable,
      isFalse,
    );
    expect(
      () => Plan().addAccount(
        const Account('cash:v', 'Visa', AccountKind.credit),
        today,
      ),
      refused,
    );
  });

  test('adding twice changes nothing, and wrong amounts are refused', () {
    final p = start();
    expect(identical(p.addAccount(bank, today, balance: 5), p), isTrue);
    const save = Account('saved:s', 'Save', AccountKind.savings);
    expect(() => p.addAccount(save, today, balance: -1), refused);
    // More than the cash it should already be part of.
    expect(
      () => p.addAccount(save, today, balance: 800001, counted: true),
      refused,
    );
    const loan = Account('debt:l', 'Loan', AccountKind.credit);
    expect(() => p.addAccount(loan, today, balance: 1, counted: true), refused);
  });

  test('transfers need two different open accounts', () {
    final p = start();
    expect(() => p.transfer('t', today, 'cash', 'cash', 1), refused);
    expect(() => p.transfer('t', today, 'cash', 'cash:no', 1), refused);
    expect(() => p.transfer('t', today, 'cash', 'cash:b', 0), refused);
    final moved = p.transfer('t', today, 'cash', 'cash:b', 100);
    expect(
      identical(moved.transfer('t', today, 'cash', 'cash:b', 100), moved),
      isTrue,
    );
    final e = moved.journal['t']!;
    expect((e.moves, e.amount, e.cash, e.title), (true, 100, 0, 'Cash to BPI'));
    expect(() => moved.amend('t', today, amount: 50), refused);
  });

  test('income cannot go into a debt', () {
    expect(
      () => start().receive('i', today, 'Pay', 5, account: 'debt:v'),
      refused,
    );
  });

  test('only an empty account can be archived, and it takes nothing more', () {
    final p = start();
    expect(() => p.archive('cash:b', true), refused);
    expect(() => p.archive('cash', true), refused);
    final done = p
        .transfer('t', today, 'cash:b', 'cash', 200000)
        .archive('cash:b', true);
    expect(done.account('cash:b')!.archived, isTrue);
    expect(() => done.spend('e', today, 'x', 1, account: 'cash:b'), refused);
    expect(done.archive('cash:b', false).account('cash:b')!.archived, isFalse);
  });

  test('a card with a coming bill cannot be archived', () {
    final p = start()
        .transfer('t', today, 'cash', 'debt:v', 50000)
        .addSchedule(
          Schedule(
            id: 'v',
            name: 'Visa bill',
            flow: Flow.bill,
            amount: 100,
            first: today + 5,
            repeat: Repeat.weekly,
            pays: 'debt:v',
          ),
        );
    expect(() => p.archive('debt:v', true), refused);
    expect(p.stopAt('v@${today + 5}').archive('debt:v', true), isA<Plan>());
    expect(
      p
          .changeFrom(
            'v@${today + 5}',
            'n',
            name: 'Visa',
            amount: 200,
            day: today + 5,
            repeat: Repeat.weekly,
          )
          .schedules
          .last
          .pays,
      'debt:v',
    );
  });

  test('a correction can move an expense to another account', () {
    final p = start().spend('e', today, 'Lunch', 5000);
    final q = p.amend('e', today, amount: 5000, account: 'cash:b');
    expect(q.cash, p.cash);
    expect((q.balanceOf('cash'), q.balanceOf('cash:b')), (800000, 195000));
    final r = p.amend('e', today, amount: 5000, account: 'debt:v');
    expect((r.cash, r.netWorth.owed), (1000000, 55000));
    expect(r.journal.correctionOf('e')!.arrives, isFalse);
  });

  test('a card payment stays a card payment when corrected', () {
    final p = start()
        .addSchedule(
          Schedule(
            id: 'v',
            name: 'Visa bill',
            flow: Flow.bill,
            amount: 50000,
            first: today,
            pays: 'debt:v',
          ),
        )
        .settle('p', 'v@$today', today, 50000);
    expect(
      () => p.amend('p', today, amount: 20000, account: 'debt:v'),
      refused,
    );
    final q = p.amend('p', today, amount: 20000);
    expect((q.cash, q.netWorth.owed), (980000, 30000));
    expect(q.left(q.occurrence('v@$today')!), 30000);
    expect(q.journal.correctionOf('p')!.moves, isFalse);
  });

  test('a card cannot pay itself, and pay cannot go into a debt', () {
    Schedule due(Flow flow, [String? pays]) => Schedule(
      id: flow.name,
      name: 'x',
      flow: flow,
      amount: 100,
      first: today,
      pays: pays,
    );
    final p = start()
        .addSchedule(due(Flow.bill, 'debt:v'))
        .addSchedule(due(Flow.income));
    for (final id in ['bill', 'income']) {
      expect(
        () => p.settle('s', '$id@$today', today, 100, account: 'debt:v'),
        refused,
      );
    }
  });

  test('renaming keeps the history', () {
    final p = start().rename('cash:b', 'BPI payroll', digits: '1234');
    expect(p.account('cash:b')!.name, 'BPI payroll');
    expect(p.account('cash:b')!.digits, '1234');
    expect(p.journal.entries.length, start().journal.entries.length);
    expect(() => p.rename('cash:b', ' '), refused);
    // Never a full account number.
    expect(() => p.rename('cash:b', 'BPI', digits: '12345'), refused);
  });
}
