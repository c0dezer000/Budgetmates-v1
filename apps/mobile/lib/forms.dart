import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import 'data/records.dart';
import 'accounts.dart';
import 'format.dart';
import 'style.dart';

/// Changes the latest records, never the copy a form was opened with.
typedef SaveRecords = Future<bool> Function(
  Records Function(Records? now) next,
);

/// Closes the sheet of [c], and nothing else if it is already gone.
void closeSheet(BuildContext c) {
  if (c.mounted && (ModalRoute.of(c)?.isCurrent ?? false)) Navigator.pop(c);
}

/// Names what a look past payday still needs, and offers to add missing pay.
List<Widget> stillMissing(
  BuildContext context,
  List<String> missing,
  VoidCallback addPay,
) => [
  note(context, 'Still missing in your plan: ${missing.join(', ')}.'),
  if (missing.contains('pay amount') || missing.contains('next payday')) ...[
    const SizedBox(height: 8),
    note(
      context,
      'Budgetmates does not guess your pay. Add a pay you can count on to see what happens after payday.',
    ),
    space,
    FilledButton(onPressed: addPay, child: const Text('Add pay')),
  ],
];

/// What a form adds.
enum Adding { expense, income, bill, pay, goal }

/// How often a bill or pay comes back.
enum Often {
  once('Once'),
  week('Every week'),
  twoWeeks('Every 2 weeks'),
  twiceMonth('Twice a month'),
  month('Every month'),
  quarter('Every 3 months', 3),
  year('Every year', 12);

  final String label;

  /// Months between two dates, when it goes by month.
  final int months;
  const Often(this.label, [this.months = 1]);
  bool get monthly => index >= twiceMonth.index;

  factory Often.of(Repeat r) => switch (r.everyDays) {
    7 => week,
    14 => twoWeeks,
    _ when r.isOnce => once,
    _ when r.everyMonths > 1 => r.everyMonths == 3 ? quarter : year,
    _ => r.monthDays.length == 1 ? month : twiceMonth,
  };
}

class Setup extends StatefulWidget {
  final Records? current;
  final SaveRecords save;

  /// Other settings to open from here.
  final List<(String, VoidCallback)> more;

  /// Restores a backup on a new install.
  final VoidCallback? backup;
  const Setup(
    this.save, {
    this.current,
    this.more = const [],
    this.backup,
    super.key,
  });
  @override
  State<Setup> createState() => _SetupState();
}

class _SetupState extends State<Setup> {
  late final old = widget.current;
  late final name = TextEditingController(text: old?.name);
  late final balance = TextEditingController();
  late final buffer = TextEditingController(
    text: old == null
        ? ''
        : formatPesos(old!.plan.buffer!).replaceAll(RegExp('[₱,]'), ''),
  );
  late Day? date = old?.plan.nextPayday;

  /// Regular pay already gives the next payday.
  late final Day? regular = old == null || old!.plan.nextPayday != null
      ? null
      : availableUntilPayday(old!.plan, today()).payday;
  late bool welcome = old == null;

  // How a new plan is paid. Twice a month on 15 and 30 is the usual one here.
  Often often = Often.twiceMonth;
  final day1 = TextEditingController(text: '15');
  final day2 = TextEditingController(text: '30');
  final pay1 = TextEditingController(), pay2 = TextEditingController();
  final id = newId();

  /// The chosen month days. Null when they are not valid.
  List<int>? get days {
    final typed = [day2, if (often == Often.twiceMonth) day1];
    final list = [for (final d in typed) int.tryParse(d.text.trim()) ?? 0];
    final valid = list.every((d) => d >= 1 && d <= 31);
    return valid && {...list}.length == list.length ? list : null;
  }

  Day? get payday {
    if (!often.monthly) return date;
    final chosen = days;
    return chosen == null ? null : Repeat.monthly(chosen).firstAfter(today());
  }

  /// The amount fields in use.
  List<TextEditingController> get pays => [
    if (often != Often.once) pay2,
    if (often == Often.twiceMonth) pay1,
  ];

  /// The first problem with how a new plan is paid.
  String? get payError {
    if (often.monthly && days == null) {
      return often == Often.month
          ? 'Enter a day of the month from 1 to 31.'
          : 'Enter two different days of the month, from 1 to 31.';
    }
    if (payday == null || payday! <= today()) return 'Choose a future payday.';
    if (pays.any((p) => p.text.trim().isNotEmpty) &&
        pays.any((p) => (parseCentavos(p.text) ?? 0) <= 0)) {
      return 'Enter every payday amount, or leave them all empty.';
    }
    return null;
  }

  Plan paid(int opening, int reserve) {
    final start = Plan(opening: opening, buffer: reserve, nextPayday: payday);
    if (pays.every((p) => p.text.trim().isEmpty)) return start;
    final amounts = [for (final p in pays) parseCentavos(p.text)!];
    final added = often.monthly
        ? monthlyPay(
            today(),
            id,
            'Salary',
            Map.fromIterables(days!.reversed, amounts.reversed),
          )
        : [
            Schedule(
              id: id,
              name: 'Salary',
              flow: Flow.income,
              amount: amounts.single,
              first: date!,
              repeat: often == Often.week
                  ? Repeat.weekly
                  : Repeat.everyTwoWeeks,
            ),
          ];
    return added.fold(start, (plan, s) => plan.addSchedule(s));
  }

