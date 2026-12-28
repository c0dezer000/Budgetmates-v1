import 'package:material_ui/material_ui.dart';

import 'budget.dart';
import 'style.dart';

typedef SavePlan = Future<bool> Function(Budget? plan);

class Setup extends StatefulWidget {
  final Budget? current;
  final SavePlan save;
  const Setup(this.save, {this.current, super.key});
  @override
  State<Setup> createState() => _SetupState();
}

class _SetupState extends State<Setup> {
  late final old = widget.current;
  late final name = TextEditingController(text: old?.name);
  late final balance = TextEditingController();
  late final buffer = TextEditingController(
    text: old == null ? '' : (old!.buffer / 100).toStringAsFixed(2),
  );
  late DateTime? date = old?.payday;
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
        amount = old?.opening ?? cents(balance.text),
        reserve = cents(buffer.text);
    if (n.isEmpty ||
        amount == null ||
        reserve == null ||
        date == null ||
        !date!.isAfter(today())) {
      setState(
        () => error = 'Enter your name, valid amounts and a future payday. Use 0 for no buffer.',
      );
      return;
    }
    setState(() => saving = true);
    final ok = await widget.save(
      Budget(n, amount, reserve, date!, old?.items ?? []),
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
  DateTime? date,
  String label,
  bool future,
  ValueChanged<DateTime> pick,
) {
  final first = today().add(Duration(days: future ? 1 : 0));
  return OutlinedButton.icon(
    icon: const Icon(Icons.calendar_today_outlined),
    label: Text('$label · ${date == null ? "Choose date" : dateLabel(date)}'),
    onPressed: () async {
      final d = await showDatePicker(
        context: context,
        initialDate: date == null || date.isBefore(first) ? first : date,
        firstDate: first,
        lastDate: DateTime(first.year + 50),
      );
      if (d != null && context.mounted) pick(d);
    },
  );
}

class EntryForm extends StatefulWidget {
  final Budget plan;
  final Kind? kind;
  final SavePlan save;
  const EntryForm(this.plan, this.kind, this.save, {super.key});
  @override
  State<EntryForm> createState() => _EntryState();
}

class _EntryState extends State<EntryForm> {
  final title = TextEditingController(), amount = TextEditingController();
  DateTime? date;
  bool busy = false;
  String? error;
  @override
  void dispose() {
    title.dispose();
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.kind, b = widget.plan;
    final scheduled = k == Kind.bill || k == Kind.goal;
    final price = cents(amount.text);
    final after = b.room - (price ?? 0);
    final low = b.breach(price ?? 0, today());
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(20),
      children: [
        heading(
          k == null
              ? 'Can I afford it?'
              : k == Kind.goal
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
          k == Kind.goal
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
            k == Kind.bill ? 'Due' : 'Target date',
            k == Kind.goal,
            (d) => setState(() => date = d),
          ),
        if (k == Kind.goal)
          note(
            context,
            'Planning only. This target does not move or reserve cash.',
          ),
        if (k == null) ...[
          note(
            context,
            'Immediate cash purchase · before ${dateLabel(b.payday)}. Includes only entered bills. No money moves.',
          ),
          space,
          if (price != null && price > 0 && !b.expired(today())) ...[
            heading(
              after < 0
                  ? '${b.buffer == 0 ? 'Cash short' : 'Buffer gap'} ${peso(-after)}'
                  : '${peso(after)} left to spend',
            ),
            if (low != null)
              Text(
                b.buffer == 0
                    ? 'Cash first runs out on ${dateLabel(low)}'
                    : 'First below buffer on ${dateLabel(low)}',
              ),
            space,
            line('Lowest cash', peso(b.lowest - price)),
            line('Buffer', peso(b.buffer)),
            line('Available before purchase', peso(b.room < 0 ? 0 : b.room)),
          ] else if (b.expired(today()))
            const Text('Update your payday in settings first.')
          else if (amount.text.isNotEmpty)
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
                  final price = cents(amount.text);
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
                    b.add(Item(k, title.text.trim(), price, date ?? today())),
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
