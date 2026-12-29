import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import 'accounts.dart';
import 'data/records.dart';
import 'format.dart';
import 'forms.dart';
import 'style.dart';

/// Compares paying now, saving first and installments for the same item.
/// Nothing is saved until the person records a real purchase.
class CompareSheet extends StatefulWidget {
  final Records records;
  final SaveRecords save;
  final int? price;

  /// The goal this is for. Buying uses its money and closes it.
  final Goal? goal;

  /// Lets the person add pay, then gives the records as they are after that.
  final Future<Records> Function() addPay;

  /// Keeps the item as a goal, to decide later.
  final void Function(String name, int target, Day? day)? later;
  const CompareSheet(
    this.records,
    this.save, {
    required this.addPay,
    this.price,
    this.goal,
    this.later,
    super.key,
  });
  @override
  State<CompareSheet> createState() => _CompareState();
}

typedef _Way = ({Purchase purchase, PurchaseCheck check, Day? safeDay});

class _CompareState extends State<CompareSheet> {
  final id = newId();
  late final name = TextEditingController(text: goal?.name);
  final fees = TextEditingController();
  late final price = TextEditingController(
    text: widget.price == null ? '' : plainPesos(widget.price!),
  );
  final count = TextEditingController(), monthly = TextEditingController();
  final last = TextEditingController(), down = TextEditingController();
  final running = TextEditingController();
  // Starts empty: a day filled in here is easy to miss and moves every payment.
  final dueDay = TextEditingController(), keepDay = TextEditingController();

  /// Days from today until the purchase.
  int later = 0;

  /// The way being recorded. Null while comparing.
  Purchase? buying;
  String account = Account.main;
  bool busy = false;
  String? error;

  List<TextEditingController> get _all => [
    name,
    fees,
    price,
    count,
    monthly,
    last,
    down,
    running,
    dueDay,
    keepDay,
  ];
  @override
  void dispose() {
    for (final c in _all) {
      c.dispose();
    }
    super.dispose();
  }

  late final goal = widget.goal;

  /// The goal's money is back in cash, because this is what it was for.
  Plan _freed(Plan p) =>
      goal == null ? p : p.closeGoal('$id-goal', today(), goal!.id);
  late Records records = widget.records;
  late Plan plan = _freed(records.plan);
  int get saved => goal == null ? 0 : records.plan.savedFor(goal!.id);

  /// What was typed stays, and is checked again with the new pay.
  Future<void> addPay() async {
    final now = await widget.addPay();
    if (!mounted) return;
    setState(() {
      records = now;
      plan = _freed(now.plan);
      _safe.clear();
    });
  }

  bool _typed(TextEditingController c) => c.text.trim().isNotEmpty;

  /// The first field that is not right. Null when all of them are.
  String? get problem {
    final cost = parseCentavos(price.text) ?? 0;
    if (cost <= 0) return 'Enter the cash price.';
    for (final (c, label) in [
      (fees, 'delivery and other fees'),
      (running, 'monthly cost to keep it'),
    ]) {
      if (_typed(c) && parseCentavos(c.text) == null) {
        return 'Check the $label.';
      }
    }
    return (financed ? _offerProblem(cost) : null) ?? _dueProblem;
  }

  bool get keeps => (parseCentavos(running.text) ?? 0) > 0;

  /// Each cost has its own day. One day off can hide a day without cash.
  String? get _dueProblem {
    int? day(TextEditingController c) => switch (int.tryParse(c.text.trim())) {
      final n? when n >= 1 && n <= 31 => n,
      _ => null,
    };
    if (keeps && day(keepDay) == null) {
      return 'Enter the day the monthly cost is due, from 1 to 31.';
    }
    if ((financed || _typed(dueDay)) && day(dueDay) == null) {
      return 'Enter the day of the month it is due, from 1 to 31.';
    }
    return null;
  }

  String? _offerProblem(int cost) {
    final n = int.tryParse(count.text.trim()) ?? 0;
    if (n < 1 || n > 120) return 'Enter 1 to 120 installments.';
    if ((parseCentavos(monthly.text) ?? 0) <= 0) {
      return 'Enter the amount of each installment.';
    }
    if (_typed(last) && (parseCentavos(last.text) ?? 0) <= 0) {
      return 'Check the last installment.';
    }
    if (_typed(down) && (parseCentavos(down.text) ?? cost) >= cost) {
      return 'The down payment must be less than the price.';
    }
    return null;
  }

  bool get financed =>
      _typed(count) || _typed(monthly) || _typed(last) || _typed(down);

