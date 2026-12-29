import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:test/test.dart';

void main() {
  final today = Day.parse('2027-01-02'), past = Day.parse('2026-12-30');
  Matcher refused = throwsA(isA<ArgumentError>());
  Plan spent({Category? category, String? note}) => Plan(
    opening: 100000,
    buffer: 0,
  ).spend('e', past, 'Lunch', 5000, category: category, note: note);

  test('details never change the money', () {
    final plain = spent(), full = spent(category: Category.food, note: 'Team');
    expect(full.cash, plain.cash);
    final e = full.journal['e']!;
    expect((e.category, e.note, e.day), (Category.food, 'Team', past));
    expect(plain.journal['e']!.sameAs(e), isFalse);
  });

  test('an empty note is no note, and a long one is refused', () {
    expect(spent(note: '  ').journal['e']!.note, isNull);
    expect(spent(note: ' a ').journal['e']!.note, 'a');
    expect(() => spent(note: 'x' * 201), refused);
  });

  test('the same save twice is one entry, a different note is not', () {
    final p = spent(note: 'a');
    final again = p.spend('e', past, 'Lunch', 5000, note: 'a');
    expect(identical(again, p), isTrue);
    expect(
      () => p.spend('e', past, 'Lunch', 5000, note: 'b'),
      throwsA(isA<EntryConflict>()),
    );
  });

  test('a correction keeps details, changes them or clears them', () {
    final p = spent(category: Category.food, note: 'Team');
    Entry fix(Plan p) => p.journal.correctionOf('e')!;
    final more = fix(p.amend('e', today, amount: 6000));
    expect((more.category, more.note), (Category.food, 'Team'));
    final only = p.amend(
      'e',
      today,
      amount: 5000,
      details: (category: Category.family, note: null),
    );
    expect((fix(only).category, fix(only).note), (Category.family, null));
    expect(only.cash, p.cash);
    expect(
      () => p.amend(
        'e',
        today,
        amount: 5000,
        details: (category: Category.food, note: 'Team'),
      ),
      refused,
    );
  });

  test('income and spending have their own categories', () {
    expect(Category.of(income: true), contains(Category.sideWork));
    expect(Category.of(income: true), isNot(contains(Category.food)));
    expect(Category.of(income: false), isNot(contains(Category.sideWork)));
    for (final income in [true, false]) {
      expect(Category.of(income: income), contains(Category.other));
    }
    final p = spent(category: Category.food);
    // Money in cannot stay in a spending category.
    final e = p.amend('e', today, amount: 5000, income: true);
    expect(e.journal.correctionOf('e')!.category, isNull);
  });
}
