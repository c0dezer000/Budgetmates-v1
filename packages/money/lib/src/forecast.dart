import 'day.dart';
import 'plan.dart';
import 'purchase.dart';
import 'schedule.dart';

/// A dated cash movement that has not happened yet.
final class CashEvent {
  final String id;
  final String name;

  /// The day it counts. Overdue items count today.
  final Day day;

  /// The day it was due.
  final Day due;

  /// Below 0 when cash goes out.
  final int amount;
  const CashEvent(this.id, this.name, this.day, this.due, this.amount);

  /// Cash out comes first on the same day.
  static int order(CashEvent a, CashEvent b) {
    final byDay = a.day.compareTo(b.day);
    if (byDay != 0) return byDay;
    final byAmount = a.amount.compareTo(b.amount);
    return byAmount != 0 ? byAmount : a.id.compareTo(b.id);
  }
}

/// A stretch below the buffer, and its worst point.
final class Dip {
  final Day start;
  final Day day;
  final int cash;
  final int buffer;

  /// The day cash was back at the buffer. Null when it never came back.
  final Day? recovered;
  const Dip(this.start, this.day, this.cash, this.buffer, [this.recovered]);
  int get bufferGap => buffer - cash;

  /// Real missing cash. Dipping into the buffer alone is not a shortfall.
  int get cashShort => cash < 0 ? -cash : 0;
}

/// Pay counts only once it is recorded. From payday on, what has not arrived
/// is not cash to count on. The same goes for the rest of a part payment.
bool _notCounted(Plan plan, Occurrence pay, Day today) =>
    !stillComing(plan, pay, today);

/// Whether nothing of this pay arrived yet and its day is still ahead.
bool stillComing(Plan plan, Occurrence pay, Day today) =>
    pay.day > today && plan.settled(pay) == 0;

/// Everything unpaid or still to come through [end].
({List<CashEvent> events, List<Occurrence> missedPay}) upcoming(
  Plan plan,
  Day today,
  Day end,
) {
  final events = <CashEvent>[], missed = <Occurrence>[];
  for (final s in plan.schedules) {
    for (final o in s.through(end)) {
      final left = plan.left(o);
      if (left == 0) continue;
      if (s.flow == Flow.income) {
        if (!s.reliable) continue;
        if (_notCounted(plan, o, today)) {
          missed.add(o);
          continue;
        }
      }
      events.add(
        CashEvent(
          o.id,
          s.name,
          o.day < today ? today : o.day,
          o.day,
          s.flow.signed(left),
        ),
      );
    }
  }
  events.sort(CashEvent.order);
  return (events: events, missedPay: missed);
}

/// One day with money going out or coming in.
final class CashDay {
  final Day day;
  final int opening;

  /// The least cash during the day, with bills paid before pay arrives.
  final int lowest;
  final int closing;
  final List<CashEvent> events;
  const CashDay(this.day, this.opening, this.lowest, this.closing, this.events);
}

/// Cash day by day from [today] through [end].
final class Forecast {
  final Day today;
  final Day end;
  final int opening;
  final int buffer;
  final List<CashEvent> events;

  /// Reliable pay that never arrived in full. The rest is not counted.
  final List<Occurrence> missedPay;

  late final int lowest;
  late final Day lowestDay;
  late final List<Dip> dips;
  late final Day? firstShort;

  /// [events] must be sorted with [CashEvent.order].
  Forecast.of({
    required this.today,
    required this.end,
    required this.opening,
    required this.buffer,
    required Iterable<CashEvent> events,
    this.missedPay = const [],
  }) : events = List.unmodifiable(events) {
    var cash = opening, low = opening, lowDay = today;
    Day? short;
    final found = <Dip>[];
    Dip? open;
    void look(Day day) {
      if (cash < low) {
        low = cash;
        lowDay = day;
      }
      if (cash < 0) short ??= day;
      if (cash >= buffer) {
        if (open case final d?) {
          found.add(Dip(d.start, d.day, d.cash, buffer, day));
        }
        open = null;
      } else if (open == null) {
        open = Dip(day, day, cash, buffer);
      } else if (cash < open!.cash) {
        open = Dip(open!.start, day, cash, buffer);
      }
    }

    look(today);
    for (final e in this.events) {
      cash += e.amount;
      look(e.day);
    }
    if (open != null) found.add(open!);
    lowest = low;
    lowestDay = lowDay;
    firstShort = short;
    dips = List.unmodifiable(found);
  }

  int get cashIn => events.fold(0, (n, e) => e.amount > 0 ? n + e.amount : n);
  int get cashOut => events.fold(0, (n, e) => e.amount < 0 ? n - e.amount : n);
  int get closing => opening + cashIn - cashOut;

  /// Only the days on which something is due or expected.
  late final List<CashDay> days = () {
    final found = <CashDay>[];
    var cash = opening;
    for (var i = 0; i < events.length;) {
      final day = events[i].day, start = cash, from = i;
      var low = cash;
      for (; i < events.length && events[i].day == day; i++) {
        cash += events[i].amount;
        if (cash < low) low = cash;
      }
      found.add(CashDay(day, start, low, cash, events.sublist(from, i)));
    }
    return List<CashDay>.unmodifiable(found);
  }();

  /// What first takes cash below the buffer. Null when nothing does, or when
  /// cash is already below it today.
  CashEvent? get firstCause {
    var cash = opening;
    if (cash < buffer) return null;
    for (final e in events) {
      cash += e.amount;
      if (cash < buffer) return e;
    }
    return null;
  }

