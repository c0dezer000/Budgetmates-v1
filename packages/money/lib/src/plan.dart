import 'account.dart';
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

  /// Every account, with the main cash account first.
  final List<Account> accounts;
  final Map<String, Schedule> _byId;
  final Map<String, int> _settled;

  /// The debts that were paid off early.
  final Set<String> _closed;

  Plan({
    int? opening,
    int? buffer,
    Day? nextPayday,
    Iterable<Schedule> schedules = const [],
    Journal? journal,
    Iterable<Account> accounts = const [],
  }) : this._(
         opening,
         buffer,
         nextPayday,
         List.unmodifiable(schedules),
         journal ?? Journal(),
         List.unmodifiable([
           if (!accounts.any((a) => a.id == Account.main)) Account.first,
           ...accounts,
         ]),
       );

  Plan._(
    this.opening,
    this.buffer,
    this.nextPayday,
    this.schedules,
    this.journal,
    this.accounts,
  ) : _byId = {for (final s in schedules) s.id: s},
      _settled = _settledIn(journal),
      _closed = {for (final e in journal.active) ?e.paysOff} {
    if ((opening ?? 0) < 0 || (buffer ?? 0) < 0) {
      throw ArgumentError('Opening cash and buffer cannot be below 0');
    }
    if (_byId.length != schedules.length) {
      throw ArgumentError('Two schedules use the same ID');
    }
    if (accounts.any((a) => !a.valid) ||
        {for (final a in accounts) a.id}.length != accounts.length) {
      throw ArgumentError('An account is not valid');
    }
  }

  static Map<String, int> _settledIn(Journal journal) {
    final paid = <String, int>{};
    for (final e in journal.active) {
      final id = e.settles;
      if (id != null) paid[id] = (paid[id] ?? 0) + e.amount;
    }
    return paid;
  }

  Plan _with(Journal j) => identical(j, journal)
      ? this
      : Plan._(opening, buffer, nextPayday, schedules, j, accounts);

  /// Changes the buffer and the payday entered without an amount.
  Plan withSettings({required int buffer, required Day? nextPayday}) =>
      Plan._(opening, buffer, nextPayday, schedules, journal, accounts);

  /// Regular pay has its own dates, so it replaces [nextPayday].
  Plan addSchedule(Schedule s) => Plan._(
    opening,
    buffer,
    s.flow == Flow.income && s.reliable && !s.repeat.isOnce ? null : nextPayday,
    List.unmodifiable([...schedules, s]),
    journal,
    accounts,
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
    accounts,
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

  /// Leaves out this date and the later ones before [until], up to a year.
  /// Dates with something recorded stay.
  Plan pause(String id, Day until) {
    final (schedule, at) = _date(id);
    final from = at.slot.day;
    if (until <= from || until > from.addMonths(12)) {
      throw ArgumentError('Choose a later day, within a year');
    }
    return [
      for (final o in schedule.through(until + -1))
        if (o.day >= from && (_settled[o.id] ?? 0) == 0) o.id,
    ].fold(this, (plan, id) => plan.skip(id));
  }

  /// Brings back every skipped date from [day] on.
  Plan resume(String scheduleId, Day day) =>
      skipped(scheduleId)
          .where((o) => o.day >= day)
          .fold(this, (plan, o) => plan.unskip(o.id));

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
    bool? reliable,
    int? gross,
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
      reliable: reliable ?? old.reliable,
      gross: gross,
      pays: old.pays,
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

  /// Everything that is free to spend. Null when opening cash was never entered.
  int? get cash => opening == null
      ? null
      : journal.entries.fold<int>(opening!, (n, e) => n + e.cash);

  Account? account(String id) => accounts.where((a) => a.id == id).firstOrNull;

  /// What is in an account. Below 0 when it is owed.
  int? balanceOf(String id) {
    final start = id == Account.main ? opening : 0;
    return start == null ? null : start + journal.balance(id);
  }

  /// What is free to spend, set aside and owed, and what is left after debt.
  ({int? liquid, int saved, int owed, int? total}) get netWorth {
    var saved = 0, debt = 0;
    for (final a in accounts) {
      if (a.owed) debt += journal.balance(a.id);
      if (!a.owed && !a.spendable) saved += journal.balance(a.id);
    }
    final free = cash;
    return (
      liquid: free,
      saved: saved,
      owed: -debt,
      total: free == null ? null : free + saved + debt,
    );
  }

  Account _usable(String id) {
    final a = account(id);
    if (a == null || a.archived) throw ArgumentError('No open account $id');
    return a;
  }

  Plan _accounts(Iterable<Account> all) => Plan._(
    opening,
    buffer,
    nextPayday,
    schedules,
    journal,
    List.unmodifiable(all),
  );

  /// Adds an account with what is in it, or with what is owed on it.
  ///
  /// [counted] money is already part of the main cash, so it moves out of
  /// there and the total stays the same.
  Plan addAccount(Account a, Day day, {int balance = 0, bool counted = false}) {
    if (account(a.id) != null) return this;
    if (balance < 0 || a.archived) throw ArgumentError('Check the balance');
    if (counted && (a.owed || balance > (balanceOf(Account.main) ?? 0))) {
      throw ArgumentError('This is more than the cash it is part of');
    }
    final next = _accounts([...accounts, a]);
    if (balance == 0) return next;
    final own = a.owed ? -balance : balance;
    return next._with(
      journal.post(
        Entry(
          id: Entry.opening(a.id),
          day: day,
          title: a.name,
          lines: [
            (account: a.id, amount: own),
            (account: counted ? Account.main : 'equity', amount: -own),
          ],
        ),
      ),
    );
  }

  Plan _swap(Account next) {
    if (!next.valid) throw ArgumentError('Check the account details');
    return _accounts([for (final a in accounts) a.id == next.id ? next : a]);
  }

  /// The history keeps the names it was saved with.
  Plan rename(String id, String name, {String? digits}) =>
      _swap(Account(id, name.trim(), _usable(id).kind, digits: digits));

  /// Why an account cannot be archived. Null when it can.
  String? archiveProblem(String id) => id == Account.main
      ? 'Your main cash account always stays.'
      : balanceOf(id) != 0
      ? 'Its balance must be 0 first.'
      : schedules.any(
          (s) =>
              s.pays == id && s.slots.any((x) => left(s.occurrenceOf(x)) > 0),
        )
      ? 'A bill in Planner still pays it.'
      : null;

  /// Hides an empty account, or brings it back. Its history stays.
  Plan archive(String id, bool archived) {
    final a = account(id);
    if (a == null || (archived && archiveProblem(id) != null)) {
      throw ArgumentError('This account cannot be archived');
    }
    return _swap(a.archive(archived));
  }

  /// Moves money between two accounts. It is not income or spending.
  Plan transfer(String id, Day day, String from, String to, int amount) {
    final a = _usable(from), b = _usable(to);
    if (amount <= 0 || from == to) {
      throw ArgumentError('Choose two accounts and a positive amount');
    }
    final old = journal[id];
    return _with(
      journal.post(
        Entry(
          id: id,
          day: day,
          title: old?.title ?? '${a.name} to ${b.name}',
          lines: [
            (account: from, amount: -amount),
            (account: to, amount: amount),
          ],
        ),
      ),
    );
  }

  Plan spend(
    String id,
    Day day,
    String title,
    int amount, {
    String account = Account.main,
    Category? category,
    String? note,
  }) => _move(id, day, title, amount, account, 'expense', -1, category, note);
  Plan receive(
    String id,
    Day day,
    String title,
    int amount, {
    String account = Account.main,
    Category? category,
    String? note,
  }) {
    if (Account.isDebt(account)) {
      throw ArgumentError('Income cannot go into a debt');
    }
    return _move(id, day, title, amount, account, 'income', 1, category, note);
  }

  Plan _move(
    String id,
    Day day,
    String title,
    int amount,
    String account,
    String to,
    int s,
    Category? category,
    String? note,
  ) {
    if (amount <= 0) throw ArgumentError('The amount must be more than 0');
    if (journal[id] == null) _usable(account);
    return _with(
      journal.post(
        Entry(
          id: id,
          day: day,
          title: title,
          lines: [
            (account: account, amount: s * amount),
            (account: to, amount: -s * amount),
          ],
          category: category,
          note: note,
        ),
      ),
    );
  }

  /// Undoes an entry and keeps both in history.
  ///
  /// An installment purchase is undone as a whole, with the payments and the
  /// running cost it added. A late fee also comes off its payment.
  Plan reverse(String id, Day day) {
    if (journal.isReversed(id)) return this;
    final problem = reverseProblem(id);
    if (problem != null) throw ArgumentError(problem);
    if (purchaseOf(id) case final p?) return _undoPurchase(p, day);
    final undone = _with(journal.reverse(id, day));
    return switch (journal[id]?.feeFor) {
      final due? => undone._withoutFee(due, journal[id]!.amount),
      null => undone,
    };
  }

  /// The purchase or running plan that added its own payments, by any of its
  /// entries.
  String? purchaseOf(String entry) {
    final id = Entry.root(entry), open = Entry.opening('debt:');
    final own = id.startsWith(open)
        ? id.substring(open.length)
        : RegExp(r'^(.+)-(?:now|later)$').firstMatch(id)?[1];
    return own != null &&
            (_byId.containsKey('$own-due') || _byId.containsKey('$own-keep'))
        ? own
        : null;
  }

  /// What the purchase [p] added: payments of its debt, and its running cost.
  bool _isFrom(String p, Schedule? s) =>
      s != null &&
      (s.id == '$p-due' || s.id == '$p-keep' || s.pays == 'debt:$p');

  Iterable<Entry> _entriesOf(String p) => journal.active.where(
    (e) =>
        purchaseOf(e.id) == p ||
        e.on('debt:$p') != 0 ||
        (e.settles != null && _isFrom(p, _locate(e.settles!)?.$1)),
  );

  Plan _undoPurchase(String p, Day day) {
    var j = journal;
    for (final e in _entriesOf(p).toList()) {
      j = j.reverse(e.id, day);
    }
    final next = Plan._(
      opening,
      buffer,
      nextPayday,
      List.unmodifiable([
        for (final s in schedules)
          switch (_isFrom(p, s) ? s.slots.firstOrNull : null) {
            final first? => s.stoppingAt(first.key),
            null => s,
          },
      ]),
      j,
      accounts,
    );
    final debt = account('debt:$p');
    return debt == null || debt.archived
        ? next
        : next._swap(debt.archive(true));
  }

  /// The fee stays on a date that was later given another amount by hand.
  Plan _withoutFee(String due, int fee) {
    final (schedule, key) = _locate(due) ?? (null, '');
    final slot = schedule?.find(key)?.slot;
    if (slot == null) return this;
    final usual = schedule!.changing(key, null).find(key)!.slot.amount;
    return slot.amount - usual < fee
        ? this
        : _change(schedule, slot, slot.amount - fee, slot.day, slot.skipped);
  }

  /// Records an entry that a rule prepared.
  Plan post(Entry e) => _with(journal.post(e));

  /// Whether the entry can be undone now.
  bool canReverse(String id) => reverseProblem(id) == null;

  /// What must be undone before this entry. Null when nothing.
  String? reverseProblem(String id) {
    final e = journal[id], p = purchaseOf(id);
    if (refunded(id) > 0) return 'Reverse its refund first.';
    if (e == null || e.paysOff != null) return null;
    // An early payment depended on everything before it.
    if (e.lines.any((l) => _closed.contains(l.account)) ||
        _closed.contains('debt:$p')) {
      return 'Reverse the early payment first.';
    }
    if (p != null) {
      final all = _entriesOf(p).toList();
      if (all.any((x) => x.settles != null || x.moves)) {
        return 'Reverse the payments recorded for it first.';
      }
      if (all.any((x) => refunded(x.id) > 0)) {
        return 'Reverse its refund first.';
      }
    }
    if (e.feeFor case final due?) {
      final o = occurrence(due);
      if (o != null &&
          settled(o) > _withoutFee(due, e.amount).occurrence(due)!.amount) {
        return 'Reverse the payment that included this fee first.';
      }
    }
    return null;
  }

  /// Whether [amend] can change the entry. A late fee and the amount owed on an
  /// installment purchase have payments of their own that would not follow.
  bool canAmend(String id) {
    final e = journal[id];
    return e != null &&
        e.reverses == null &&
        !e.isCorrection &&
        !e.moves &&
        e.paysOff == null &&
        e.refunds == null &&
        e.feeFor == null &&
        !(Account.isDebt(e.account) && purchaseOf(id) != null) &&
        reverseProblem(id) == null;
  }

  /// What already came back from this spending.
  int refunded(String id) => journal.active
      .where((e) => e.refunds == id)
      .fold(0, (n, e) => n + e.amount);

  /// What can still come back. 0 when it is not spending that counts.
  int refundable(String id) {
    final e = journal[id];
    return e == null ||
            e.arrives ||
            e.reverses != null ||
            journal.isReversed(id) ||
            e.feeFor != null ||
            e.lines.last.account != 'expense'
        ? 0
        : e.amount - refunded(id);
  }

  /// Records money that came back, in full or in part. It lowers what was
  /// spent, so it is not income. A refunded bill stays paid.
  Plan refund(
    String id,
    String spending,
    Day day,
    int amount, {
    String? account,
    String? note,
  }) {
    final e = journal[spending];
    if (e == null) throw ArgumentError('There is no entry $spending');
    final into = account ?? e.account;
    if (journal[id] == null) {
      if (amount <= 0 || amount > refundable(spending) || day < e.day) {
        throw ArgumentError('Enter up to what was spent, on a later day');
      }
      _usable(into);
    }
    return _with(
      journal.post(
        Entry(
          id: id,
          day: day,
          title: e.title,
          refunds: spending,
          category: e.category,
          note: note,
          lines: [
            (account: into, amount: amount),
            (account: 'expense', amount: -amount),
          ],
        ),
      ),
    );
  }

  /// The most a payment can be corrected to: its bill or pay, without this
  /// entry. Null when the entry is not a payment.
  int? amendLimit(String id) {
    final e = journal[id], due = e?.settles;
    if (e == null || due == null) return null;
    final o = occurrence(due);
    return e.amount + (o == null ? 0 : left(o));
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
    String? account,
    ({Category? category, String? note})? details,
  }) {
    final e = journal[id];
    if (e == null || !canAmend(id)) {
      throw ArgumentError('This entry cannot be corrected: $id');
    }
    final name = (title ?? e.title).trim(), on = day ?? e.day;
    final arrives = income ?? e.arrives, own = account ?? e.account;
    final paysFor = e.settles;
    var (:category, :note) = details ?? (category: e.category, note: e.note);
    if (!Category.of(income: arrives).contains(category)) category = null;
    if (amount <= 0 || name.isEmpty || on > today) {
      throw ArgumentError('Enter a name, a positive amount and a past date');
    }
    if (paysFor != null && (name != e.title || arrives != e.arrives)) {
      throw ArgumentError('A payment keeps its name and direction');
    }
    final cash = arrives ? amount : -amount;
    final other = paysFor != null
        ? e.lines.last.account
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
      lines: [(account: own, amount: cash), (account: other, amount: -cash)],
    );
    // A repeated save is recognised, and a different one is refused.
    if (journal.correctionOf(id) != null) return _with(journal.post(fixed));
    if (journal.isReversed(id)) {
      throw ArgumentError('This entry was already undone: $id');
    }
    if (own != e.account) _usable(own);
    if (own == other || (arrives && Account.isDebt(own))) {
      throw ArgumentError('Choose another account');
    }
    if (cash == e.lines.first.amount &&
        own == e.account &&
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

  /// Sets the main cash to what the person really has.
  Plan correctCash(String id, Day day, int actual) =>
      correctBalance(id, day, Account.main, actual);

  /// Sets an account to what is really in it, or really owed on it, and
  /// records the difference.
  Plan correctBalance(String id, Day day, String account, int real) {
    final now = balanceOf(account), a = _usable(account);
    final actual = a.owed ? -real : real;
    if (now == null) throw StateError('Opening cash was never entered');
    if (a.owed && real < 0) throw ArgumentError('Enter what is owed');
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
          title: '${a.name} correction',
          lines: [
            (account: account, amount: actual - now),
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
    if (_closed.contains(o.schedule.pays)) return 0;
    final rest = o.amount - settled(o);
    return rest < 0 ? 0 : rest;
  }

  /// Records a full or partial payment of a bill, or receipt of pay.
  Plan settle(
    String entryId,
    String occurrenceId,
    Day day,
    int amount, {
    String account = Account.main,
  }) {
    final o = occurrence(occurrenceId);
    if (o == null) throw ArgumentError('Nothing is due as $occurrenceId');
    final entry = Entry(
      id: entryId,
      day: day,
      title: o.schedule.name,
      settles: occurrenceId,
      lines: [
        (account: account, amount: o.schedule.flow.signed(amount)),
        (
          account: o.schedule.pays ?? o.schedule.flow.account,
          amount: -o.schedule.flow.signed(amount),
        ),
      ],
    );
    if (journal[entryId] == null) {
      if (amount <= 0 || amount > left(o)) {
        throw ArgumentError(
          'Enter an amount from 1 centavo up to what is left',
        );
      }
      _usable(account);
      final arrives = o.schedule.flow == Flow.income;
      if (account == o.schedule.pays || (arrives && Account.isDebt(account))) {
        throw ArgumentError('Choose another account');
      }
    }
    return _with(journal.post(entry));
  }
}
