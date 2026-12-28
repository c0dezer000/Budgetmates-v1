import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import 'accounts.dart';
import 'data/records.dart';
import 'format.dart';
import 'forms.dart';
import 'style.dart';

/// Every installment plan, what each month needs, and when it all ends.
class InstallmentsSheet extends StatelessWidget {
  final ValueListenable<Records?> live;
  final String Function(int) money;
  final VoidCallback add;
  final ValueChanged<String> open;
  final Tile tile;
  const InstallmentsSheet({
    required this.live,
    required this.money,
    required this.add,
    required this.open,
    required this.tile,
    super.key,
  });
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: live,
    builder: (context, records, _) {
      if (records == null) return const SizedBox();
      final plan = records.plan, now = today();
      final all = loans(plan), months = loanMonths(plan, now);
      final free = debtFree(plan, now);
      return ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(20),
        children: [
          sheetTitle(context, 'Installments'),
          space,
          if (all.isEmpty)
            note(
              context,
              'Add plans you are already paying, like a PayLater or an appliance. Each payment then counts in your limit.',
            )
          else ...[
            heading(money(all.fold(0, (n, l) => n + l.owed)), size: 30),
            note(context, 'left to pay in total'),
            space,
            line(
              'Last payment',
              free == null ? 'Not known yet' : dateLabel(free),
            ),
            space,
            for (final l in all)
              tile(
                Icons.credit_score_outlined,
                3,
                l.account.name,
                [
                  if (l.next case final next?) ...[
                    'Next ${dateLabel(next.day)}',
                    '${l.left.length} left',
                  ] else
                    'No payment dates',
                ].join(' · '),
                l.owed,
                onTap: () => open(l.account.id),
              ),
          ],
          space,
          FilledButton(
            onPressed: add,
            child: const Text('Add an installment plan'),
          ),
          if (months.isNotEmpty) ...[
            space,
            heading('Needed each month', size: 21),
            space,
            panel(context, [
              for (final (i, m) in months.indexed)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      line(monthLabel(m.month), money(m.due)),
                      if (i > 0 && months[i - 1].due > m.due)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: note(
                            context,
                            '${money(months[i - 1].due - m.due)} less than the month before',
                            size: 13,
                          ),
                        ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: line(
                  'From ${monthLabel(months.last.month.addMonths(1))}',
                  money(0),
                ),
              ),
            ]),
          ],
        ],
      );
    },
  );
}

/// One plan: what is left, its dates, and what can be done with it.
class LoanSheet extends StatelessWidget {
  final ValueListenable<Records?> live;
  final String id;
  final String Function(int) money;
  final VoidCallback payOff, fee, balance;
  final ValueChanged<Loan> pay;
  const LoanSheet({
    required this.live,
    required this.id,
    required this.money,
    required this.payOff,
    required this.fee,
    required this.balance,
    required this.pay,
    super.key,
  });
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: live,
    builder: (context, records, _) {
      final plan = records?.plan;
      if (plan == null) return const SizedBox();
      final l = loans(plan).where((l) => l.account.id == id).firstOrNull;
      const shown = 12;
      return ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(20),
        children: [
          sheetTitle(context, plan.account(id)!.name),
          space,
          if (l == null)
            note(context, 'Fully paid. Its payments stay in Activity.')
          else ...[
            heading(money(l.owed), size: 30),
            note(context, 'left to pay'),
            space,
            if (!l.matches) ...[
              note(
                context,
                'The dates below add up to ${money(l.left.fold(0, (n, p) => n + p.left))}, not to what you owe. Check the balance or the dates.',
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: balance,
                child: const Text('Correct the balance'),
              ),
              space,
            ],
            if (l.next != null) ...[
              FilledButton(
                onPressed: () => pay(l),
                child: const Text('Record next payment'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: fee,
                child: const Text('Add a late fee'),
              ),
              const SizedBox(height: 8),
            ],
            if (l.owed > 0)
              OutlinedButton(
                onPressed: payOff,
                child: const Text('I paid it all off early'),
              ),
            space,
            if (l.left.isNotEmpty) heading('Payments left', size: 18),
            for (final p in l.left.take(shown))
              line(
                '${dateLabel(p.due.day)}${p.due.day < today() ? ' · Overdue' : ''}',
                money(p.left),
              ),
            if (l.left.length > shown)
              note(
                context,
                'And ${l.left.length - shown} more, until ${dateLabel(l.end!)}.',
              ),
          ],
        ],
      );
    },
  );
}

/// Adds a plan that is already running.
class LoanForm extends StatefulWidget {
  final SaveRecords save;
  const LoanForm(this.save, {super.key});
  @override
  State<LoanForm> createState() => _LoanFormState();
}

class _LoanFormState extends State<LoanForm> {
  final id = newId();
  final name = TextEditingController(), amount = TextEditingController();
  final count = TextEditingController(), last = TextEditingController();
  Day? first;
  bool busy = false;
  String? error;
  @override
  void dispose() {
    for (final c in [name, amount, count, last]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    final each = parseCentavos(amount.text) ?? 0;
    final times = int.tryParse(count.text.trim()) ?? 0;
    final other = last.text.trim().isEmpty ? null : parseCentavos(last.text);
    final title = name.text.trim(), day = first;
    final wrong = title.isEmpty
        ? 'Enter a name.'
        : each <= 0
        ? 'Enter the amount of each payment.'
        : times < 1 || times > 120
        ? 'Enter 1 to 120 payments left.'
        : last.text.trim().isNotEmpty && (other ?? 0) <= 0
        ? 'Check the last payment.'
        : day == null
        ? 'Choose the next payment date.'
        : null;
    if (wrong != null) return setState(() => error = wrong);
    setState(() => busy = true);
    final ok = await widget.save(
      (now) => now!.copy(
        plan: now.plan.addLoan(
          id,
          title,
          today(),
          first: day!,
          amount: each,
          times: times,
          finalAmount: other,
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
    void typed(String _) => setState(() {});
    final each = parseCentavos(amount.text) ?? 0;
    final times = int.tryParse(count.text.trim()) ?? 0;
    final end = parseCentavos(last.text) ?? each;
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(20),
      children: [
        sheetTitle(context, 'Add an installment plan'),
        space,
        note(
          context,
          'For something you already bought. Enter only what is still left to pay.',
        ),
        space,
        TextField(
          controller: name,
          maxLength: 30,
          decoration: const InputDecoration(labelText: 'Name'),
        ),
        space,
        amountField(amount, 'Each payment', changed: typed),
        space,
        wholeField(count, 'Payments left', changed: typed),
        space,
        amountField(last, 'Last one, if different', changed: typed),
        space,
        dateButton(
          context,
          first,
          'Next payment',
          true,
          (d) => setState(() => first = d),
        ),
        if (each > 0 && times > 0 && times <= 120) ...[
          space,
          line('Left to pay', formatPesos(each * (times - 1) + end)),
        ],
        space,
        if (error != null) ...[
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          space,
        ],
        FilledButton(
          onPressed: busy ? null : submit,
          child: const Text('Save plan'),
        ),
      ],
    );
  }
}
