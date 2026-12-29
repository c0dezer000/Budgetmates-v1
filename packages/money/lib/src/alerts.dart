import 'day.dart';
import 'forecast.dart';
import 'plan.dart';

/// What needs attention, the most urgent first.
enum AlertKind { cashShort, late, bufferGap, soon, pay, payday }

/// One thing to look at. The ID stays the same until its cause is gone.
final class PlanAlert {
  final String id;
  final AlertKind kind;
  final Day day;
  final int amount;

  /// The bill or pay it is about.
  final CashEvent? event;
  const PlanAlert(this.id, this.kind, this.day, this.amount, [this.event]);
}

/// What needs attention today. Nothing here changes the plan: an alert ends
/// only when its cause does.
List<PlanAlert> alerts(Plan plan, Day today, {int soon = 3}) {
  final a = availableUntilPayday(plan, today), w = a.window;
  return [
    if (w != null)
      if (w.firstShort case final day?)
        PlanAlert('short:$day', AlertKind.cashShort, day, a.cashShort!)
      else if (w.firstBelowBuffer case final day?)
        PlanAlert('gap:$day', AlertKind.bufferGap, day, a.bufferGap!),
    for (final e in nextDue(plan, today))
      if (e.due < today)
        PlanAlert('late:${e.id}', AlertKind.late, e.due, -e.amount, e)
      else if (e.due <= today + soon)
        PlanAlert('soon:${e.id}', AlertKind.soon, e.due, -e.amount, e),
    for (final e in nextPay(plan, today))
      if (e.due <= today)
        PlanAlert('pay:${e.id}', AlertKind.pay, e.due, e.amount, e),
    if (a.missing.contains('next payday'))
      PlanAlert('payday', AlertKind.payday, today, 0),
  ]..sort((a, b) {
    final byKind = a.kind.index.compareTo(b.kind.index);
    return byKind != 0 ? byKind : a.day.compareTo(b.day);
  });
}
