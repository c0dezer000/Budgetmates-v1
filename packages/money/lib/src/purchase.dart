import 'account.dart';
import 'journal.dart';
import 'day.dart';
import 'forecast.dart';
import 'goals.dart';
import 'plan.dart';
import 'schedule.dart';

/// Equal monthly payments, with an optional different last one.
typedef Installments = ({int count, int amount, int dueDay, int? finalAmount});

/// A monthly cost of keeping the item.
typedef RunningCost = ({int amount, int dueDay});

/// Something the person is thinking of buying. Checking it saves nothing.
final class Purchase {
  final Day day;

  /// The cash price.
  final int price;

  /// Paid on the purchase day when buying on installments.
  final int down;

  /// One-time costs on the purchase day, such as delivery.
  final int fees;
  final Installments? installments;
  final RunningCost? running;

  Purchase({
    required this.day,
    required this.price,
    this.down = 0,
    this.fees = 0,
    this.installments,
    this.running,
  }) {
    if (price <= 0) throw ArgumentError('The price must be more than 0');
    if (down < 0 || fees < 0 || down > price) {
      throw ArgumentError('Check the down payment and fees');
    }
    if (installments == null && down > 0) {
      throw ArgumentError('A down payment needs installments');
    }
    // Reuses the schedule checks for counts, amounts and days.
    _schedules;
  }

  Purchase on(Day other) => Purchase(
    day: other,
    price: price,
    down: down,
    fees: fees,
    installments: installments,
    running: running,
  );

  List<Schedule> get _schedules => [
    if (installments case final i?)
      Schedule(
        id: 'quote-installment',
        name: 'Installment',
        flow: Flow.installment,
        amount: i.amount,
        first: day,
        repeat: Repeat.monthly([i.dueDay]),
        times: i.count,
        finalAmount: i.finalAmount,
      ),
    if (running case final r?)
      Schedule(
        id: 'quote-running',
        name: 'Running cost',
        flow: Flow.bill,
        amount: r.amount,
        first: day,
        repeat: Repeat.monthly([r.dueDay]),
      ),
  ];

  /// Paid to the seller or lender, without running costs.
  int get paid {
    final i = installments;
    if (i == null) return price + fees;
    return down + fees + i.amount * (i.count - 1) + (i.finalAmount ?? i.amount);
  }

  /// The extra cost of installments over the cash price.
  int get premium => paid - fees - price;

  Iterable<Schedule> get _loan =>
      _schedules.where((s) => s.flow == Flow.installment);

  /// The days of the first and last installment.
  Day? get firstPayment => _loan.firstOrNull?.slots.first.day;
  Day? get lastPayment => _loan.firstOrNull?.slots.last.day;

  /// Everything it costs to buy and keep for [months].
  /// Installments due later still count.
  int totalOver(int months) => paid + (running?.amount ?? 0) * months;

  /// Long enough for every installment, or a year, plus one more month.
  Day get _end => day.addMonths(
    (installments == null || installments!.count < 12
            ? 12
            : installments!.count) +
        2,
  );

  /// Every payment for it from the purchase day through [end].
  Iterable<CashEvent> eventsThrough(Day end) sync* {
    final now = (installments == null ? price : down) + fees;
    if (now > 0 && day <= end) {
      yield CashEvent('quote', 'This purchase', day, day, -now);
    }
    for (final s in _schedules) {
      for (final o in s.through(end)) {
        yield CashEvent(o.id, s.name, o.day, o.day, -o.amount);
      }
    }
  }
}

/// The result of a check.
final class PurchaseCheck {
  final List<String> missing;

  /// The forecast without the purchase, over the same days.
  final Forecast? before;

  /// The forecast with the purchase.
  final Forecast? after;
  const PurchaseCheck._(this.missing, this.before, this.after);

  /// Null when data is missing. Safe assumes that future pay arrives on time.
  bool? get safe => after?.dips.isEmpty;
}

/// Without any pay to come, no day past the next payday can be judged. Pay that
/// ends on a known date is not missing.
List<String> missingForLater(Plan plan, Day today) {
  final entered = plan.nextPayday;
  final known = plan.schedules.any(
    (s) =>
        s.flow == Flow.income &&
        s.reliable &&
        s.through(s.reach(today)).any((o) => stillComing(plan, o, today)),
  );
  return [
    ...missingFor(plan),
    if (!known)
      entered != null && entered > today ? 'pay amount' : 'next payday',
  ];
}

