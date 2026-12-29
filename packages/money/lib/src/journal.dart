import 'account.dart';
import 'day.dart';

/// One side of an entry. The lines of an entry always add up to zero.
typedef Line = ({String account, int amount});

/// A different entry already uses this ID.
class EntryConflict implements Exception {
  final String id;
  const EntryConflict(this.id);
  @override
  String toString() => 'A different entry already uses the ID $id';
}

/// What an entry was for.
enum Category {
  food('Food'),
  home('Home'),
  bills('Bills'),
  transport('Transport'),
  health('Health'),
  family('Family'),
  school('School'),
  shopping('Shopping'),
  personal('Personal'),
  fun('Fun'),
  giving('Giving'),
  salary('Salary', income: true),
  sideWork('Side work', income: true),
  gift('Gift', income: true),
  other('Other');

  final String label;
  final bool income;
  const Category(this.label, {this.income = false});

  static List<Category> of({required bool income}) => [
    for (final c in values)
      if (c == other || c.income == income) c,
  ];
}

/// A saved movement. Entries are never edited or removed.
final class Entry {
  final String id;
  final Day day;
  final String title;
  final List<Line> lines;

  /// The scheduled bill or pay this entry settles, in full or in part.
  final String? settles;

  /// The entry this one undoes.
  final String? reverses;

  /// The spending this money came back from.
  final String? refunds;
  final Category? category;
  final String? note;

  Entry({
    required this.id,
    required this.day,
    required this.title,
    required List<Line> lines,
    this.settles,
    this.reverses,
    this.refunds,
    this.category,
    String? note,
  }) : lines = List.unmodifiable(lines),
       note = _clean(note) {
    if ((this.note?.length ?? 0) > longestNote) {
      throw ArgumentError('The note is too long');
    }
    if (id.isEmpty) throw ArgumentError('An entry needs an ID');
    if (lines.length < 2 || lines.any((l) => l.amount == 0)) {
      throw ArgumentError('An entry needs two or more amounts that are not 0');
    }
    if (lines.fold<int>(0, (n, l) => n + l.amount) != 0) {
      throw ArgumentError('The lines of an entry must add up to 0');
    }
  }

  static const _open = 'open:';

  /// The ID of the entry that opens an account.
  static String opening(String account) => '$_open$account';
  bool get isOpening => id.startsWith(_open);

  static const _off = 'payoff:';

  /// The ID of the entry that pays off all of [debt].
  static String payingOff(String debt, String id) => '$_off$debt:$id';

  /// The debt this entry paid off early.
  String? get paysOff => id.startsWith(_off) && reverses == null
      ? id.substring(_off.length, id.lastIndexOf(':'))
      : null;

  static const _late = 'fee:';

  /// The ID of a late fee on the payment [due]. Undoing the fee also takes it
  /// off that payment.
  static String feeOn(String due, String id) => '$_late$due:$id';

  /// The payment this late fee was added to.
  String? get feeFor => id.startsWith(_late) && reverses == null
      ? id.substring(_late.length, id.lastIndexOf(':'))
      : null;

  static const longestNote = 200;
  static String? _clean(String? s) =>
      s == null || s.trim().isEmpty ? null : s.trim();

  static const _fix = 'fix:';

  /// The ID of the entry that corrects [id]. An entry is corrected only once,
  /// so a repeated save is recognised.
  static String correcting(String id) => '$_fix$id';

  /// The entry this one replaces with the right details.
  String? get corrects =>
      id.startsWith(_fix) ? id.substring(_fix.length) : null;

  /// The first entry that [id] corrects, through every correction.
  static String root(String id) {
    while (id.startsWith(_fix)) {
      id = id.substring(_fix.length);
    }
    return id;
  }

  int on(String account) =>
      lines.where((l) => l.account == account).fold(0, (n, l) => n + l.amount);

  /// The change in money that is free to spend.
  int get cash => lines
      .where((l) => Account.isCash(l.account))
      .fold(0, (n, l) => n + l.amount);

