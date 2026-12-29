import 'account.dart';
import 'day.dart';

/// What a scheduled amount does. Only income adds cash.
enum Flow {
  income('income'),
  bill('expense'),
  installment('loan'),
  savings('savings');

  /// The account on the other side of the cash movement.
  final String account;
  const Flow(this.account);
  int signed(int amount) => this == income ? amount : -amount;
}

/// How often something repeats.
final class Repeat {
  final int? everyDays;
  final List<int> monthDays;

  /// How many months apart: 1, 3 or 12.
  final int everyMonths;
  const Repeat._(this.everyDays, this.monthDays, [this.everyMonths = 1]);

  /// Rebuilds a saved rule.
  factory Repeat.saved(
    int? everyDays,
    List<int> monthDays, [
    int everyMonths = 1,
  ]) {
    if (monthDays.isNotEmpty && everyDays == null) {
      return Repeat.monthly(monthDays, every: everyMonths);
    }
    return switch (everyDays) {
      null => once,
      7 when monthDays.isEmpty => weekly,
      14 when monthDays.isEmpty => everyTwoWeeks,
      _ => throw FormatException('Unknown repeat rule', everyDays),
    };
  }

  static const once = Repeat._(null, []);
  static const weekly = Repeat._(7, []);
  static const everyTwoWeeks = Repeat._(14, []);

  /// One or more days of the month. Day 31 means the last day of short months.
  /// With [every] 3 or 12, it comes back after that many months.
  factory Repeat.monthly(List<int> days, {int every = 1}) {
    final sorted = {...days}.toList()..sort();
    if (sorted.isEmpty || sorted.first < 1 || sorted.last > 31) {
      throw ArgumentError('Choose days of the month from 1 to 31');
    }
    if (![1, 3, 12].contains(every) || (every > 1 && sorted.length > 1)) {
      throw ArgumentError('Choose one day every 1, 3 or 12 months');
    }
    return Repeat._(null, List.unmodifiable(sorted), every);
  }

  /// Monthly on the day of [first], and on [other] when there are two.
  /// [lastDay] keeps a month end such as Feb 28 at every month end.
  factory Repeat.monthlyFrom(
    Day first, {
    int? other,
    bool lastDay = false,
    int every = 1,
  }) {
    if (lastDay && !first.endsMonth) {
      throw ArgumentError('The first date is not the last day of its month');
    }
    final day = lastDay ? 31 : first.dayOfMonth;
    if (other == day) throw ArgumentError('Choose two different days');
    return Repeat.monthly([day, ?other], every: every);
  }

  /// The first of the chosen month days after [day].
  Day firstAfter(Day day) {
    if (monthDays.isEmpty) throw StateError('This does not repeat monthly');
    for (var i = day.year * 12 + day.month - 1; ; i++) {
      for (final d in monthDays) {
        final next = Day.clamped(i ~/ 12, i % 12 + 1, d);
        if (next > day) return next;
      }
    }
  }

  bool get isOnce => everyDays == null && monthDays.isEmpty;

  bool sameAs(Repeat other) =>
      everyDays == other.everyDays &&
      everyMonths == other.everyMonths &&
      '$monthDays' == '${other.monthDays}';
}

/// One dated amount from a schedule. The ID stays the same forever.
typedef Occurrence = ({String id, Schedule schedule, Day day, int amount});

/// What is different about one date. Null keeps the usual value.
typedef Change = ({int? amount, Day? day, bool skipped});

/// One date of a schedule, also when it is skipped. [index] counts from 0.
typedef Slot = ({
  String key,
  int index,
  Day usual,
  Day day,
  int amount,
  bool skipped,
});

/// A dated income, bill, installment plan or protected transfer.
///
/// [changes] holds what differs on single dates. To change a date and all later
/// ones, stop this schedule there and start a new one. Editing it in place would
/// break links to recorded payments.
final class Schedule {
  final String id;
  final String name;
  final Flow flow;
  final int amount;
  final Day first;
  final Repeat repeat;

  /// The number of occurrences, when it is fixed.
  final int? times;

  /// The last usual day it can occur.
  final Day? until;

  /// The date it stops at, named by its key. That date no longer occurs.
  final String? stop;

  /// Differences by the key of their date.
  final Map<String, Change> changes;

  /// A different last amount. Needs [times].
  final int? finalAmount;

  /// Uncertain income is never counted as cash to come.
  final bool reliable;

  /// The debt account a bill pays down. Null when it is spending.
  final String? pays;

  /// Pay before deductions, for information. [amount] is what arrives.
  final int? gross;

  Schedule({
    required this.id,
    required this.name,
    required this.flow,
    required this.amount,
    required this.first,
    this.repeat = Repeat.once,
    this.times,
    this.until,
    this.stop,
    Map<String, Change> changes = const {},
    this.finalAmount,
    this.reliable = true,
    this.pays,
    this.gross,
  }) : changes = Map.unmodifiable(changes) {
    if (id.isEmpty || id.contains('@')) {
      throw ArgumentError('A schedule needs an ID without @');
    }
    if (amount <= 0 || (finalAmount ?? 1) <= 0) {
      throw ArgumentError('A scheduled amount must be more than 0');
    }
    if (changes.values.any((c) => (c.amount ?? 1) <= 0)) {
      throw ArgumentError('A changed amount must be more than 0');
    }
    if (pays != null && (flow == Flow.income || !Account.isDebt(pays!))) {
      throw ArgumentError('Only a bill can pay down a debt');
    }
    if (gross != null && (flow != Flow.income || gross! < amount)) {
      throw ArgumentError('Gross pay cannot be less than what arrives');
    }
    if ((times ?? 1) < 1) throw ArgumentError('It must occur at least once');
    if (finalAmount != null && times == null) {
      throw ArgumentError('A final amount needs a fixed number of payments');
    }
  }