  List<Widget> payFields(BuildContext context) => [
    heading('How are you paid?', size: 18),
    space,
    Wrap(
      spacing: 8,
      children: [
        for (final o in Often.values.reversed.where((o) => o.months == 1))
          ChoiceChip(
            label: Text(o == Often.once ? 'Not regular' : o.label),
            selected: often == o,
            onSelected: (_) => setState(() {
              often = o;
              error = null;
            }),
          ),
      ],
    ),
    space,
    if (often == Often.twiceMonth) ...[
      wholeField(
        day1,
        'First payday of the month',
        changed: (_) => setState(() {}),
      ),
      space,
      amountField(pay1, 'Amount on the first payday'),
      space,
    ],
    if (often.monthly)
      wholeField(
        day2,
        often == Often.month
            ? 'Payday of the month'
            : 'Second payday of the month',
        changed: (_) => setState(() {}),
      )
    else
      dateButton(
        context,
        date,
        'Next payday',
        true,
        (d) => setState(() => date = d),
      ),
    space,
    if (often != Often.once) ...[
      amountField(
        pay2,
        often == Often.twiceMonth
            ? 'Amount on the second payday'
            : 'Amount each payday',
      ),
      space,
      note(
        context,
        [
          if (often.monthly && payday != null)
            'Next payday: ${dateLabel(payday!)}.',
          'Enter the least you take home, or leave it empty if you are not sure.',
          if (often.monthly) 'Short months use their last day.',
          'If you were paid today, include it in your cash above.',
        ].join(' '),
      ),
      space,
    ],
  ];
  bool saving = false;
  String? error;
  @override
  void dispose() {
    name.dispose();
    balance.dispose();
    buffer.dispose();
    for (final c in [day1, day2, pay1, pay2]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    final n = name.text.trim(),
        amount = old?.plan.opening ?? parseCentavos(balance.text),
        reserve = parseCentavos(buffer.text);
    if (n.isEmpty ||
        amount == null ||
        reserve == null ||
        (old != null &&
            regular == null &&
            (date == null || date! <= today()))) {
      setState(
        () => error = 'Enter your name, valid amounts and a future payday. Use 0 for no buffer.',
      );
      return;
    }
    final wrong = old == null ? payError : null;
    if (wrong != null) return setState(() => error = wrong);
    setState(() => saving = true);
    final ok = await widget.save((now) {
      if (now == null) {
        return Records(n, paid(amount, reserve));
      }
      final kept = now.plan.withSettings(buffer: reserve, nextPayday: null);
      // Regular pay may have been saved after this form was opened.
      final known = availableUntilPayday(kept, today()).payday != null;
      return now.copy(
        name: n,
        plan: known
            ? kept
            : kept.withSettings(buffer: reserve, nextPayday: date),
      );
    });
    if (!mounted) return;
    setState(() => saving = false);
    if (ok && old != null) closeSheet(context);
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(22),
    children: [
      if (welcome) ...[
        const Brand(),
        const SizedBox(height: 22),
        const Horizon(),
        const SizedBox(height: 28),
        heading('Know what you\ncan spend.', size: 38),
        space,
        note(
          context,
          'Plan around payday, protect your bills and see how a purchase fits before you buy it.',
          size: 17,
        ),
        const SizedBox(height: 26),
        FilledButton.icon(
          onPressed: () => setState(() => welcome = false),
          iconAlignment: IconAlignment.end,
          icon: const Icon(Icons.arrow_forward_rounded),
          label: const Text('Set up my budget'),
        ),
        if (widget.backup != null) ...[
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: widget.backup,
            child: const Text('Restore a backup'),
          ),
        ],
        space,
        Center(
          child: note(
            context,
            'Personal plan  ·  PHP  ·  Manila time',
            size: 13,
          ),
        ),
      ] else ...[
        if (old == null)
          Align(
            alignment: Alignment.centerLeft,
            child: IconButton(
              tooltip: 'Back',
              onPressed: () => setState(() => welcome = true),
              icon: const Icon(Icons.arrow_back),
            ),
          ),
        if (old == null)
          heading('Start with today', size: 29)
        else
          sheetTitle(context, 'Plan settings'),
        space,
        note(
          context,
          'Philippine pesos · Manila time. Your next paycheck stays outside this spending limit.',
        ),
        space,
        TextField(
          controller: name,
          maxLength: 32,
          decoration: const InputDecoration(labelText: 'First name or alias'),
        ),
        if (old == null) ...[
          amountField(balance, 'Available cash today'),
          space,
          note(
            context,
            'Exclude credit limits and separate savings. Add unpaid bills after setup.',
          ),
          space,
        ],
        if (old == null)
          ...payFields(context)
        else if (regular case final day?)
          line('Next pay', dateLabel(day))
        else
          dateButton(
            context,
            date,
            'Next payday',
            true,
            (d) => setState(() => date = d),
          ),
        space,
        amountField(buffer, 'Buffer to keep untouched'),
        space,
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        space,
        FilledButton(
          onPressed: saving ? null : submit,
          child: Text(old == null ? 'Create personal plan' : 'Save changes'),
        ),
        for (final (name, open) in widget.more) ...[
          const SizedBox(height: 8),
          OutlinedButton(onPressed: open, child: Text(name)),
        ],
      ],
    ],
  );
}

