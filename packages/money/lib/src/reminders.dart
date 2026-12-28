import 'day.dart';
import 'forecast.dart';
import 'plan.dart';

/// One reminder: on [day], about the unpaid bills due on [due].
typedef BillReminder = ({Day day, Day due, List<CashEvent> bills});

/// Reminders from [today] to [until], each some days before a bill is due.
///
/// Overdue bills have none, because their day has passed.
List<BillReminder> billReminders(
  Plan plan,
  Day today,
  Set<int> daysBefore,
  Day until,
) {
  if (daysBefore.isEmpty) return const [];
  final furthest = daysBefore.reduce((a, b) => a > b ? a : b);
  final byDue = <Day, List<CashEvent>>{};
  for (final e in upcoming(plan, today, until + furthest).events) {
    if (e.amount < 0 && e.due >= today) (byDue[e.due] ??= []).add(e);
  }
  return [
    for (final MapEntry(key: due, value: bills) in byDue.entries)
      for (final n in daysBefore)
        if (due + -n >= today && due + -n <= until)
          (day: due + -n, due: due, bills: bills),
  ]..sort((a, b) {
    final byDay = a.day.compareTo(b.day);
    return byDay != 0 ? byDay : a.due.compareTo(b.due);
  });
}
