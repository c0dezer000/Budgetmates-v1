import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:test/test.dart';

Day d(String s) => Day.parse(s);

void main() {
  List<String> dates(Map<int, int> pay, String today, int count) {
    final all = [
      for (final s in monthlyPay(d(today), 'p', 'Salary', pay))
        for (final o in s.through(d(today).addMonths(12))) (o.day, o.amount),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final (day, n) in all.take(count)) '$day $n'];
  }

  test('15 and 30, with February on its last day', () {
    expect(dates({15: 100, 30: 100}, '2027-01-02', 5), [
      '2027-01-15 100',
      '2027-01-30 100',
      '2027-02-15 100',
      '2027-02-28 100',
      '2027-03-15 100',
    ]);
  });
  test('a different amount for each payday', () {
    expect(dates({15: 100, 30: 70}, '2027-01-20', 4), [
      '2027-01-30 70',
      '2027-02-15 100',
      '2027-02-28 70',
      '2027-03-15 100',
    ]);
    final two = monthlyPay(d('2027-01-20'), 'p', 'Salary', {15: 100, 30: 70});
    expect([for (final s in two) s.name], ['Salary (15th)', 'Salary (30th)']);
    expect({for (final s in two) s.id}.length, 2);
  });
  test('the same amount stays one schedule', () {
    final one = monthlyPay(d('2027-01-20'), 'p', 'Salary', {15: 100, 30: 100});
    expect(one.single.name, 'Salary');
  });
  test('a payday today is already in the cash, so the next one starts', () {
    expect(dates({15: 100, 30: 100}, '2027-01-15', 1), ['2027-01-30 100']);
    expect(dates({30: 100}, '2027-02-28', 1), ['2027-03-30 100']);
    expect(dates({31: 100}, '2027-12-31', 1), ['2028-01-31 100']);
  });
  test('impossible days are refused', () {
    for (final day in [0, 32]) {
      expect(() => dates({day: 1}, '2027-01-02', 1), throwsArgumentError);
    }
  });
}