/// The category and note of an entry.
List<Widget> detailFields(
  BuildContext context, {
  required bool income,
  required Category? category,
  required ValueChanged<Category?> pick,
  required TextEditingController note,
  ValueChanged<String>? typed,
}) => [
  heading('Category', size: 18),
  const SizedBox(height: 8),
  Wrap(
    spacing: 8,
    children: [
      for (final c in Category.of(income: income))
        ChoiceChip(
          label: Text(c.label),
          selected: category == c,
          onSelected: (on) => pick(on ? c : null),
        ),
    ],
  ),
  space,
  TextField(
    controller: note,
    maxLength: Entry.longestNote,
    minLines: 1,
    maxLines: 4,
    onChanged: typed,
    decoration: const InputDecoration(labelText: 'Note'),
  ),
];

/// An amount as a person types it.
String plainPesos(int amount) =>
    formatPesos(amount).replaceAll(RegExp('[₱,]'), '');

Widget amountField(
  TextEditingController text,
  String label, {
  ValueChanged<String>? changed,
}) => Labelled(
  label,
  (label) => TextField(
    controller: text,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    onChanged: changed,
    decoration: InputDecoration(
      labelText: label,
      prefixText: '₱ ',
      hintText: '0.00',
    ),
  ),
);
Widget wholeField(
  TextEditingController text,
  String label, {
  ValueChanged<String>? changed,
}) => Labelled(
  label,
  (label) => TextField(
    controller: text,
    onChanged: changed,
    keyboardType: TextInputType.number,
    decoration: InputDecoration(labelText: label),
  ),
);
Widget dateButton(
  BuildContext context,
  Day? date,
  String label,
  bool future,
  ValueChanged<Day> pick, {
  bool past = false,
  Day? from,
  Day? to,
}) {
  // A past date can go back ten years, or as far as the chosen date.
  var first = past ? today().addMonths(-120) : today() + (future ? 1 : 0);
  if (past && date != null && date < first) first = date;
  if (from != null && from > first) first = from;
  DateTime shown(Day d) => DateTime(d.year, d.month, d.dayOfMonth);
  return OutlinedButton.icon(
    icon: const Icon(Icons.calendar_today_outlined),
    label: Text('$label · ${date == null ? "Choose date" : dateLabel(date)}'),
    onPressed: () async {
      final d = await showDatePicker(
        context: context,
        initialDate: shown(date == null || date < first ? first : date),
        firstDate: shown(first),
        lastDate: past
            ? shown(today())
            : to != null
            ? shown(to)
            : DateTime(first.year + 50),
      );
      if (d != null && context.mounted) pick(Day(d.year, d.month, d.day));
    },
  );
}

class EntryForm extends StatefulWidget {
  final Records records;

  /// Null checks a price and saves nothing.
  final Adding? kind;
  final SaveRecords save;

  /// The date to start with.
  final Day? on;

  /// The saved bill or pay to edit. Null adds a new one.
  final Occurrence? change;

  /// The unfinished entry this continues. Its photos are already saved.
  final String? draft;

  /// Compares ways to buy, starting with the typed price.
  final void Function(int? price)? compare;

  /// Shows and adds the receipt photos of the entry with this ID.
  final Widget Function(String id)? photos;
  const EntryForm(
    this.records,
    this.kind,
    this.save, {
    this.on,
    this.change,
    this.draft,
    this.compare,
    this.photos,
    super.key,
  });
  @override
  State<EntryForm> createState() => _EntryState();
}

/// Leaves a bill or pay out for a while.
class PauseForm extends StatefulWidget {
  final CashEvent item;
  final SaveRecords save;
  const PauseForm(this.item, this.save, {super.key});
  @override
  State<PauseForm> createState() => _PauseState();
}

class _PauseState extends State<PauseForm> {
  Day? until;
  bool busy = false;
  String? error;

  Future<void> submit() async {
    final day = until;
    if (day == null) return setState(() => error = 'Choose a date.');
    setState(() => busy = true);
    final ok = await widget.save(
      (now) => now!.copy(plan: now.plan.pause(widget.item.id, day)),
    );
    if (!mounted) return;
    if (ok) return closeSheet(context);
    setState(() {
      busy = false;
      error = 'Could not save. Please retry.';
    });
  }