PurchaseCheck checkPurchase(Plan plan, Day today, Purchase p) {
  _notPast(today, p.day);
  final missing = missingForLater(plan, today);
  if (missing.isNotEmpty) return PurchaseCheck._(missing, null, null);
  final end = p._end, before = forecast(plan, today, end)!;
  return PurchaseCheck._(const [], before, _with(before, p, end));
}

/// The first day, within [months], when buying never touches the buffer from
/// that day on. Null when there is no such day, or when data is missing.
Day? earliestSafeDay(Plan plan, Day today, Purchase p, {int months = 12}) {
  if (missingForLater(plan, today).isNotEmpty) return null;
  final last = today.addMonths(months);
  final all = forecast(plan, today, p.on(last)._end)!;
  for (var day = today; day <= last; day += 1) {
    if (_fits(all, p.on(day))) return day;
  }
  return null;
}

/// Whether buying keeps the buffer from that day on. A dip that is over before
/// the purchase has another cause.
bool _fits(Forecast all, Purchase p) => _with(
  all,
  p,
  p._end,
).dips.every((d) => d.recovered != null && d.recovered! < p.day);

/// The stretches of days, up to [days] ahead, when buying is safe. Empty when
/// there are none, or when data is missing.
List<({Day from, Day to})> goodTimes(
  Plan plan,
  Day today,
  Purchase p,
  int days,
) {
  if (missingForLater(plan, today).isNotEmpty) return const [];
  final all = forecast(plan, today, p.on(today + days)._end)!;
  final found = <({Day from, Day to})>[];
  Day? from;
  for (var i = 0; i <= days + 1; i++) {
    final day = today + i, good = i <= days && _fits(all, p.on(day));
    if (good) {
      from ??= day;
    } else if (from != null) {
      found.add((from: from, to: day + -1));
      from = null;
    }
  }
  return found;
}

Forecast _with(Forecast base, Purchase p, Day end) => Forecast.of(
  today: base.today,
  end: end,
  opening: base.opening,
  buffer: base.buffer,
  events: [...base.events.where((e) => e.day <= end), ...p.eventsThrough(end)]
    ..sort(CashEvent.order),
  missedPay: base.missedPay,
);

void _notPast(Day today, Day day) {
  if (day < today) throw ArgumentError('Choose today or a later day');
}

/// Records a real purchase with [id], exactly once.
///
/// The whole cost is spent today. What is paid later is owed to a new account,
/// so the installments only pay that down and are never counted twice.
Plan buy(
  Plan plan,
  String id,
  String name,
  Purchase p, {
  String account = Account.main,
  Category? category,
}) {
  final debt = Account('debt:$id', name, AccountKind.credit);
  if (plan.journal['$id-now'] != null || plan.account(debt.id) != null) {
    return plan;
  }
  final now = (p.installments == null ? p.price : p.down) + p.fees;
  final later = p.paid - now;
  var next = plan;
  if (now > 0) {
    next = next.spend(
      '$id-now',
      p.day,
      name,
      now,
      account: account,
      category: category,
    );
  }
  if (later > 0) {
    next = next
        .addAccount(debt, p.day)
        .spend(
          '$id-later',
          p.day,
          name,
          later,
          account: debt.id,
          category: category,
        );
  }
  for (final s in p._schedules) {
    final loan = s.flow == Flow.installment;
    next = next.addSchedule(
      Schedule(
        id: loan ? '$id-due' : '$id-keep',
        name: loan ? name : '$name running cost',
        flow: s.flow,
        amount: s.amount,
        first: s.repeat.firstAfter(p.day + -1),
        repeat: s.repeat,
        times: s.times,
        finalAmount: s.finalAmount,
        pays: loan ? debt.id : null,
      ),
    );
  }
  return next;
}

/// How much to put aside on each payday to have [price] by [day]. Null when no
/// reliable pay with an amount comes before it.
({int paydays, int each})? saveFirst(Plan plan, Day today, int price, Day day) {
  final paydays = paydaysBefore(plan, today, day).length;
  return paydays == 0
      ? null
      : (paydays: paydays, each: (price + paydays - 1) ~/ paydays);
}
