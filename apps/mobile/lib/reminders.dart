import 'package:budgetmates_money/budgetmates_money.dart';

import 'data/records.dart';
import 'format.dart';
import 'phone.dart';

/// The next reminders to hand to the phone, soonest first.
///
/// They never hold amounts. With app lock on they leave out names too, because
/// a notification can be read without unlocking the app.
List<Alert> alertsFor(Records r, DateTime now) {
  // Phones limit how many can wait. Opening the app adds the next ones.
  const most = 60;
  final today = Day.manila(now);
  return [
    for (final b in billReminders(r.plan, today, r.prefs.remind, today + 365))
      if (_manila(b.day, r.prefs.remindAt) case final at when at.isAfter(now))
        (
          at: at,
          title: _title(b.bills.length, b.due.number - b.day.number),
          body: r.prefs.lock
              ? 'Open Budgetmates to see it.'
              : '${_names([for (final e in b.bills) e.name])} · ${dateLabel(b.due)}',
        ),
  ].take(most).toList();
}

/// Manila is always 8 hours ahead of UTC.
DateTime _manila(Day d, int minutes) =>
    DateTime.utc(d.year, d.month, d.dayOfMonth, -8, minutes);

String _title(int bills, int days) => [
  bills == 1 ? 'Bill due' : '$bills bills due',
  switch (days) {
    0 => 'today',
    1 => 'tomorrow',
    _ => 'in $days days',
  },
].join(' ');

String _names(List<String> all) => all.length <= 3
    ? all.join(', ')
    : '${all.take(3).join(', ')} and ${all.length - 3} more';