  @override
  Widget build(BuildContext context) => ListView(
    shrinkWrap: true,
    padding: const EdgeInsets.all(20),
    children: [
      sheetTitle(context, 'Pause ${widget.item.name}'),
      space,
      note(
        context,
        'Dates before the day you choose are left out. Planner lists them, so you can bring them back. This does not cancel anything with the company.',
      ),
      space,
      dateButton(
        context,
        until,
        'Starts again',
        true,
        (d) => setState(() {
          until = d;
          error = null;
        }),
        from: widget.item.due + 1,
        to: widget.item.due.addMonths(12),
      ),
      space,
      if (error != null) ...[
        Text(
          error!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        space,
      ],
      FilledButton(onPressed: busy ? null : submit, child: const Text('Pause')),
    ],
  );
}

class _EntryState extends State<EntryForm> {
  final title = TextEditingController(), amount = TextEditingController();
  final other = TextEditingController(), times = TextEditingController();
  final memo = TextEditingController();

  /// Category, note, date and photos stay folded until they are wanted.
  late bool more = widget.draft != null;
  Category? category;
  Day day = today();

  /// Where the money comes from or goes to.
  String account = Account.main;

  /// The debt a new bill pays down.
  String? pays;

  /// Whether pay is sure enough to count on.
  late bool sure = old?.schedule.reliable ?? true;
  late final fullPay = TextEditingController(
    text: old?.schedule.gross == null ? '' : plainPesos(old!.schedule.gross!),
  );
  int? get gross =>
      widget.kind == Adding.pay ? parseCentavos(fullPay.text) : null;
  late final id = widget.draft ?? newId();
  late Day? date =
      old?.day ??
      (widget.kind == Adding.pay ? widget.records.plan.nextPayday : widget.on);
  late Often often = old != null
      ? Often.of(old!.schedule.repeat)
      : widget.kind == Adding.pay
      ? Often.twiceMonth
      : Often.once;
  bool monthEnd = false;
  bool busy = false;
  String? error;

  late final old = widget.change;
  late final bool series = old != null && !old!.schedule.repeat.isOnce;
  late final int recorded = old == null ? 0 : widget.records.plan.settled(old!);

  /// Whether this date and later ones can change together.
  late final bool canChangeAll =
      old != null && widget.records.plan.canChangeFrom(old!.id);

  /// Changes one date and leaves the rest.
  late bool only = old != null && (series || !canChangeAll);

  /// The repeat choices as they were saved.
  late final (Day?, Often, String, bool) saved;
  @override
  void initState() {
    super.initState();
    if (old case final o?) {
      final days = o.schedule.repeat.monthDays;
      final own = int.parse(o.id.substring(o.id.length - 2));
      title.text = o.schedule.name;
      amount.text = plainPesos(o.amount);
      if (days.length == 2) other.text = '${days.firstWhere((d) => d != own)}';
      monthEnd = own == 31 && o.day.endsMonth;
      times.text = '${widget.records.plan.timesFrom(o.id) ?? ''}';
    }
    saved = (date, often, other.text, monthEnd);
  }

  bool get sameDates => (date, often, other.text, monthEnd) == saved;

  void change({required bool one}) => setState(() {
    final o = old!, usual = plainPesos(o.schedule.amount);
    final here = plainPesos(o.amount);
    // Switch to the right amount, unless another one was typed.
    if (amount.text == (one ? usual : here)) amount.text = one ? here : usual;
    if (one) date = o.day;
    only = one;
    error = null;
  });

  /// Why an edit cannot be saved.
  String? editError(String name, int price) {
    final o = old!, s = o.schedule;
    if (only && price < recorded) {
      return '${formatPesos(recorded)} is already recorded. Enter at least that.';
    }
    final same = only
        ? price == o.amount && date == o.day
        : price == s.amount &&
              price == o.amount &&
              name == s.name &&
              sameDates &&
              sure == s.reliable &&
              gross == s.gross &&
              times.text.trim() ==
                  '${widget.records.plan.timesFrom(o.id) ?? ''}';
    return same ? 'Nothing has changed yet.' : null;
  }

  Future<void> skip() async {
    setState(() => busy = true);
    final ok = await widget.save(
      (now) => now!.copy(plan: now.plan.skip(old!.id)),
    );
    if (!mounted) return;
    if (ok) return closeSheet(context);
    setState(() {
      busy = false;
      error = 'Could not save. Please retry.';
    });
  }

  @override
  void dispose() {
    title.dispose();
    amount.dispose();
    other.dispose();
    times.dispose();
    memo.dispose();
    fullPay.dispose();
    super.dispose();
  }

  bool get lastDay => monthEnd && often.monthly && date!.endsMonth;

  /// Null when the second day is not valid.
  Repeat? get repeat {
    if (old != null && sameDates) return old!.schedule.repeat;
    switch (often) {
      case Often.once:
        return Repeat.once;
      case Often.week:
        return Repeat.weekly;
      case Often.twoWeeks:
        return Repeat.everyTwoWeeks;
      case Often.month || Often.quarter || Often.year:
        return Repeat.monthlyFrom(date!, lastDay: lastDay, every: often.months);
      case Often.twiceMonth:
        final second = int.tryParse(other.text.trim());
        if (second == null) return null;
        try {
          return Repeat.monthlyFrom(date!, other: second, lastDay: lastDay);
        } on ArgumentError {
          return null;
        }
    }
  }

