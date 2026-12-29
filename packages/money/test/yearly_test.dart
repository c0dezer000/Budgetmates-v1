import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:test/test.dart';

void main() {
  final today = Day.parse('2027-01-02');
  Matcher refused = throwsA(isA<ArgumentError>());
  Schedule yearly() => Schedule(
    id: 'y',
    name: 'Insurance',
    flow: Flow.bill,
    amount: 100,
    first: today,
    repeat: Repeat.monthly([2], every: 12),
  );
  Plan plan() => Plan(opening: 1000, buffer: 0, schedules: [yearly()]);

  test('only 1, 3 or 12 months, with one day for the longer ones', () {
    expect(() => Repeat.monthly([1], every: 2), refused);
    expect(() => Repeat.monthly([1, 15], every: 12), refused);
    expect(Repeat.monthly([1]).sameAs(Repeat.monthly([1], every: 12)), isFalse);
    final saved = Repeat.saved(null, [2], 12);
    expect(saved.sameAs(yearly().repeat), isTrue);
  });

  test('the next yearly date shows after this one is paid or skipped', () {
    final next = 'y@${today.addMonths(12)}';
    final paid = plan().settle('p', 'y@$today', today, 100);
    expect(nextDue(paid, today).single.id, next);
    expect(nextDue(plan().skip('y@$today'), today).single.id, next);
    // Even after many skipped years, it is never lost.
    var p = plan();
    for (var i = 0; i < 4; i++) {
      p = p.skip('y@${today.addMonths(12 * i)}');
    }
    expect(nextDue(p, today).single.id, 'y@${today.addMonths(48)}');
  });

  test('a pause ends on a later day, within a year, and can be undone', () {
    final p = Plan(
      opening: 1000,
      buffer: 0,
      schedules: [
        Schedule(
          id: 'w',
          name: 'Gym',
          flow: Flow.bill,
          amount: 100,
          first: today,
          repeat: Repeat.weekly,
        ),
      ],
    );
    expect(() => p.pause('w@$today', today), refused);
    expect(() => p.pause('w@$today', today.addMonths(12) + 1), refused);
    final q = p.pause('w@$today', today + 21);
    expect(q.skipped('w'), hasLength(3));
    expect(nextDue(q, today).single.due, today + 21);
    final r = q.resume('w', today + 7);
    expect(r.skipped('w').single.day, today);
    expect(nextDue(r, today).single.due, today + 7);
  });
}
