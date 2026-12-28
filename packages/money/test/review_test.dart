import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:test/test.dart';

Day d(String s) => Day.parse(s);
Schedule item(
  String id,
  Flow flow,
  int amount,
  String first, [
  Repeat repeat = Repeat.once,
]) => Schedule(
  id: id,
  name: id,
  flow: flow,
  amount: amount,
  first: d(first),
  repeat: repeat,
);

/// Problems found in the independent review of Phases 0 and 1.
void main() {
  group('pay received early in part', () {
    final today = d('2027-01-02');
    final p = Plan(
      opening: 100000,
      buffer: 10000,
      schedules: [
        item('pay', Flow.income, 200000, '2027-01-05', Repeat.weekly),
        item('bill', Flow.bill, 180000, '2027-01-10'),
      ],
    ).settle('e', 'pay@2027-01-05', today, 50000);

    test('the rest is not counted by a forecast', () {
      final f = forecast(p, today, d('2027-01-11'))!;
      expect(f.lowest, -30000);
      expect(f.lowestDay, d('2027-01-10'));
      expect([for (final o in f.missedPay) o.id], ['pay@2027-01-05']);
    });
    test('a purchase check does not lean on it', () {
      final c = checkPurchase(p, today, Purchase(day: today, price: 10000));
      expect(c.after!.dips.first.bufferGap, 50000);
      expect(c.after!.dips.first.cashShort, 40000);
    });
    test('Safe to spend looks to the next pay', () {
      final a = availableUntilPayday(p, today);
      expect(a.payday, d('2027-01-12'));
      expect(a.cashShort, 30000);
    });
  });

  group('payday with pay not recorded yet', () {
    final today = d('2027-01-15');
    Plan plan({List<Schedule> more = const [], Day? until}) => Plan(
      opening: 50000,
      buffer: 10000,
      schedules: [
        Schedule(
          id: 'pay',
          name: 'pay',
          flow: Flow.income,
          amount: 100000,
          first: today,
          repeat: Repeat.monthly([15, 30]),
          until: until,
        ),
        item('rent', Flow.bill, 30000, '2027-01-20'),
        ...more,
      ],
    );

    test('bills until the next payday count, the pay does not', () {
      final a = availableUntilPayday(plan(), today);
      expect(a.payday, d('2027-01-30'));
      expect(a.amount, 10000);
      expect([for (final o in a.window!.missedPay) o.id], ['pay@2027-01-15']);
    });
    test('bills due on the next payday count before that pay', () {
      final bill = item('card', Flow.bill, 4000, '2027-01-30');
      expect(availableUntilPayday(plan(more: [bill]), today).amount, 6000);
    });
    test('recording the pay adds exactly that pay', () {
      final p = plan().settle('e', 'pay@2027-01-15', today, 100000);
      expect(availableUntilPayday(p, today).amount, 110000);
    });
    test('two pays on one day count only once each is recorded', () {
      final other = item(
        'side',
        Flow.income,
        50000,
        '2027-01-15',
        Repeat.monthly([15]),
      );
      var p = plan(more: [other]);
      expect(availableUntilPayday(p, today).amount, 10000);
      p = p.settle('e', 'side@2027-01-15', today, 50000);
      expect(availableUntilPayday(p, today).amount, 60000);
      expect(availableUntilPayday(p, today).payday, d('2027-01-30'));
    });
    test('without a later payday, the missing date is named', () {
      final a = availableUntilPayday(plan(until: today), today);
      expect(a.amount, isNull);
      expect(a.missing, ['next payday']);
    });
    test('the day before payday is unchanged', () {
      final a = availableUntilPayday(plan(), d('2027-01-14'));
      expect(a.payday, today);
      expect(a.amount, 40000);
    });
  });
}
