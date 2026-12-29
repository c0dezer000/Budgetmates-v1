import 'dart:math';

import 'package:budgetmates_money/budgetmates_money.dart';

/// Today in Manila, wherever the phone is.
Day today() => Day.manila(DateTime.now());

String monthLabel(Day d) {
  const months =
      'January February March April May June July August September October November December';
  return '${months.split(' ')[d.month - 1]} ${d.year}';
}

String dateLabel(Day d) {
  const months = 'Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec';
  return '${months.split(' ')[d.month - 1]} ${d.dayOfMonth}, ${d.year}';
}

/// A permanent ID for a new record. Make one when a form opens, not on each
/// tap, so that a repeated save is recognised.
String newId() {
  final random = Random.secure();
  return [
    for (var i = 0; i < 16; i++)
      random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}

/// Empty for something that happens once.
String repeatLabel(Repeat r) => switch ((r.everyDays, r.monthDays.length)) {
  _ when r.everyMonths == 3 => 'Every 3 months',
  _ when r.everyMonths == 12 => 'Every year',
  (7, _) => 'Every week',
  (14, _) => 'Every 2 weeks',
  (_, 1) => 'Every month',
  (_, 2) => 'Twice a month',
  _ => '',
};