  Purchase _purchase({required bool loan, required Day day}) {
    final keep = parseCentavos(running.text) ?? 0;
    return Purchase(
      day: day,
      price: parseCentavos(price.text)!,
      fees: parseCentavos(fees.text) ?? 0,
      down: loan ? parseCentavos(down.text) ?? 0 : 0,
      installments: loan
          ? (
              count: int.parse(count.text.trim()),
              amount: parseCentavos(monthly.text)!,
              dueDay: int.parse(dueDay.text.trim()),
              finalAmount: _typed(last) ? parseCentavos(last.text) : null,
            )
          : null,
      running: keep > 0
          ? (amount: keep, dueDay: int.parse(keepDay.text.trim()))
          : null,
    );
  }

  /// Looking for the first safe day takes a while, so each answer is kept
  /// until something is typed.
  final _safe = <String, Day?>{};
  Day? _safeDay(Purchase p, String key) => _safe.putIfAbsent(
    '$key ${[for (final c in _all.skip(1)) c.text].join('|')}',
    () => earliestSafeDay(plan, today(), p),
  );

  _Way _way({required bool loan}) {
    final now = today();
    final p = _purchase(loan: loan, day: now + later);
    return (
      purchase: p,
      check: checkPurchase(plan, now, p),
      safeDay: _safeDay(p.on(now), loan ? 'loan' : 'cash'),
    );
  }

  Future<void> submit(Purchase p) async {
    if (name.text.trim().isEmpty) {
      return setState(() => error = 'Enter what you bought.');
    }
    setState(() => busy = true);
    final ok = await widget.save(
      (now) => now!.copy(
        plan: buy(_freed(now.plan), id, name.text.trim(), p, account: account),
        goals: [for (final g in now.goals) g.id == goal?.id ? g.remove() : g],
      ),
    );
    if (!mounted) return;
    if (ok) return closeSheet(context);
    setState(() {
      busy = false;
      error = 'Could not save. Please retry.';
    });
  }

