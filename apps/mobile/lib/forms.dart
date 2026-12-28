import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import 'data/records.dart';
import 'format.dart';
import 'style.dart';

typedef SaveRecords = Future<bool> Function(Records next);

/// What a form adds.
enum Adding { expense, income, bill, goal }

class Setup extends StatefulWidget {
  final Records? current;
  final SaveRecords save;
  const Setup(this.save, {this.current, super.key});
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
  late bool welcome = old == null;
  bool saving = false;
  String? error;
  @override
  void dispose() {
    name.dispose();
    balance.dispose();
    buffer.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final n = name.text.trim(),
        amount = old?.plan.opening ?? parseCentavos(balance.text),
        reserve = parseCentavos(buffer.text);
    if (n.isEmpty ||
        amount == null ||
        reserve == null ||
        date == null ||
        date! <= today()) {
      setState(
        () => error = 'Enter your name, valid amounts and a future payday. Use 0 for no buffer.',
      );
      return;
    }
    setState(() => saving = true);
    final ok = await widget.save(
      old?.copy(
            name: n,
            plan: old!.plan.withSettings(buffer: reserve, nextPayday: date),
          ) ??
          Records(n, Plan(opening: amount, buffer: reserve, nextPayday: date)),
    );
    if (!mounted) return;
    setState(() => saving = false);
    if (ok && old != null) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(22),
    children: [
      if (welcome) ...[
        const Brand(),
        const SizedBox(height: 26),
        const Horizon(),
        const SizedBox(height: 28),
        heading('Know what you can spend.', size: 36),
        space,
        note(
          context,
          'Plan around payday, protect your bills and see how a purchase fits before you buy it.',
        ),
        const SizedBox(height: 26),
        FilledButton.icon(
          onPressed: () => setState(() => welcome = false),
          icon: const Icon(Icons.arrow_forward_rounded),
          label: const Text('Set up my budget'),
        ),
        space,
        note(context, 'Personal plan  ·  PHP  ·  Saved on this device'),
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
        heading(old == null ? 'Start with today' : 'Plan settings', size: 29),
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
      ],
    ],
  );
}

Widget amountField(
  TextEditingController text,
  String label, {
  ValueChanged<String>? changed,
}) => TextField(
  controller: text,
  keyboardType: const TextInputType.numberWithOptions(decimal: true),
  onChanged: changed,
  decoration: InputDecoration(
    labelText: label,
    prefixText: '₱ ',
    hintText: '0.00',
  ),
);
Widget dateButton(
  BuildContext context,
  Day? date,
  String label,
  bool future,
  ValueChanged<Day> pick,
) {
  final first = today() + (future ? 1 : 0);
  DateTime shown(Day d) => DateTime(d.year, d.month, d.dayOfMonth);
  return OutlinedButton.icon(
    icon: const Icon(Icons.calendar_today_outlined),
    label: Text('$label · ${date == null ? "Choose date" : dateLabel(date)}'),
    onPressed: () async {
      final d = await showDatePicker(
        context: context,
        initialDate: shown(date == null || date < first ? first : date),
        firstDate: shown(first),
        lastDate: DateTime(first.year + 50),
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
  const EntryForm(this.records, this.kind, this.save, {super.key});
  @override
  State<EntryForm> createState() => _EntryState();
}

class _EntryState extends State<EntryForm> {
  final title = TextEditingController(), amount = TextEditingController();
  final id = newId();
  Day? date;
  bool busy = false;
  String? error;
  @override
  void dispose() {
    title.dispose();
    amount.dispose();
    super.dispose();
  }

  Records adding(Adding k, String name, int amount) {
    final r = widget.records, plan = r.plan;
    return switch (k) {
      Adding.expense => r.copy(plan: plan.spend(id, today(), name, amount)),
      Adding.income => r.copy(plan: plan.receive(id, today(), name, amount)),
      Adding.bill => r.copy(
        plan: plan.addSchedule(
          Schedule(
            id: id,
            name: name,
            flow: Flow.bill,
            amount: amount,
            first: date!,
          ),
        ),
      ),
      Adding.goal => r.copy(goals: [...r.goals, Goal(id, name, amount, date!)]),
    };
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.kind, plan = widget.records.plan, now = today();
    final scheduled = k == Adding.bill || k == Adding.goal;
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
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(20),
      children: [
        heading(
          k == null
              ? 'Can I afford it?'
              : k == Adding.goal
              ? 'New savings goal'
              : 'Add ${k.name}',
        ),
        space,
        if (k != null) ...[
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
        if (scheduled)
          dateButton(
            context,
            date,
            k == Adding.bill ? 'Due' : 'Target date',
            k == Adding.goal,
            (d) => setState(() => date = d),
          ),
        if (k == Adding.goal)
          note(
            context,
            'Planning only. This target does not move or reserve cash.',
          ),
        if (k == null) ...[
          note(
            context,
            'Immediate cash purchase${before.payday == null ? '' : ' · before ${dateLabel(before.payday!)}'}. Includes only entered bills. No money moves.',
          ),
          space,
          if (before.window == null)
            const Text('Update your payday in settings first.')
          else if (tried?.window case final window?) ...[
            heading(
              tried!.bufferGap! > 0
                  ? '${noBuffer ? 'Cash short' : 'Buffer gap'} ${formatPesos(tried.bufferGap!)}'
                  : '${formatPesos(tried.amount!)} left to spend',
            ),
            if (window.firstBelowBuffer case final low?)
              Text(
                noBuffer
                    ? 'Cash first runs out on ${dateLabel(low)}'
                    : 'First below buffer on ${dateLabel(low)}',
              ),
            space,
            line('Lowest cash', formatPesos(window.lowest)),
            line('Buffer', formatPesos(plan.buffer!)),
            line('Available before purchase', formatPesos(before.amount!)),
          ] else if (amount.text.isNotEmpty)
            const Text('Enter a positive price with up to two decimal places.'),
        ],
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        space,
        FilledButton(
          onPressed: busy
              ? null
              : () async {
                  if (k == null) {
                    Navigator.pop(context);
                    return;
                  }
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
                  setState(() => busy = true);
                  final ok = await widget.save(
                    adding(k, title.text.trim(), price),
                  );
                  if (!context.mounted) return;
                  if (ok) {
                    Navigator.pop(context);
                  } else {
                    setState(() {
                      busy = false;
                      error = 'Could not save. Please retry.';
                    });
                  }
                },
          child: Text(k == null ? 'Close preview' : 'Save ${k.name}'),
        ),
      ],
    );
  }
}