  /// The account of the person that this entry is about. It always comes first.
  String get account => lines.first.account;

  /// How much it was about, without a direction.
  int get amount => lines.first.amount.abs();

  /// Whether money came in to [account].
  bool get arrives => lines.first.amount > 0;

  /// Only moves money between accounts of the person.
  bool get moves =>
      settles == null &&
      paysOff == null &&
      !isOpening &&
      lines.every((l) => Account.isOwn(l.account));

  /// Sets cash right without being income or spending.
  bool get isCorrection =>
      (isOpening || on('equity') != 0) && reverses == null && paysOff == null;

  bool sameAs(Entry o) =>
      o.id == id &&
      o.day == day &&
      o.title == title &&
      o.settles == settles &&
      o.reverses == reverses &&
      o.refunds == refunds &&
      o.category == category &&
      o.note == note &&
      o.lines.length == lines.length &&
      Iterable<int>.generate(lines.length).every((i) => o.lines[i] == lines[i]);
}

/// The permanent history. Every change returns a new journal.
final class Journal {
  final List<Entry> entries;
  final Map<String, Entry> _byId;
  final Set<String> _reversed;

  Journal._(this.entries, this._byId, this._reversed);

  factory Journal([Iterable<Entry> entries = const []]) {
    final all = <Entry>[], byId = <String, Entry>{}, reversed = <String>{};
    for (final e in entries) {
      if (!_isNew(e, byId, reversed)) continue;
      all.add(e);
      byId[e.id] = e;
      if (e.reverses case final target?) reversed.add(target);
    }
    return Journal._(List.unmodifiable(all), byId, reversed);
  }

  /// Whether [e] can be added. False when it is already there.
  static bool _isNew(Entry e, Map<String, Entry> byId, Set<String> reversed) {
    final old = byId[e.id];
    if (old != null) {
      if (old.sameAs(e)) return false;
      throw EntryConflict(e.id);
    }
    final target = e.reverses;
    if (target != null) {
      final original = byId[target];
      if (original == null ||
          original.reverses != null ||
          reversed.contains(target) ||
          !_mirrors(original, e)) {
        throw ArgumentError('This entry cannot undo $target');
      }
    }
    final wrong = e.corrects;
    if (wrong != null && !reversed.contains(wrong)) {
      throw ArgumentError('This entry cannot correct $wrong');
    }
    return true;
  }

  Entry? operator [](String id) => _byId[id];
  bool isReversed(String id) => _reversed.contains(id);

  /// The entry that replaced [id], if it was corrected.
  Entry? correctionOf(String id) => _byId[Entry.correcting(id)];

  /// Entries that still count: not undone, and not an undo.
  Iterable<Entry> get active =>
      entries.where((e) => e.reverses == null && !isReversed(e.id));

  int balance(String account) => entries.fold(0, (n, e) => n + e.on(account));

  /// Saving the same entry twice changes nothing.
  Journal post(Entry e) {
    if (!_isNew(e, _byId, _reversed)) return this;
    final target = e.reverses;
    return Journal._(List.unmodifiable([...entries, e]), {
      ..._byId,
      e.id: e,
    }, target == null ? _reversed : {..._reversed, target});
  }

  /// Adds a linked opposite entry. Undoing twice changes nothing.
  Journal reverse(String id, Day day) {
    final e = _byId[id];
    if (e == null || e.reverses != null) {
      throw ArgumentError('There is no entry to undo with the ID $id');
    }
    if (isReversed(id)) return this;
    return post(
      Entry(
        id: 'reverse:$id',
        day: day,
        title: e.title,
        lines: [
          for (final l in e.lines) (account: l.account, amount: -l.amount),
        ],
        settles: e.settles,
        reverses: id,
      ),
    );
  }

  static bool _mirrors(Entry a, Entry b) =>
      a.settles == b.settles &&
      a.lines.length == b.lines.length &&
      Iterable<int>.generate(a.lines.length).every(
        (i) =>
            a.lines[i].account == b.lines[i].account &&
            a.lines[i].amount == -b.lines[i].amount,
      );
}
