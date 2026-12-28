import 'day.dart';
import 'journal.dart';
import 'schedule.dart';

/// One person's records. Every change returns a new plan.
final class Plan {
  /// Cash entered at setup. Null means it was never entered.
  final int? opening;

  /// Cash to leave untouched. Null means it was never entered.
  final int? buffer;

  /// A payday entered without an amount. Pay schedules replace it.
  final Day? nextPayday;
  final List<Schedule> schedules;
  final Journal journal;
  final Map<String, Schedule> _byId;
  final Map<String, int> _settled;

  Plan({
    int? opening,
    int? buffer,
    Day? nextPayday,
    Iterable<Schedule> schedules = const [],
    Journal? journal,
  }) : this._(
         opening,
         buffer,
         nextPayday,
         List.unmodifiable(schedules),
         journal ?? Journal(),
       );

  Plan._(
    this.opening,
    this.buffer,
    this.nextPayday,
    this.schedules,
    this.journal,
  ) : _byId = {for (final s in schedules) s.id: s},
      _settled = _settledIn(journal) {
    if ((opening ?? 0) < 0 || (buffer ?? 0) < 0) {
      throw ArgumentError('Opening cash and buffer cannot be below 0');
    }
    if (_byId.length != schedules.length) {
      throw ArgumentError('Two schedules use the same ID');
    }
  }

  static Map<String, int> _settledIn(Journal journal) {
    final paid = <String, int>{};
    for (final e in journal.active) {
      final id = e.settles;
      if (id != null) paid[id] = (paid[id] ?? 0) + e.cash.abs();
    }
    return paid;
  }

  Plan _with(Journal j) => identical(j, journal)
      ? this
      : Plan._(opening, buffer, nextPayday, schedules, j);

  /// Changes the buffer and the payday entered without an amount.
  Plan withSettings({required int buffer, required Day? nextPayday}) =>
      Plan._(opening, buffer, nextPayday, schedules, journal);

  /// Regular pay has its own dates, so it replaces [nextPayday].
  Plan addSchedule(Schedule s) => Plan._(
    opening,
    buffer,
    s.flow == Flow.income && s.reliable && !s.repeat.isOnce ? null : nextPayday,
    List.unmodifiable([...schedules, s]),
    journal,
  );

  /// Stops a schedule after [last]. Its record and payments stay.
  Plan endSchedule(String id, Day last) {
    if (!_byId.containsKey(id)) throw ArgumentError('No schedule $id');
    return Plan._(
      opening,
      buffer,
      nextPayday,
      List.unmodifiable([
        for (final s in schedules) s.id == id ? s.endingOn(last) : s,
      ]),
      journal,
    );
  }

  /// Null when opening cash was never entered.
  int? get cash => opening == null ? null : opening! + journal.balance('cash');

  Plan spend(String id, Day day, String title, int amount) =>
      _move(id, day, title, amount, 'expense', -1);
  Plan receive(String id, Day day, String title, int amount) =>
      _move(id, day, title, amount, 'income', 1);

  Plan _move(String id, Day day, String title, int amount, String to, int s) {
    if (amount <= 0) throw ArgumentError('The amount must be more than 0');
    return _with(
      journal.post(
        Entry(
          id: id,
          day: day,
          title: title,
          lines: [
            (account: 'cash', amount: s * amount),
            (account: to, amount: -s * amount),
          ],
        ),
      ),
    );
  }

  /// Undoes an entry and keeps both in history.
  Plan reverse(String id, Day day) => _with(journal.reverse(id, day));

  /// Sets cash to what the person really has, and records the difference.
  Plan correctCash(String id, Day day, int actual) {
    final now = cash;
    if (now == null) throw StateError('Opening cash was never entered');
    final old = journal[id];
    if (old != null) {
      if (old.on('equity') != 0) return this;
      throw EntryConflict(id);
    }
    if (actual == now) return this;
    return _with(
      journal.post(
        Entry(
          id: id,
          day: day,
          title: 'Cash correction',
          lines: [
            (account: 'cash', amount: actual - now),
            (account: 'equity', amount: now - actual),
          ],
        ),
      ),
    );
  }

  Occurrence? occurrence(String id) {
    final at = id.lastIndexOf('@');
    final schedule = at < 0 ? null : _byId[id.substring(0, at)];
    if (schedule == null) return null;
    final key = id.substring(at + 1);
    // Keys hold the chosen day, which can be later than the real one.
    final parts = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(key);
    if (parts == null) return null;
    final month = int.parse(parts[2]!);
    if (month < 1 || month > 12) return null;
    final end = Day.clamped(int.parse(parts[1]!), month, 31);
    return schedule.through(end).where((o) => o.id == id).firstOrNull;
  }

  /// What was already paid or received for it.
  int settled(Occurrence o) => _settled[o.id] ?? 0;

  /// What is still unpaid, or still to be received.
  int left(Occurrence o) {
    final rest = o.amount - settled(o);
    return rest < 0 ? 0 : rest;
  }

  /// Records a full or partial payment of a bill, or receipt of pay.
  Plan settle(String entryId, String occurrenceId, Day day, int amount) {
    final o = occurrence(occurrenceId);
    if (o == null) throw ArgumentError('Nothing is due as $occurrenceId');
    final entry = Entry(
      id: entryId,
      day: day,
      title: o.schedule.name,
      settles: occurrenceId,
      lines: [
        (account: 'cash', amount: o.schedule.flow.signed(amount)),
        (
          account: o.schedule.flow.account,
          amount: -o.schedule.flow.signed(amount),
        ),
      ],
    );
    if (journal[entryId] == null && (amount <= 0 || amount > left(o))) {
      throw ArgumentError('Enter an amount from 1 centavo up to what is left');
    }
    return _with(journal.post(entry));
  }
}