  Day? get firstBelowBuffer => dips.isEmpty ? null : dips.first.start;

  /// Cash at the end of [day].
  int cashOn(Day day) => events
      .takeWhile((e) => e.day <= day)
      .fold(opening, (n, e) => n + e.amount);
}

/// Names what the person still has to enter before an answer is possible.
List<String> missingFor(Plan plan) => [
  if (plan.opening == null) 'cash today',
  if (plan.buffer == null) 'buffer',
];

/// Null when cash or buffer was never entered. See [missingFor].
Forecast? forecast(Plan plan, Day today, Day end) {
  final cash = plan.cash, buffer = plan.buffer;
  if (cash == null || buffer == null) return null;
  final next = upcoming(plan, today, end);
  return Forecast.of(
    today: today,
    end: end,
    opening: cash,
    buffer: buffer,
    events: next.events,
    missedPay: next.missedPay,
  );
}

/// What can be spent before the next reliable pay arrives.
final class Available {
  /// What the person still has to enter. No amount is given until it is empty.
  final List<String> missing;
  final Day? payday;
  final Forecast? _window;
  const Available._(this.missing, this.payday, this._window);

  /// The window that produced the answer, for the explanation screen.
  Forecast? get window => missing.isEmpty ? _window : null;
  int? get _room => window == null ? null : window!.lowest - window!.buffer;

  /// Everything due in the window.
  int? get due => window?.events
      .where((e) => e.amount < 0)
      .fold<int>(0, (n, e) => n - e.amount);

  int? get amount => _room == null ? null : (_room! < 0 ? 0 : _room);
  int? get bufferGap => _room == null ? null : (_room! < 0 ? -_room! : 0);
  int? get cashShort =>
      window == null ? null : (window!.lowest < 0 ? -window!.lowest : 0);
}

/// Bills due on payday count, because they come before that day's pay.
///
/// Pass [trying] to see the same window with a purchase in it. Costs after
/// payday are not in this window. Use [checkPurchase] for those.
Available availableUntilPayday(Plan plan, Day today, {Purchase? trying}) {
  Day? payday;
  for (final s in plan.schedules) {
    if (s.flow != Flow.income || !s.reliable) continue;
    for (final o in s.through(s.reach(today))) {
      if (_notCounted(plan, o, today) || plan.left(o) == 0) continue;
      if (payday == null || o.day < payday) payday = o.day;
      break;
    }
  }
  final entered = plan.nextPayday;
  // A date without an amount cannot be marked as received, so it runs out on
  // the day itself and a new one is needed.
  if (entered != null && entered > today) {
    if (payday == null || entered < payday) payday = entered;
  }
  final missing = [...missingFor(plan), if (payday == null) 'next payday'];
  if (missing.isNotEmpty) return Available._(missing, payday, null);
  final all = forecast(plan, today, payday!)!;
  return Available._(
    const [],
    payday,
    Forecast.of(
      today: today,
      end: payday,
      opening: all.opening,
      buffer: all.buffer,
      events: [
        ...all.events.where((e) => e.amount < 0 || e.day < payday!),
        ...?trying?.eventsThrough(payday),
      ]..sort(CashEvent.order),
      missedPay: all.missedPay,
    ),
  );
}

/// How far ahead to look.
enum Span { today, payday, month }

/// Cash by date, or the names of what is missing. Never a guess.
///
/// [Span.payday] leaves out the pay that arrives on payday. [Span.month] counts
/// reliable pay on its date, through the end of the month the next payday is
/// in. A payday without an amount cannot show the month.
({List<String> missing, Forecast? forecast}) cashByDate(
  Plan plan,
  Day today,
  Span span,
) {
  if (span == Span.today) {
    return (missing: missingFor(plan), forecast: forecast(plan, today, today));
  }
  final a = availableUntilPayday(plan, today);
  if (a.missing.isNotEmpty) return (missing: a.missing, forecast: null);
  if (span == Span.payday) return (missing: const [], forecast: a.window);
  final month = forecast(plan, today, a.payday!.monthEnd)!;
  final entered = plan.nextPayday;
  if (entered != null &&
      entered > today &&
      !month.events.any((e) => e.amount > 0 && e.day == entered)) {
    return (missing: const ['pay amount'], forecast: null);
  }
  return (missing: const [], forecast: month);
}

/// What to show as unpaid: everything overdue, and the next one of each
/// schedule, in date order.
List<CashEvent> nextDue(Plan plan, Day today) =>
    _next(plan, today, (s) => s.flow != Flow.income);

/// Pay to receive: everything that has not arrived, and the next one of each.
List<CashEvent> nextPay(Plan plan, Day today) =>
    _next(plan, today, (s) => s.flow == Flow.income);

List<CashEvent> _next(Plan plan, Day today, bool Function(Schedule) wanted) {
  final due = <CashEvent>[];
  for (final s in plan.schedules.where(wanted)) {
    for (final o in s.through(s.reach(today))) {
      final left = plan.left(o);
      if (left == 0) continue;
      final late = o.day < today;
      due.add(
        CashEvent(
          o.id,
          s.name,
          late ? today : o.day,
          o.day,
          s.flow.signed(left),
        ),
      );
      if (s.flow == Flow.income ? !_notCounted(plan, o, today) : !late) break;
    }
  }
  return due..sort((a, b) {
    final byDue = a.due.compareTo(b.due);
    return byDue != 0 ? byDue : CashEvent.order(a, b);
  });
}
