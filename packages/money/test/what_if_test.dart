import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:test/test.dart';

void main() {
  final today = Day.parse('2027-01-02');
  Day d(String s) => Day.parse('2027-$s');

  /// Cash: 15,000. Jan 5: 9,000. Jan 12: 3,800. Jan 15: 18,800. Jan 25: 16,800.
  Plan start() => Plan(
    opening: 1500000,
    buffer: 100000,
    schedules: [
      Schedule(
        id: 'pay',
        name: 'Pay',
        flow: Flow.income,
        amount: 1500000,
        first: d('01-15'),
        repeat: Repeat.monthly([15]),
      ),
      Schedule(
        id: 'rent',
        name: 'Rent',
        flow: Flow.bill,
        amount: 600000,
        first: d('01-05'),
      ),
      Schedule(
        id: 'food',
        name: 'Food',
        flow: Flow.bill,
        amount: 520000,
        first: d('01-12'),
      ),
    ],
  ).addLoan('tv', 'TV', today, first: d('01-25'), amount: 200000, times: 1);
  Forecast ask(WhatIf w) => tryOut(start(), today, d('01-31'), w).forecast!;

  test('nothing changed is the usual forecast', () {
    final f = ask(const WhatIf());
    expect((f.lowest, f.closing), (380000, 1680000));
  });

  test('less pay is rounded down, and higher bills up', () {
    expect(ask(const WhatIf(lessPay: 10)).closing, 1530000);
    // Installments are fixed by contract, so only 11,200 grows.
    expect(ask(const WhatIf(moreBills: 10)).lowest, 268000);
    expect(share(101, 10), 90);
    expect(raised(101, 10), 112);
  });

  test('late pay moves only the next one', () {
    final f = ask(const WhatIf(payLate: 7));
    expect(f.cashOn(d('01-21')), 380000);
    expect(f.cashOn(d('01-22')), 1880000);
    final long = tryOut(
      start(),
      today,
      d('02-28'),
      const WhatIf(payLate: 7),
    ).forecast!;
    expect(long.cashOn(d('02-15')), 3180000);
  });

  test('late pay past the last day is not counted', () {
    expect(ask(const WhatIf(payLate: 30)).closing, 180000);
  });

  test('everything at once', () {
    final f = ask(
      const WhatIf(lessPay: 50, payLate: 7, moreBills: 10, emergency: 200000),
    );
    // 15,000 - 2,000 - 6,600 - 5,720 = 680, then 7,500 in and 2,000 out.
    expect((f.lowest, f.closing), (68000, 618000));
    expect(f.dips.single.bufferGap, 32000);
  });

  test('missing data is named', () {
    final t = tryOut(Plan(opening: 1), today, today, const WhatIf());
    expect(t.forecast, isNull);
    expect(t.missing, isNotEmpty);
  });

  test('ways back to safe, and what each one leaves', () {
    const w = WhatIf(emergency: 400000);
    final f = ask(w);
    // Lowest is -200 on Jan 12, so 1,200 is needed.
    expect((f.lowest, f.dips.single.bufferGap), (-20000, 120000));
    final all = fixes(start(), f);
    expect(
      [for (final x in all) (x.due.name, x.to, x.gapLeft)],
      [('Rent', d('01-16'), 0), ('Food', d('01-16'), 0)],
    );
    expect(fixes(start(), ask(const WhatIf())), isEmpty);
  });

  test('a move that only helps a little says what is left', () {
    final f = ask(const WhatIf(emergency: 1000000));
    // -6,200 on Jan 12. Moving rent leaves -200.
    expect([for (final x in fixes(start(), f)) x.gapLeft], [120000, 200000]);
  });

  test('no pay after the gap means nothing to move to', () {
    final f = ask(const WhatIf(emergency: 400000, payLate: 30));
    expect(fixes(start(), f), isEmpty);
  });
}
