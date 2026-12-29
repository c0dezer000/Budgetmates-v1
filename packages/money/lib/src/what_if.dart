import 'day.dart';
import 'forecast.dart';
import 'plan.dart';
import 'purchase.dart';
import 'schedule.dart';

/// Changes to try on the forecast. They can be combined, and never change the
/// plan.
final class WhatIf {
  /// How much less every pay is, in percent.
  final int lessPay;

  /// How many days late the next pay arrives.
  final int payLate;

  /// How much higher bills are, in percent. Installments stay the same.
  final int moreBills;

  /// Money that is needed today.
  final int emergency;
  const WhatIf({
    this.lessPay = 0,
    this.payLate = 0,
    this.moreBills = 0,
    this.emergency = 0,
  });
  bool get changes =>
      lessPay > 0 || payLate > 0 || moreBills > 0 || emergency > 0;
}

/// What is left of [amount] with [percent] less, rounded down.
int share(int amount, int percent) => amount * (100 - percent) ~/ 100;

/// [amount] with [percent] more, rounded up.
int raised(int amount, int percent) => (amount * (100 + percent) + 99) ~/ 100;

/// The forecast through [end] with [w], or what is missing for it.
({List<String> missing, Forecast? forecast}) tryOut(
  Plan plan,
  Day today,
  Day end,
  WhatIf w,
) {
  final missing = missingForLater(plan, today);
  if (missing.isNotEmpty) return (missing: missing, forecast: null);
  final base = forecast(plan, today, end)!;
  final nextPay = base.events.where((e) => e.amount > 0).firstOrNull?.id;
  final events = <CashEvent>[
    if (w.emergency > 0)
      CashEvent('emergency', 'Emergency', today, today, -w.emergency),
  ];
  for (final e in base.events) {
    final flow = plan.occurrence(e.id)!.schedule.flow;
    final day = e.id == nextPay ? e.day + w.payLate : e.day;
    if (day > end) continue;
    final amount = switch (flow) {
      Flow.income => share(e.amount, w.lessPay),
      Flow.bill => -raised(-e.amount, w.moreBills),
      _ => e.amount,
    };
    if (amount != 0) events.add(CashEvent(e.id, e.name, day, e.due, amount));
  }
  return (missing: const [], forecast: _again(base, events));
}

Forecast _again(Forecast f, List<CashEvent> events) => Forecast.of(
  today: f.today,
  end: f.end,
  opening: f.opening,
  buffer: f.buffer,
  events: events..sort(CashEvent.order),
  missedPay: f.missedPay,
);

int _worst(Forecast f) =>
    f.dips.fold(0, (n, d) => d.bufferGap > n ? d.bufferGap : n);

/// Bills that would lower the worst gap when they are paid the day after the
/// next pay. The best one comes first.
List<({CashEvent due, Day to, int gapLeft})> fixes(Plan plan, Forecast f) {
  if (f.dips.isEmpty) return const [];
  final low = f.dips.reduce((a, b) => b.bufferGap > a.bufferGap ? b : a);
  final pay = f.events.where((e) => e.amount > 0 && e.day >= low.day);
  if (pay.isEmpty) return const [];
  final to = pay.first.day + 1, worst = _worst(f);
  if (to > f.end) return const [];
  final found = <({CashEvent due, Day to, int gapLeft})>[];
  for (final e in f.events) {
    if (e.amount > 0 || e.day > low.day) continue;
    if (plan.occurrence(e.id)?.schedule.flow != Flow.bill) continue;
    final left = _worst(
      _again(f, [
        for (final x in f.events)
          if (x.id == e.id) CashEvent(e.id, e.name, to, e.due, e.amount) else x,
      ]),
    );
    if (left < worst) found.add((due: e, to: to, gapLeft: left));
  }
  return found..sort((a, b) => a.gapLeft.compareTo(b.gapLeft));
}