  Widget card(String title, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: panel(context, [
      Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [heading(title, size: 18), ...children],
        ),
      ),
    ]),
  );

  /// How a purchase on the chosen day turns out, in words and color.
  Widget verdict(Forecast after) {
    final dip = after.dips.firstOrNull, short = after.firstShort;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        dip == null
            ? 'Fits your plan'
            : [
                if (plan.buffer! > 0)
                  'Below your buffer from ${dateLabel(dip.start)}.',
                if (short != null) 'Cash runs out on ${dateLabel(short)}.',
              ].join(' '),
        style: TextStyle(
          fontWeight: FontWeight.w700,
          color: dip == null
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).colorScheme.error,
        ),
      ),
    );
  }

  Widget wayCard(String title, _Way way) {
    final p = way.purchase, after = way.check.after!, end = p.lastPayment;
    return card(title, [
      verdict(after),
      line(
        'Lowest cash · ${dateLabel(after.lowestDay)}',
        formatPesos(after.lowest),
      ),
      if (p.installments != null) ...[
        line('Total to pay', formatPesos(p.paid)),
        line(
          p.premium < 0 ? 'Less than the cash price' : 'More than cash price',
          formatPesos(p.premium.abs()),
        ),
        line('First payment', dateLabel(p.firstPayment!)),
        line('Last payment', dateLabel(end!)),
      ],
      line('Cost over 12 months', formatPesos(p.totalOver(12))),
      line(
        'First safe day',
        way.safeDay == null ? 'None in a year' : dateLabel(way.safeDay!),
      ),
      const SizedBox(height: 8),
      OutlinedButton(
        onPressed: () => setState(() {
          buying = p.on(today());
          error = null;
        }),
        child: Text(
          p.installments == null ? 'I paid cash' : 'I took this plan',
        ),
      ),
    ]);
  }

  /// The next stretches of days when paying cash is safe.
  List<({Day from, Day to})> _good(Purchase p) => _times.putIfAbsent(
    '${p.price} ${p.fees} ${p.running}',
    () => goodTimes(plan, today(), p.on(today()), 90),
  );
  final _times = <String, List<({Day from, Day to})>>{};

  Widget timesCard(Purchase p) {
    final all = _good(p), end = today() + 90;
    return card('Good times to pay cash', [
      const SizedBox(height: 8),
      if (all.isEmpty)
        note(context, 'None in the next 90 days.')
      else
        for (final w in all.take(6))
          line(
            w.to >= end
                ? 'From ${dateLabel(w.from)}'
                : '${dateLabel(w.from)} to ${dateLabel(w.to)}',
            w.to >= end ? 'Onward' : _count(w.from, w.to),
          ),
    ]);
  }

  static String _count(Day from, Day to) {
    var n = 1;
    for (var d = from; d < to; d += 1) {
      n++;
    }
    return n == 1 ? '1 day' : '$n days';
  }

  Widget saveCard(_Way cash) {
    final day = cash.safeDay, now = today();
    final needed = cash.purchase.price + cash.purchase.fees;
    final each = day == null ? null : saveFirst(plan, now, needed, day);
    return card('Save first', [
      const SizedBox(height: 8),
      if (day == null)
        note(
          context,
          'No day in the next year keeps your buffer safe. Try a lower price, or change your bills.',
        )
      else if (day == now)
        note(context, 'No need to wait. Your cash already covers it.')
      else ...[
        line('Buy in cash on', dateLabel(day)),
        if (each != null)
          line(
            each.paydays == 1
                ? 'Set aside on 1 payday'
                : 'Set aside on each of ${each.paydays} paydays',
            formatPesos(each.each),
          ),
        line('Cost over 12 months', formatPesos(cash.purchase.totalOver(12))),
      ],
      if (widget.later != null && goal == null) ...[
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () {
            closeSheet(context);
            widget.later!(
              name.text.trim(),
              needed,
              day == null || day == now ? null : day,
            );
          },
          child: const Text('Keep it as a goal'),
        ),
      ],
    ]);
  }

  List<Widget> confirming(Purchase p) {
    final loan = p.installments != null,
        now = p.fees + (loan ? p.down : p.price);
    final after = checkPurchase(plan, today(), p).after!;
    return [
      sheetTitle(context, 'Record this purchase'),
      space,
      note(
        context,
        'Only do this once you really bought it. Budgetmates does not order or pay for anything.',
      ),
      space,
      TextField(
        controller: name,
        maxLength: 30,
        decoration: const InputDecoration(labelText: 'What you bought'),
      ),
      space,
      if (goal != null) ...[
        note(
          context,
          'This closes the goal. ${saved > 0 ? 'The ${formatPesos(saved)} you set aside goes back to your main cash first.' : ''}',
        ),
        space,
      ],
      line('Paid today', formatPesos(now)),
      if (loan) ...[
        line('You will owe', formatPesos(p.paid - now)),
        line('Installments', '${p.installments!.count}'),
        line('First payment', dateLabel(p.firstPayment!)),
      ],
      if (p.running case final r?)
        line('Monthly cost to keep it', formatPesos(r.amount)),
      verdict(after),
      if (now > 0)
        ...accountChips(
          'Paid from',
          openAccounts(plan),
          account,
          (a) => setState(() => account = a),
        ),
      if (error != null) ...[
        Text(
          error!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        space,
      ],
      FilledButton(
        onPressed: busy ? null : () => submit(p),
        child: const Text('Record purchase'),
      ),
      const SizedBox(height: 8),
      OutlinedButton(
        onPressed: busy ? null : () => setState(() => buying = null),
        child: const Text('Back to comparing'),
      ),
    ];
  }

  List<Widget> comparing() {
    final wrong = problem, now = today();
    void typed(String _) => setState(() {});
    final cash = wrong == null ? _way(loan: false) : null;
    final missing = cash?.check.missing ?? const <String>[];
    return [
      sheetTitle(context, 'Ways to buy'),
      space,
      note(context, 'Nothing is saved while you compare.'),
      if (saved > 0)
        note(
          context,
          'Counts the ${formatPesos(saved)} you set aside for this goal.',
        ),
      space,
      amountField(price, 'Cash price', changed: typed),
      space,
      amountField(fees, 'Delivery and other fees (optional)', changed: typed),
      space,
      amountField(
        running,
        'Monthly cost to keep it (optional)',
        changed: typed,
      ),
      if (keeps) ...[
        space,
        wholeField(keepDay, 'Day the monthly cost is due', changed: typed),
      ],
      space,
      heading('Installment offer (optional)', size: 18),
      space,
      wholeField(count, 'Number of installments', changed: typed),
      space,
      amountField(monthly, 'Each installment', changed: typed),
      space,
      amountField(last, 'Last one, if different', changed: typed),
      space,
      amountField(down, 'Down payment', changed: typed),
      space,
      wholeField(dueDay, 'Day of the month it is due', changed: typed),
      space,
      if (wrong != null)
        note(context, wrong)
      else if (missing.isNotEmpty)
        ...stillMissing(context, missing, addPay)
      else if (cash != null) ...[
        heading(
          later == 0
              ? 'If you buy it today'
              : 'If you buy it ${dateLabel(now + later)}',
          size: 18,
        ),
        Slider(
          value: later.toDouble(),
          max: 365,
          divisions: 365,
          label: dateLabel(now + later),
          semanticFormatterCallback: (v) => dateLabel(now + v.round()),
          onChanged: (v) => setState(() => later = v.round()),
        ),
        const SizedBox(height: 8),
        wayCard('Cash', cash),
        if (financed) wayCard('Installments', _way(loan: true)),
        saveCard(cash),
        timesCard(cash.purchase),
        note(
          context,
          'Counts your entered bills, and regular pay if it comes on time. Costs you left out are not included.',
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) => ListView(
    shrinkWrap: true,
    padding: const EdgeInsets.all(20),
    children: buying == null ? comparing() : confirming(buying!),
  );
}