  bool get counted => often != Often.once;

  /// The first problem with the repeat choices.
  String? get repeatError {
    if (widget.kind == Adding.pay && fullPay.text.trim().isNotEmpty) {
      final net = parseCentavos(amount.text) ?? 0;
      if (gross == null || gross! < net) {
        return 'Pay before deductions cannot be less than what arrives. Leave it empty if you are not sure.';
      }
    }
    if (repeat == null) {
      return 'Enter a different day of the month, from 1 to 31.';
    }
    final n = times.text.trim();
    if (counted && n.isNotEmpty) {
      final count = RegExp(r'^\d{1,3}$').hasMatch(n) ? int.parse(n) : 0;
      if (count < 1) return 'Enter 1 to 999 payments, or leave it empty.';
    }
    return null;
  }

  Records adding(Records r, Adding k, String name, int amount) {
    final plan = r.plan;
    if (old case final o?) {
      return r.copy(
        plan: only
            ? plan.changeDate(o.id, amount: amount, day: date)
            : plan.changeFrom(
                o.id,
                id,
                name: name,
                amount: amount,
                day: date!,
                repeat: repeat!,
                times: counted ? int.tryParse(times.text.trim()) : null,
                reliable: sure,
                gross: gross,
              ),
      );
    }
    return switch (k) {
      Adding.expense => r.copy(
        plan: plan.spend(
          id,
          day,
          name,
          amount,
          account: account,
          category: category,
          note: memo.text,
        ),
      ),
      Adding.income => r.copy(
        plan: plan.receive(
          id,
          day,
          name,
          amount,
          account: account,
          category: category,
          note: memo.text,
        ),
      ),
      Adding.bill || Adding.pay => r.copy(
        plan: plan.addSchedule(
          Schedule(
            id: id,
            name: name,
            flow: k == Adding.pay ? Flow.income : Flow.bill,
            amount: amount,
            first: date!,
            repeat: repeat!,
            times: counted ? int.tryParse(times.text.trim()) : null,
            pays: k == Adding.bill ? pays : null,
            reliable: k == Adding.bill || sure,
            gross: gross,
          ),
        ),
      ),
      Adding.goal => r.copy(goals: [...r.goals, Goal(id, name, amount, date!)]),
    };
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.kind, plan = widget.records.plan, now = today();
    final dated = k == Adding.bill || k == Adding.pay;
    final repeats = dated && !only;
    final scheduled = dated || k == Adding.goal;
    final (from, to) = only ? plan.dateRange(old!.id) : (null, null);
    final fixed = to != null && to < now;
    final price = parseCentavos(amount.text);
    final before = availableUntilPayday(plan, now);
    final tried = k != null || price == null || price <= 0
        ? null
        : availableUntilPayday(
            plan,
            now,
            trying: Purchase(day: now, price: price),
          );
    final noBuffer = plan.buffer == 0;
    // Without a pay amount, nothing after payday can be judged.
    final longer = before.window != null && plan.nextPayday == null;
    final purchase = tried == null || !longer
        ? null
        : Purchase(day: now, price: price!);
    final check = purchase == null ? null : checkPurchase(plan, now, purchase);
    final dip = check?.after?.dips.firstOrNull;
    // The worst point of the whole check, which can come after the first one.
    final all = check?.after ?? tried?.window;
    final gap = all == null || all.dips.isEmpty ? 0 : plan.buffer! - all.lowest;
    final safeDay = dip == null ? null : earliestSafeDay(plan, now, purchase!);
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(20),
      children: [
        sheetTitle(
          context,
          k == null
              ? 'Can I afford it?'
              : k == Adding.goal
              ? 'New savings goal'
              : '${old == null ? 'Add' : 'Edit'} ${k.name}',
        ),
        space,
        if (k == null) ...[
          note(
            context,
            longer
                ? 'Paid in cash today. Checks a year ahead with entered bills, and regular pay if it comes on time. No money moves.'
                : 'Immediate cash purchase${before.payday == null ? '' : ' before ${dateLabel(before.payday!)}'}. Includes only entered bills. No money moves.',
          ),
          space,
        ],
        if (series && canChangeAll) ...[
          Wrap(
            spacing: 8,
            children: [
              for (final (label, one) in const [
                ('Only this date', true),
                ('This and later dates', false),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: only == one,
                  onSelected: (_) => only == one ? null : change(one: one),
                ),
            ],
          ),
          space,
        ],
        if (only) ...[
          note(context, '${old!.schedule.name} · ${dateLabel(old!.day)}'),
          if (!canChangeAll)
            note(
              context,
              'Only this date can change. Recorded payments keep the ${k!.name} they were made for.',
            ),
          if (recorded > 0)
            note(context, '${formatPesos(recorded)} is already recorded.'),
          space,
        ],
        if (k != null && !only) ...[
          TextField(
            controller: title,
            maxLength: 50,
            decoration: const InputDecoration(labelText: 'Name'),
          ),
          space,
        ],
        amountField(
          amount,
          k == Adding.goal
              ? 'Target'
              : k == null
              ? 'Cash price'
              : 'Amount',
          changed: (_) => setState(() {}),
        ),
        space,
        if (scheduled && !fixed)
          dateButton(
            context,
            date,
            k == Adding.bill
                ? 'Due'
                : k == Adding.pay
                ? 'Next pay'
                : 'Target date',
            k == Adding.goal,
            (d) => setState(() => date = d),
            from: from,
            to: to,
          ),
        if (only) ...[
          space,
          note(
            context,
            series
                ? 'Other dates stay the same.'
                : 'What you already recorded stays.',
          ),
        ],
        if (repeats) ...[
          space,
          Wrap(
            spacing: 8,
            children: [
              for (final o in Often.values)
                ChoiceChip(
                  label: Text(o.label),
                  selected: often == o,
                  onSelected: (_) => setState(() {
                    often = o;
                    error = null;
                  }),
                ),
            ],
          ),
          if (often == Often.twiceMonth) ...[
            space,
            wholeField(other, 'Other day of the month'),
          ],
          if (often.monthly && (date?.endsMonth ?? false))
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Always the last day of the month'),
              value: monthEnd,
              onChanged: (v) => setState(() => monthEnd = v),
            ),
          if (counted) ...[
            space,
            wholeField(times, 'Number of payments (optional)'),
          ],
          if (k == Adding.pay) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('I can count on this pay'),
              value: sure,
              onChanged: (v) => setState(() => sure = v),
            ),
            amountField(fullPay, 'Before deductions (optional)'),
          ],
          space,
          if (old == null || k == Adding.pay)
            note(
              context,
              k == Adding.pay
                  ? sure
                        ? 'Enter the least you expect. Safe to spend leaves it out until you record it. Price checks assume it arrives on time.'
                        : 'Nothing counts on this pay until you record it.'
                  : 'You can change one date or all later ones at any time.',
            ),
          if (series) ...[
            const SizedBox(height: 8),
            note(
              context,
              'Earlier dates and their payments stay. ${sameDates ? 'Later dates you moved, skipped or gave their own amount keep that.' : 'All later dates follow these choices.'}',
            ),
          ],
        ],
        if (k == Adding.expense || k == Adding.income) ...[
          ...accountChips(
            k == Adding.expense ? 'Paid from' : 'Received in',
            openAccounts(plan, debts: k == Adding.expense),
            account,
            (id) => setState(() => account = id),
          ),
          if (Account.isDebt(account)) ...[
            note(
              context,
              'This adds to what you owe. Your limit changes when its bill is in Planner.',
            ),
            space,
          ],
          if (!more)
            OutlinedButton.icon(
              onPressed: () => setState(() => more = true),
              icon: const Icon(Icons.add),
              label: const Text('Add category, note, date or photo'),
            )
          else ...[
            ...detailFields(
              context,
              income: k == Adding.income,
              category: category,
              pick: (c) => setState(() => category = c),
              note: memo,
            ),
            space,
            dateButton(
              context,
              day,
              'Date',
              false,
              (d) => setState(() => day = d),
              past: true,
            ),
            if (day < now) ...[
              const SizedBox(height: 8),
              note(
                context,
                k == Adding.expense
                    ? 'Your cash goes down now. If you already left this out of your cash, do not add it again.'
                    : 'Your cash goes up now. If your cash already has this, do not add it again.',
              ),
            ],
            ?widget.photos?.call(id),
          ],
        ],
        if (k == Adding.bill &&
            old == null &&
            plan.accounts.any((a) => a.owed && !a.archived)) ...[
          space,
          heading('Does it pay a card or loan?', size: 18),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('No'),
                selected: pays == null,
                onSelected: (_) => setState(() => pays = null),
              ),
              for (final a in openAccounts(plan))
                if (a.owed)
                  ChoiceChip(
                    label: Text(accountName(a)),
                    selected: pays == a.id,
                    onSelected: (_) => setState(() => pays = a.id),
                  ),
            ],
          ),
        ],
        if (k == Adding.income && widget.records.plan.nextPayday == null)
          note(
            context,
            'For regular pay, open it in Planner instead, so it is not expected twice.',
          ),
        if (k == Adding.goal)
          note(
            context,
            'Saving this goal moves no money. You can set money aside for it after.',
          ),
        if (k == null) ...[
          if (before.window == null)
            const Text('Update your payday in settings first.')
          else if (tried?.window case final window?) ...[
            heading(
              gap > 0
                  ? '${noBuffer ? 'Cash short' : 'Buffer gap'} ${formatPesos(gap)}'
                  : '${formatPesos(tried!.amount!)} left to spend',
              size: 21,
            ),
            if (dip?.start ?? window.firstBelowBuffer case final low?)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  noBuffer
                      ? 'Cash first runs out on ${dateLabel(low)}'
                      : 'First below buffer on ${dateLabel(low)}',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (check?.before!.dips.isNotEmpty ?? false)
              const Text(
                'Your plan already falls short in the next year, even without this purchase.',
              ),
            space,
            line(
              check == null
                  ? 'Lowest cash'
                  : 'Lowest cash · ${dateLabel(all!.lowestDay)}',
              formatPesos(all!.lowest),
            ),
            line('Protected buffer', formatPesos(plan.buffer!)),
            line('Available before purchase', formatPesos(before.amount!)),
            if (check != null && dip != null) ...[
              for (final d
                  in all.dips.where((d) => d.cash != all.lowest).take(2))
                line(
                  noBuffer ? 'Also short' : 'Also below buffer',
                  '${formatPesos(d.bufferGap)} · ${dateLabel(d.day)}',
                ),
              line(
                'Earliest safe day',
                safeDay == null ? 'None in the next year' : dateLabel(safeDay),
              ),
            ],
          ] else if (amount.text.isNotEmpty)
            const Text('Enter a positive price with up to two decimal places.'),
        ],
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        space,
        if (k == null) ...[
          if (widget.compare != null) ...[
            FilledButton(
              onPressed: () {
                closeSheet(context);
                widget.compare!(price);
              },
              child: const Text('Compare ways to buy'),
            ),
            const SizedBox(height: 8),
          ],
          OutlinedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close preview'),
          ),
        ] else
          FilledButton(
            onPressed: busy
                ? null
                : () async {
                    // Read the field now: the value from the last build can be out of date.
                    final price = parseCentavos(amount.text);
                    if (price == null ||
                        price <= 0 ||
                        title.text.trim().isEmpty ||
                        (scheduled && date == null)) {
                      setState(
                        () => error = 'Enter a name, positive amount and any required date.',
                      );
                      return;
                    }
                    final wrong =
                        (repeats ? repeatError : null) ??
                        (old == null
                            ? null
                            : editError(title.text.trim(), price));
                    if (wrong != null) {
                      setState(() => error = wrong);
                      return;
                    }
                    setState(() => busy = true);
                    final ok = await widget.save(
                      (now) => adding(now!, k, title.text.trim(), price),
                    );
                    if (!context.mounted) return;
                    if (ok) {
                      closeSheet(context);
                    } else {
                      setState(() {
                        busy = false;
                        error = 'Could not save. Please retry.';
                      });
                    }
                  },
            child: Text(old == null ? 'Save ${k.name}' : 'Save changes'),
          ),
        if (only && series && recorded == 0) ...[
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: busy ? null : skip,
            child: const Text('Skip this date'),
          ),
          const SizedBox(height: 8),
          note(context, 'You can bring a skipped date back in Planner.'),
        ],
      ],
    );
  }
}

