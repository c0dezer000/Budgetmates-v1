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
    final s = _byId[id];
    if (s == null) throw ArgumentError('No schedule $id');
    return _replace(s.endingOn(last));
  }

  Plan _replace(Schedule changed, [Schedule? added]) => Plan._(
    opening,
    buffer,
    nextPayday,
    List.unmodifiable([
      for (final s in schedules) s.id == changed.id ? changed : s,
      ?added,
    ]),
    journal,
  );

  (Schedule, String)? _locate(String id) {
    final at = id.lastIndexOf('@');
    final schedule = at < 0 ? null : _byId[id.substring(0, at)];
    return schedule == null ? null : (schedule, id.substring(at + 1));
  }

  /// The schedule and date of [id]. Throws when it is not there, or when it is
  /// not as [skipped] as expected.
  (Schedule, ({Slot? before, Slot slot, Slot? after})) _date(
    String id, {
    bool skipped = false,
  }) {
    final (schedule, key) = _locate(id) ?? (null, '');
    final found = schedule?.find(key);
    if (found == null || found.slot.skipped != skipped) {
      throw ArgumentError('Nothing to change as $id');
    }
    return (schedule!, found);
  }

  /// Stops at this date. It and every later one are no longer expected.
  Plan stopAt(String id) {
    final (schedule, at) = _date(id);
    return _replace(schedule.stoppingAt(at.slot.key));
  }

  /// The days this date can move to: from the date before it to the one after.
  (Day?, Day?) dateRange(String id) {
    final (_, at) = _date(id);
    return (at.before?.day, at.after?.day);
  }

  /// Changes the amount or the day of one date. Other dates stay.
  Plan changeDate(String id, {int? amount, Day? day}) {
    final (schedule, at) = _date(id);
    final (from, to) = (at.before?.day, at.after?.day);
    final sum = amount ?? at.slot.amount, on = day ?? at.slot.day;
    if (sum <= 0 || sum < (_settled[id] ?? 0)) {
      throw ArgumentError('This is less than what was already recorded');
    }
    if ((from != null && on < from) || (to != null && on > to)) {
      throw ArgumentError('This day passes another date of the same schedule');
    }
    return _change(schedule, at.slot, sum, on, false);
  }

  /// Leaves out one date. The others stay.
  Plan skip(String id) {
    final (schedule, at) = _date(id);
    if ((_settled[id] ?? 0) > 0) {
      throw ArgumentError('Something was already recorded for this date');
    }
    return _change(schedule, at.slot, at.slot.amount, at.slot.day, true);
  }

  /// Brings back a skipped date.
  Plan unskip(String id) {
    final (schedule, at) = _date(id, skipped: true);
    return _change(schedule, at.slot, at.slot.amount, at.slot.day, false);
  }

  Plan _change(Schedule s, Slot at, int amount, Day day, bool skipped) {
    final usual = s.changing(at.key, null).find(at.key)!.slot;
    final Change change = (
      amount: amount == usual.amount ? null : amount,
      day: day == usual.day ? null : day,
      skipped: skipped,
    );
    const same = (amount: null, day: null, skipped: false);
    return _replace(s.changing(at.key, change == same ? null : change));
  }

  /// The skipped dates of a schedule, in date order.
  List<Occurrence> skipped(String scheduleId) {
    final s = _byId[scheduleId]!;
    return [
      for (final c in s.changes.entries)
        if (c.value.skipped)
          if (s.find(c.key) case final at?) s.occurrenceOf(at.slot),
    ]..sort((a, b) => a.day.compareTo(b.day));
  }

  /// Whether this date and all later ones can change together. Not when any of
  /// them has a payment, because payments keep their bill.
  bool canChangeFrom(String id) {
    final (schedule, at) = _date(id);
    // Two dates can share a short month's last day. They cannot be split.
    if (at.before?.usual == at.slot.usual) return false;
    return !_settled.keys.any((paid) {
      final (s, key) = _locate(paid) ?? (null, '');
      return s?.id == schedule.id &&
          (s!.find(key)?.slot.index ?? -1) >= at.slot.index;
    });
  }

  /// How many dates are left from this one on. Null when there is no limit.
  int? timesFrom(String id) {
    final (schedule, at) = _date(id);
    final all = schedule.times;
    return all == null ? null : all - at.slot.index;
  }

  /// Changes this date and every later one. The schedule stops here, and
  /// [newId] goes on from [day]. Earlier dates and their payments stay.
  ///
  /// When only the name or amount changes, later dates that were moved,
  /// skipped or given their own amount keep that.
  Plan changeFrom(
    String id,
    String newId, {
    required String name,
    required int amount,
    required Day day,
    required Repeat repeat,
    int? times,
  }) {
    if (_byId.containsKey(newId)) return this;
    final (old, at) = _date(id);
    if (!canChangeFrom(id)) {
      throw ArgumentError('A payment was already recorded from here on');
    }
    final slot = at.slot;
    final sameDates = day == slot.day && repeat.sameAs(old.repeat);
    final next = Schedule(
      id: newId,
      name: name,
      flow: old.flow,
      amount: amount,
      first: sameDates ? slot.usual : day,
      repeat: repeat,
      times: times,
      until: old.until,
      stop: sameDates ? old.stop : null,
      finalAmount: times != null && times == timesFrom(id)
          ? old.finalAmount
          : null,
      reliable: old.reliable,
      changes: {
        if (sameDates)
          for (final c in old.changes.entries)
            if ((old.find(c.key)?.slot.index ?? -1) > slot.index)
              c.key: c.value,
        if (sameDates && slot.day != slot.usual)
          slot.key: (amount: null, day: slot.day, skipped: false),
      },
    );
    if (next.slots.firstOrNull?.day != day) {
      throw ArgumentError('It does not repeat on its first day');
    }
    return _replace(old.stoppingAt(slot.key), next);
  }

  /// Null when opening cash was never entered.
  int? get cash => opening == null ? null : opening! + journal.balance('cash');

  Plan spend(
    String id,
    Day day,
    String title,
    int amount, {
    Category? category,
    String? note,
  }) => _move(id, day, title, amount, 'expense', -1, category, note);
  Plan receive(
    String id,
    Day day,
    String title,
    int amount, {
    Category? category,
    String? note,
  }) => _move(id, day, title, amount, 'income', 1, category, note);

  Plan _move(
    String id,
    Day day,
    String title,
    int amount,
    String to,
    int s,
    Category? category,
    String? note,
  ) {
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
          category: category,
          note: note,
        ),
      ),
    );
  }

  /// Undoes an entry and keeps both in history.
  Plan reverse(String id, Day day) => _with(journal.reverse(id, day));

  /// The most a payment can be corrected to: its bill or pay, without this
  /// entry. Null when the entry is not a payment.
  int? amendLimit(String id) {
    final e = journal[id], due = e?.settles;
    if (e == null || due == null) return null;
    final o = occurrence(due);
    return e.cash.abs() + (o == null ? 0 : left(o));
  }

  /// Corrects an entry: undoes it on [today] and adds the right one, linked to
  /// it. History only grows. A payment keeps its bill and its name. Without
  /// [details], the category and note stay.
  Plan amend(
    String id,
    Day today, {
    required int amount,
    String? title,
    Day? day,
    bool? income,
    ({Category? category, String? note})? details,
  }) {
    final e = journal[id];
    if (e == null || e.reverses != null || e.isCorrection) {
      throw ArgumentError('This entry cannot be corrected: $id');
    }
    final name = (title ?? e.title).trim(), on = day ?? e.day;
    final arrives = income ?? e.cash > 0;
    final paysFor = e.settles;
    var (:category, :note) = details ?? (category: e.category, note: e.note);
    if (!Category.of(income: arrives).contains(category)) category = null;
    if (amount <= 0 || name.isEmpty || on > today) {
      throw ArgumentError('Enter a name, a positive amount and a past date');
    }
    if (paysFor != null && (name != e.title || arrives != e.cash > 0)) {
      throw ArgumentError('A payment keeps its name and direction');
    }
    final cash = arrives ? amount : -amount;
    final other = paysFor != null
        ? e.lines.firstWhere((l) => l.account != 'cash').account
        : arrives
        ? 'income'
        : 'expense';
    final fixed = Entry(
      id: Entry.correcting(id),
      day: on,
      title: name,
      settles: paysFor,
      category: category,
      note: note,
      lines: [(account: 'cash', amount: cash), (account: other, amount: -cash)],
    );
    // A repeated save is recognised, and a different one is refused.
    if (journal.correctionOf(id) != null) return _with(journal.post(fixed));
    if (journal.isReversed(id)) {
      throw ArgumentError('This entry was already undone: $id');
    }
    if (cash == e.cash &&
        name == e.title &&
        on == e.day &&
        fixed.category == e.category &&
        fixed.note == e.note) {
      throw ArgumentError('Nothing changes');
    }
    if (paysFor != null && amount > amendLimit(id)!) {
      throw ArgumentError('This is more than what was due');
    }
    return _with(journal.reverse(id, today).post(fixed));
  }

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
    final (schedule, key) = _locate(id) ?? (null, '');
    final slot = schedule?.find(key)?.slot;
    return slot == null || slot.skipped ? null : schedule!.occurrenceOf(slot);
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
