import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:test/test.dart';

void main() {
  final today = Day.parse('2027-01-02');
  Plan start() => Plan(
    opening: 1000000,
    buffer: 0,
    schedules: [
      Schedule(
        id: 'rent',
        name: 'Rent',
        flow: Flow.bill,
        amount: 600000,
        first: today + 3,
      ),
    ],
  ).spend('a', today, 'Lunhc', 35000);

  test('the new entry is linked to the one it corrects', () {
    final p = start().amend(
      'a',
      today,
      title: 'Lunch',
      amount: 30000,
      day: today + -1,
    );
    final [old, undo, fixed] = p.journal.entries;
    expect((old.title, old.cash), ('Lunhc', -35000));
    expect((undo.reverses, undo.day), ('a', today));
    expect((fixed.corrects, fixed.title), ('a', 'Lunch'));
    expect((fixed.day, fixed.cash), (today + -1, -30000));
    expect(p.journal.active.single.id, fixed.id);
    expect(p.journal.correctionOf('a')!.id, fixed.id);
    expect(p.journal.correctionOf(fixed.id), isNull);
  });

  test('what cannot be corrected is refused, and nothing changes', () {
    final p = start();
    void refuse(Plan p, String id, {int amount = 100, String? title, Day? on}) {
      expect(
        () => p.amend(id, today, amount: amount, title: title, day: on),
        throwsA(isA<ArgumentError>()),
        reason: id,
      );
    }

    refuse(p, 'missing');
    refuse(p, 'a', amount: 0);
    refuse(p, 'a', amount: -5);
    refuse(p, 'a', title: '  ');
    refuse(p, 'a', on: today + 1);
    // The same values are not a correction.
    refuse(p, 'a', amount: 35000);
    final undone = p.reverse('a', today);
    refuse(undone, 'a');
    refuse(undone, 'reverse:a');
    refuse(p.correctCash('c', today, 5), 'c');
    expect(p.journal.entries.length, 1);
  });

  test('a second, different correction of the same entry is refused', () {
    final p = start().amend('a', today, amount: 100);
    expect(
      () => p.amend('a', today, amount: 200),
      throwsA(isA<EntryConflict>()),
    );
  });

  test('a payment keeps its bill, name and direction', () {
    final p = start().settle('p', 'rent@2027-01-05', today, 100000);
    expect(p.amendLimit('p'), 600000);
    expect(p.amendLimit('a'), isNull);
    final fixed = p.amend('p', today, amount: 600000).journal.entries.last;
    expect((fixed.settles, fixed.title), ('rent@2027-01-05', 'Rent'));
    for (final wrong in [
      () => p.amend('p', today, amount: 600001),
      () => p.amend('p', today, amount: 5, title: 'Other'),
      () => p.amend('p', today, amount: 5, income: true),
    ]) {
      expect(wrong, throwsA(isA<ArgumentError>()));
    }
  });

  test('a payment of a removed bill can only be lowered', () {
    final p = start()
        .settle('p', 'rent@2027-01-05', today, 100000)
        .endSchedule('rent', today);
    expect(p.amendLimit('p'), 100000);
    expect(p.amend('p', today, amount: 50000).cash, 1000000 - 35000 - 50000);
  });

  test('a link to an entry that still counts is damaged history', () {
    final j = start().journal;
    Entry fix(String of) => Entry(
      id: 'fix:$of',
      day: today,
      title: 'x',
      lines: const [
        (account: 'cash', amount: -1),
        (account: 'expense', amount: 1),
      ],
    );
    expect(() => j.post(fix('a')), throwsArgumentError);
    expect(() => j.post(fix('missing')), throwsArgumentError);
  });
}