/// Where a payment came from, and when.
typedef Paid = ({String account, Day day});

/// Asks for one amount: a part payment, part of a pay, or the cash on hand.
class AmountForm extends StatefulWidget {
  final String title, label, button;
  final List<Widget> facts;

  /// Says what is wrong with an amount. Null when it can be saved.
  final String? Function(int? amount) problem;

  /// Explains what an amount will do, while typing.
  final String? Function(int amount)? effect;

  /// The records to save. The ID is the same for every try.
  final Records Function(Records now, String id, int amount, Paid paid) next;
  final SaveRecords save;

  /// The accounts to choose from, when it is a payment.
  final List<Account> accounts;
  final String accountLabel;

  /// The account to start with.
  final String account;

  /// Whether to ask when it happened.
  final bool dated;

  /// The first day it can have happened.
  final Day? from;

  /// The amount to start with.
  final int? start;
  const AmountForm({
    required this.title,
    required this.label,
    required this.button,
    required this.facts,
    required this.problem,
    required this.next,
    required this.save,
    this.accounts = const [],
    this.accountLabel = 'Paid from',
    this.account = Account.main,
    this.dated = false,
    this.from,
    this.start,
    this.effect,
    super.key,
  });
  @override
  State<AmountForm> createState() => _AmountState();
}

