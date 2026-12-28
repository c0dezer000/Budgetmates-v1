import 'package:budgetmates_money/budgetmates_money.dart';

import '../budget.dart';
import 'records.dart';

Day _day(DateTime d) => Day(d.year, d.month, d.day);

/// Turns the first app version's plan into records.
///
/// Throws when the plan is damaged or when any total would differ. The old text
/// is kept inside the records, because it holds details the new form drops.
Records fromFirstVersion(String original) {
  final old = Budget.decode(original);
  String billId(int i) => 'v1-$i';
  final schedules = <Schedule>[], goals = <Goal>[];
  for (final (i, item) in old.items.indexed) {
    final day = _day(item.day);
    if (item.kind == Kind.goal) {
      goals.add(
        Goal('v1-$i', item.title, item.amount, day, removed: item.voided),
      );
    } else if (item.kind == Kind.bill) {
      schedules.add(
        Schedule(
          id: billId(i),
          name: item.title,
          flow: Flow.bill,
          amount: item.amount,
          first: day,
          // A removed bill keeps its name and amount but is never due.
          until: item.voided ? day + -1 : null,
        ),
      );
    }
  }
  var plan = Plan(
    opening: old.opening,
    buffer: old.buffer,
    nextPayday: _day(old.payday),
    schedules: schedules,
  );
  var journal = plan.journal;
  for (final (i, item) in old.items.indexed) {
    if (item.kind == Kind.goal || item.kind == Kind.bill) continue;
    final link = item.billIndex, day = _day(item.day);
    final cash = item.kind == Kind.income ? item.amount : -item.amount;
    journal = journal.post(
      Entry(
        id: 'v1-$i',
        day: day,
        title: item.title,
        settles: link == null
            ? null
            : '${billId(link)}@${_day(old.items[link].day)}',
        lines: [
          (account: 'cash', amount: cash),
          (
            account: item.kind == Kind.income ? 'income' : 'expense',
            amount: -cash,
          ),
        ],
      ),
    );
    // The first version did not record when an entry was undone.
    if (item.voided) journal = journal.reverse('v1-$i', day);
  }
  plan = Plan(
    opening: plan.opening,
    buffer: plan.buffer,
    nextPayday: plan.nextPayday,
    schedules: schedules,
    journal: journal,
  );
  _compare(old, plan, goals);
  return Records(old.name, plan, goals: goals, original: original);
}

/// Checks the result against the old rules before anything is saved.
void _compare(Budget old, Plan plan, List<Goal> goals) {
  final unpaid = {
    for (final s in plan.schedules)
      for (final o in s.through(s.first))
        if (plan.left(o) > 0) o.id: plan.left(o),
  };
  final oldUnpaid = {
    for (final b in old.bills)
      'v1-${old.items.indexOf(b)}@${_day(b.day)}': b.amount,
  };
  final entries = old.items.where(
    (i) => i.kind == Kind.expense || i.kind == Kind.income,
  );
  final same =
      plan.cash == old.cash &&
      unpaid.length == oldUnpaid.length &&
      oldUnpaid.entries.every((e) => unpaid[e.key] == e.value) &&
      plan.journal.active.length == entries.where((i) => !i.voided).length &&
      plan.journal.entries.length ==
          entries.length + entries.where((i) => i.voided).length &&
      goals.where((g) => !g.removed).length == old.goals.length;
  if (!same) throw const RecordsProblem('The old plan could not be moved');
}