  /// The same schedule, never due after [last].
  Schedule endingOn(Day last) => _edit(until: last);

  /// The same schedule, without the date [key] and every later one.
  Schedule stoppingAt(String key) => _edit(stop: key);

  /// The same schedule with [change] on the date [key]. Null removes it.
  Schedule changing(String key, Change? change) => _edit(
    changes: {
      for (final c in changes.entries)
        if (c.key != key) c.key: c.value,
      key: ?change,
    },
  );

  Schedule _edit({Day? until, String? stop, Map<String, Change>? changes}) =>
      Schedule(
        id: id,
        name: name,
        flow: flow,
        amount: amount,
        first: first,
        repeat: repeat,
        times: times,
        until: until ?? this.until,
        stop: stop ?? this.stop,
        changes: changes ?? this.changes,
        finalAmount: finalAmount,
        reliable: reliable,
        pays: pays,
        gross: gross,
      );

  /// Every occurrence from the first one through [end], in date order.
  Iterable<Occurrence> through(Day end) sync* {
    // Changed days stay between their neighbours, so the order holds.
    for (final s in slots) {
      if (s.day > end) return;
      if (!s.skipped) yield occurrenceOf(s);
    }
  }

  Occurrence occurrenceOf(Slot s) =>
      (id: '$id@${s.key}', schedule: this, day: s.day, amount: s.amount);

  /// Every date in order, with the skipped ones. It can go on forever.
  Iterable<Slot> get slots sync* {
    var i = 0;
    for (final (key, usual) in _days()) {
      if (key == stop ||
          (until != null && usual > until!) ||
          (times != null && i == times)) {
        return;
      }
      final c = changes[key];
      yield (
        key: key,
        index: i++,
        usual: usual,
        day: c?.day ?? usual,
        amount: c?.amount ?? (i == times ? finalAmount ?? amount : amount),
        skipped: c?.skipped ?? false,
      );
    }
  }

  /// The date named [key] and the ones around it.
  ({Slot? before, Slot slot, Slot? after})? find(String key) {
    final end = _keyDay(key)?.monthEnd;
    if (end == null) return null;
    Slot? before, found;
    for (final s in slots) {
      if (found != null) return (before: before, slot: found, after: s);
      if (s.key == key) {
        found = s;
      } else if (s.usual > end) {
        return null;
      } else {
        before = s;
      }
    }
    return found == null ? null : (before: before, slot: found, after: null);
  }

  /// Far enough from [today] to meet the next date, wherever it was moved.
  Day reach(Day today) => [
    today,
    first,
    for (final c in changes.values) ?c.day,
    for (final MapEntry(:key, :value) in changes.entries)
      if (value.skipped) ?_keyDay(key),
  ].reduce((a, b) => a > b ? a : b).addMonths(24);

  /// Keys hold the chosen day, which can be later than the real one.
  static Day? _keyDay(String key) {
    final parts = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(key);
    if (parts == null) return null;
    final [year, month, day] = [
      for (var i = 1; i < 4; i++) int.parse(parts[i]!),
    ];
    return month < 1 || month > 12 || day < 1 || day > 31
        ? null
        : Day.clamped(year, month, day);
  }

  Iterable<(String, Day)> _days() sync* {
    if (repeat.monthDays.isNotEmpty) {
      for (
        var i = first.year * 12 + first.month - 1;
        ;
        i += repeat.everyMonths
      ) {
        final year = i ~/ 12, month = i % 12 + 1;
        for (final d in repeat.monthDays) {
          final day = Day.clamped(year, month, d);
          // The key keeps the chosen day, so 30 and 31 stay apart in February.
          if (day >= first) yield (isoDay(year, month, d), day);
        }
      }
    }
    final step = repeat.everyDays;
    yield ('$first', first);
    if (step == null) return;
    for (var day = first + step; ; day += step) {
      yield ('$day', day);
    }
  }
}

/// Regular pay on the given days of the month, each with its own amount.
///
/// It starts after [today]. Pay that came today is already in the cash the
/// person enters. Equal amounts share one schedule.
List<Schedule> monthlyPay(
  Day today,
  String id,
  String name,
  Map<int, int> amounts,
) {
  Schedule pay(String id, String name, int amount, List<int> days) {
    final repeat = Repeat.monthly(days);
    return Schedule(
      id: id,
      name: name,
      flow: Flow.income,
      amount: amount,
      first: repeat.firstAfter(today),
      repeat: repeat,
    );
  }

  if (amounts.values.toSet().length == 1) {
    return [
      pay(id, name, amounts.values.first, [...amounts.keys]),
    ];
  }
  return [
    for (final MapEntry(key: day, value: amount) in amounts.entries)
      pay('$id-$day', '$name (${_nth(day)})', amount, [day]),
  ];
}

String _nth(int day) => switch (day) {
  1 || 21 || 31 => '${day}st',
  2 || 22 => '${day}nd',
  3 || 23 => '${day}rd',
  _ => '${day}th',
};