class _AmountState extends State<AmountForm> {
  late final amount = TextEditingController(
    text: widget.start == null ? '' : plainPesos(widget.start!),
  );
  final id = newId();
  late String account = widget.account;
  Day day = today();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final value = parseCentavos(amount.text), wrong = widget.problem(value);
    if (wrong != null) return setState(() => error = wrong);
    setState(() => busy = true);
    final ok = await widget.save(
      (now) => widget.next(now!, id, value!, (account: account, day: day)),
    );
    if (!mounted) return;
    if (ok) return closeSheet(context);
    setState(() {
      busy = false;
      error = 'Could not save. Please retry.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final typed = parseCentavos(amount.text);
    final effect = typed == null || widget.problem(typed) != null
        ? null
        : widget.effect?.call(typed);
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(20),
      children: [
        sheetTitle(context, widget.title),
        space,
        ...widget.facts,
        space,
        amountField(
          amount,
          widget.label,
          changed: (_) => setState(() => error = null),
        ),
        space,
        ...accountChips(
          widget.accountLabel,
          widget.accounts,
          account,
          (id) => setState(() => account = id),
        ),
        if (widget.dated) ...[
          dateButton(
            context,
            day,
            'Date',
            false,
            (d) => setState(() => day = d),
            past: true,
            from: widget.from,
          ),
          space,
        ],
        if (effect != null) note(context, effect),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        space,
        FilledButton(
          onPressed: busy ? null : submit,
          child: Text(widget.button),
        ),
      ],
    );
  }
}

