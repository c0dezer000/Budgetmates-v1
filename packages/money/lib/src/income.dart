import 'day.dart';
import 'plan.dart';
import 'schedule.dart';

/// What one source should bring in during a month, and what it did.
final class IncomeSource {
  final String name;

  /// Pay the person counts on.
  int expected = 0;

  /// Pay that may or may not come.
  int possible = 0;
  int received = 0;

  /// Due already, and not received.
  int late = 0;
  IncomeSource(this.name);
}

/// The income of the month that [month] is in.
///
/// Pay belongs to the month it was due in, so late pay still settles the right
/// month. Extra income counts on the day it came. Refunds and money moved
/// between accounts are not income.
({List<IncomeSource> sources, int other}) incomeOf(
  Plan plan,
  Day today,
  Day month,
) {
  final first = Day(month.year, month.month, 1), last = month.monthEnd;
  bool inside(Day d) => d >= first && d <= last;
  final byName = <String, IncomeSource>{};
  IncomeSource of(String name) => byName[name] ??= IncomeSource(name);
  for (final s in plan.schedules) {
    if (s.flow != Flow.income) continue;
    for (final o in s.through(last)) {
      if (!inside(o.day)) continue;
      final source = of(s.name);
      if (s.reliable) {
        source.expected += o.amount;
      } else {
        source.possible += o.amount;
      }
      source.received += plan.settled(o);
      if (s.reliable && o.day <= today) source.late += plan.left(o);
    }
  }
  var other = 0;
  for (final e in plan.journal.active) {
    if (e.lines.last.account != Flow.income.account || !inside(e.day)) continue;
    final pay = e.settles;
    if (pay == null) {
      other += e.amount;
    } else if (plan.occurrence(pay) == null) {
      // Its date was removed later. The money still came.
      of(e.title).received += e.amount;
    }
  }
  return (sources: byName.values.toList(), other: other);
}
