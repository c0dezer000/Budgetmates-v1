import 'account.dart';
import 'day.dart';
import 'forecast.dart';
import 'plan.dart';
import 'schedule.dart';

/// Money set aside for goals. Each goal has an account of its own, so its
/// money is in the history and the net worth, but never in the spending limit.
extension GoalMoney on Plan {
  int savedFor(String goal) => balanceOf(Account.forGoal(goal)) ?? 0;

  /// Moves [amount] from an own account into the goal.
  Plan reserve(
    String id,
    Day day,
    String goal,
    String name,
    int amount, {
    String from = Account.main,
  }) {
    if (journal[id] != null) return this;
    if (amount <= 0 || amount > (balanceOf(from) ?? 0)) {
      throw ArgumentError('Enter up to what is in the account');
    }
    final own = Account.forGoal(goal);
    final old = account(own);
    final ready = old == null
        ? addAccount(Account(own, name, AccountKind.savings), day)
        : old.archived
        ? archive(own, false)
        : this;
    return ready.transfer(id, day, from, own, amount);
  }

  /// Moves [amount] back to an own account.
  Plan release(
    String id,
    Day day,
    String goal,
    int amount, {
    String to = Account.main,
  }) {
    if (journal[id] != null) return this;
    if (amount <= 0 || amount > savedFor(goal)) {
      throw ArgumentError('Enter up to what is set aside');
    }
    return transfer(id, day, Account.forGoal(goal), to, amount);
  }

  /// Gives everything back and hides the goal's account.
  Plan closeGoal(String id, Day day, String goal) {
    final own = account(Account.forGoal(goal)), saved = savedFor(goal);
    if (own == null || own.archived) return this;
    final empty = saved > 0 ? release(id, day, goal, saved) : this;
    return empty.archive(own.id, true);
  }
}

/// Days with reliable pay still to come, after [today] and before [end].
List<Day> paydaysBefore(Plan plan, Day today, Day end) => {
  for (final s in plan.schedules)
    if (s.flow == Flow.income && s.reliable)
      for (final o in s.through(end + -1))
        if (stillComing(plan, o, today)) o.day,
}.toList()..sort((a, b) => a.compareTo(b));

/// When each gap is filled by saving [each] on every payday, in the order of
/// [gaps] or [together]. Null when it is not filled within 10 years.
List<Day?> finishDays(
  Plan plan,
  Day today,
  List<int> gaps,
  int each, {
  bool together = false,
}) {
  final left = [...gaps];
  final done = <Day?>[for (final g in gaps) g <= 0 ? today : null];
  if (each <= 0) return done;
  for (final day in paydaysBefore(plan, today, today.addMonths(120))) {
    var money = each;
    while (money > 0) {
      final open = [
        for (var i = 0; i < left.length; i++)
          if (left[i] > 0) i,
      ];
      if (open.isEmpty) return done;
      final share = together && money >= open.length
          ? money ~/ open.length
          : together
          ? 1
          : money;
      for (final i in open) {
        final now = [share, left[i], money].reduce((a, b) => a < b ? a : b);
        left[i] -= now;
        money -= now;
        if (left[i] == 0) done[i] ??= day;
        if (money == 0) break;
      }
    }
  }
  return done;
}

/// What the entered bills cost in a month, averaged over a year.
int monthlyBills(Plan plan, Day today) {
  var sum = 0;
  for (final s in plan.schedules) {
    if (s.flow == Flow.income || s.flow == Flow.savings) continue;
    for (final o in s.through(today.addMonths(12) + -1)) {
      // A debt that was paid off early costs nothing more.
      if (o.day >= today) sum += plan.settled(o) + plan.left(o);
    }
  }
  return (sum + 11) ~/ 12;
}