/// Fixes a wrong entry. The old one stays in history.
class AmendForm extends StatefulWidget {
  final Plan plan;
  final Entry entry;
  final SaveRecords save;
  const AmendForm(this.plan, this.entry, this.save, {super.key});
  @override
  State<AmendForm> createState() => _AmendState();
}

class _AmendState extends State<AmendForm> {
  late final e = widget.entry;
  late final limit = widget.plan.amendLimit(e.id);
  late final title = TextEditingController(text: e.title);
  late final amount = TextEditingController(text: plainPesos(e.amount));
  late final memo = TextEditingController(text: e.note);
  late Day day = e.day;
  late bool income = e.arrives;
  late String account = e.account;
  late final accounts = [
    for (final a in widget.plan.accounts)
      if (a.id == e.account || !a.archived) a,
  ];
  late Category? category = e.category;
  bool busy = false;
  String? error;
  @override
  void dispose() {
    title.dispose();
    amount.dispose();
    memo.dispose();
    super.dispose();
  }

  /// Why the typed details cannot be saved.
  String? get problem {
    final n = parseCentavos(amount.text), name = title.text.trim();
    if (n == null || n <= 0 || name.isEmpty) {
      return 'Enter a name and a positive amount.';
    }
    if (limit != null && n > limit!) {
      return 'Enter an amount up to ${formatPesos(limit!)}.';
    }
    if (n == e.amount &&
        income == e.arrives &&
        account == e.account &&
        name == e.title &&
        day == e.day &&
        category == e.category &&
        memo.text.trim() == (e.note ?? '')) {
      return 'Nothing has changed yet.';
    }
    return null;
  }

  /// What saving will do, while typing.
  String get effect {
    final n = parseCentavos(amount.text)!;
    final spendable = Account.isCash(account);
    final change = (spendable ? (income ? n : -n) : 0) - e.cash;
    return [
      if (change == 0)
        'Your cash stays the same.'
      else
        'Cash goes ${change > 0 ? 'up' : 'down'} by ${formatPesos(change.abs())}.',
      if (limit != null && n < limit!)
        '${formatPesos(limit! - n)} will still be ${income ? 'expected' : 'due'}.',
      'The old entry stays in your history.',
    ].join(' ');
  }

  Future<void> submit() async {
    final wrong = problem;
    if (wrong != null) return setState(() => error = wrong);
    final n = parseCentavos(amount.text)!, name = title.text.trim();
    setState(() => busy = true);
    final ok = await widget.save(
      (now) => now!.copy(
        plan: now.plan.amend(
          e.id,
          today(),
          amount: n,
          title: name,
          day: day,
          income: income,
          account: account,
          details: (category: category, note: memo.text),
        ),
      ),
    );
    if (!mounted) return;
    if (ok) return closeSheet(context);
    setState(() {
      busy = false;
      error = 'Could not save. Please retry.';
    });
  }

  @override
  Widget build(BuildContext context) {
    void typed(String _) => setState(() => error = null);
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(20),
      children: [
        sheetTitle(context, 'Correct entry'),
        space,
        if (limit != null) ...[
          line('Payment for', e.title),
          space,
        ] else ...[
          TextField(
            controller: title,
            maxLength: 50,
            onChanged: typed,
            decoration: const InputDecoration(labelText: 'Name'),
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final (name, value) in const [
                ('Spent', false),
                ('Received', true),
              ])
                ChoiceChip(
                  label: Text(name),
                  selected: income == value,
                  onSelected: (_) => setState(() {
                    if (income != value) category = null;
                    if (value && Account.isDebt(account)) {
                      account = Account.main;
                    }
                    income = value;
                    error = null;
                  }),
                ),
            ],
          ),
          space,
        ],
        amountField(amount, 'Amount', changed: typed),
        space,
        dateButton(
          context,
          day,
          'Date',
          false,
          (d) => setState(() {
            day = d;
            error = null;
          }),
          past: true,
        ),
        space,
        ...accountChips(
          income ? 'Received in' : 'Paid from',
          [
            for (final a in accounts)
              if (a.id != e.lines.last.account && !(income && a.owed)) a,
          ],
          account,
          (id) => setState(() {
            account = id;
            error = null;
          }),
        ),
        ...detailFields(
          context,
          income: income,
          category: category,
          pick: (c) => setState(() {
            category = c;
            error = null;
          }),
          note: memo,
          typed: typed,
        ),
        space,
        if (problem == null) note(context, effect),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        space,
        FilledButton(
          onPressed: busy ? null : submit,
          child: const Text('Save correction'),
        ),
      ],
    );
  }
}
