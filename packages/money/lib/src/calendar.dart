import 'day.dart';
import 'forecast.dart';
import 'journal.dart';
import 'plan.dart';
import 'schedule.dart';

/// One day of the planner. Cash is null when it cannot be known.
final class CalendarDay {
  final Day day;

  /// Cash before anything still due that day.
  final int? opening;
  final int? lowest;
  final int? closing;

  /// Still to be paid or received. Overdue bills are on today.
  final List<CashEvent> events;

  /// Pay that is due but was not recorded in full. It is not in the cash.
  final List<CashEvent> waiting;

  /// What was recorded and still counts.
  final List<Entry> entries;
  const CalendarDay(
    this.day,
    this.opening,
    this.lowest,
    this.closing,
    this.events,
    this.waiting,
    this.entries,
  );
}

/// The last day cash can be worked out for, and what is missing after it.
({Day until, String? missing}) cashKnownUntil(Plan plan, Day today, Day end) {
  final a = availableUntilPayday(plan, today);
  if (a.payday == null) return (until: today, missing: 'next payday');
  if (cashByDate(plan, today, Span.month).missing.contains('pay amount')) {
    return (until: plan.nextPayday! + -1, missing: 'pay amount');
  }
  var last = a.payday!;
  for (final s in plan.schedules) {
    if (s.flow != Flow.income || !s.reliable) continue;
    for (final o in s.through(end)) {
      if (o.day > last) last = o.day;
    }
  }
  return last.monthEnd < end
      ? (until: last.monthEnd, missing: 'next payday')
      : (until: end, missing: null);
}

/// Every day of the month that [month] is in.
///
/// Days before today use what was recorded, from the first entry on. Later days
/// use the forecast, with bills before pay.
({List<CalendarDay> days, Day knownUntil, String? missing}) calendarMonth(
  Plan plan,
  Day today,
  Day month,
) {
  final first = Day(month.year, month.month, 1), last = month.monthEnd;
  final end = last < today ? today : last;
  final known = cashKnownUntil(plan, today, end);
  final next = upcoming(plan, today, end), cash = plan.cash;
  final entries = plan.journal.active.toList();
  final start = entries.isEmpty
      ? today
      : entries.map((e) => e.day).reduce((a, b) => b < a ? b : a);
  int before(Day day) => entries
      .where((e) => e.day <= day)
      .fold(plan.opening!, (n, e) => n + e.cash);
  // Everything still due between today and the first shown day.
  var running = cash;
  for (final e in next.events) {
    if (running != null && e.day < first) running += e.amount;
  }
  return (
    knownUntil: known.until,
    missing: known.missing,
    days: [
      for (var day = first; day <= last; day += 1)
        () {
          final events = [
            for (final e in next.events)
              if (e.day == day) e,
          ];
          int? opening, low, closing;
          if (day >= today && running != null) {
            var now = running!, least = now;
            for (final e in events) {
              now += e.amount;
              if (now < least) least = now;
            }
            if (day <= known.until) {
              (opening, low, closing) = (running, least, now);
            }
            running = now;
          } else if (day < today && day >= start && plan.opening != null) {
            (opening, closing) = (before(day + -1), before(day));
            low = opening < closing ? opening : closing;
          }
          return CalendarDay(
            day,
            opening,
            low,
            closing,
            events,
            [
              for (final o in next.missedPay)
                if (o.day == day)
                  CashEvent(o.id, o.schedule.name, day, day, plan.left(o)),
            ],
            [
              for (final e in entries)
                if (e.day == day) e,
            ],
          );
        }(),
    ],
  );
}
