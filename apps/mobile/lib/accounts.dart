import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import 'data/records.dart';
import 'format.dart';
import 'forms.dart';
import 'style.dart';

/// How a list row is drawn. The app shell owns the look.
typedef Tile = Widget Function(
  IconData icon,
  int color,
  String title,
  String detail,
  int? amount, {
  VoidCallback? onTap,
});

IconData accountIcon(AccountKind k) => switch (k) {
  AccountKind.cash => Icons.payments_outlined,
  AccountKind.bank => Icons.account_balance_outlined,
  AccountKind.wallet => Icons.smartphone_outlined,
  AccountKind.savings => Icons.savings_outlined,
  AccountKind.credit => Icons.credit_card_outlined,
};

String accountName(Account a) =>
    a.digits == null ? a.name : '${a.name} ··${a.digits}';

/// What the amount of an account means.
String accountUse(Account a) => a.owed
    ? 'You owe'
    : a.spendable
    ? 'Free to spend'
    : 'Set aside';

/// The accounts money can come from or go to. Money for a goal moves only
/// through that goal.
List<Account> openAccounts(
  Plan plan, {
  bool debts = true,
  bool goals = false,
}) => [
  for (final a in plan.accounts)
    if (!a.archived && (debts || !a.owed) && (goals || !a.isGoal)) a,
];

/// Lets the person choose an account. Empty while there is only one.
List<Widget> accountChips(
  String label,
  List<Account> all,
  String chosen,
  ValueChanged<String> pick,
) => [
  if (all.length > 1) ...[
    heading(label, size: 18),
    const SizedBox(height: 8),
    Wrap(
      spacing: 8,
      children: [
        for (final a in all)
          ChoiceChip(
            label: Text(accountName(a)),
            selected: chosen == a.id,
            onSelected: (_) => pick(a.id),
          ),
      ],
    ),
    space,
  ],
];

/// Every account and what is left after debt.
class AccountsSheet extends StatelessWidget {
  final ValueListenable<Records?> live;
  final String Function(int) money;
  final Tile tile;
  final VoidCallback add, move;
  final void Function(String id) open;
  const AccountsSheet({
    required this.live,
    required this.money,
    required this.tile,
    required this.add,
    required this.move,
    required this.open,
    super.key,
  });
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: live,
    builder: (context, records, _) {
      if (records == null) return const SizedBox();
      final plan = records.plan, worth = plan.netWorth;
      Widget row(Account a) => tile(
        accountIcon(a.kind),
        a.owed
            ? 1
            : a.spendable
            ? 0
            : 2,
        accountName(a),
        '${a.kind.label} · ${accountUse(a)}',
        a.owed ? -plan.balanceOf(a.id)! : plan.balanceOf(a.id)!,
        onTap: () => open(a.id),
      );
      final old = [
        for (final a in plan.accounts)
          if (a.archived) a,
      ];
      return ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(20),
        children: [
          sheetTitle(context, 'Accounts'),
          space,
          line('Free to spend', money(worth.liquid!)),
          line('Set aside', money(worth.saved)),
          line('You owe', money(worth.owed)),
          line('Net worth', money(worth.total!)),
          space,
          ...openAccounts(plan, goals: true).map(row),
          space,
          FilledButton(onPressed: add, child: const Text('Add account')),
          if (openAccounts(plan).length > 1) ...[
            const SizedBox(height: 8),
            OutlinedButton(onPressed: move, child: const Text('Move money')),
          ],
          space,
          note(
            context,
            'Only “Free to spend” counts in your limit. A credit limit is never counted. Budgetmates does not connect to your bank.',
          ),
          if (old.isNotEmpty) ...[
            space,
            heading('Archived', size: 18),
            space,
            ...old.map(row),
          ],
        ],
      );
    },
  );
}

/// One account with its history.
class AccountSheet extends StatefulWidget {
  final ValueListenable<Records?> live;
  final String id;
  final String Function(int) money;
  final Widget Function(Entry) entry;
  final VoidCallback move, correct, edit, archive;
  const AccountSheet({
    required this.live,
    required this.id,
    required this.money,
    required this.entry,
    required this.move,
    required this.correct,
    required this.edit,
    required this.archive,
    super.key,
  });
  @override
  State<AccountSheet> createState() => _AccountSheetState();
}

class _AccountSheetState extends State<AccountSheet> {
  static const _page = 50;
  int count = _page;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: widget.live,
    builder: (context, records, _) {
      final plan = records?.plan, a = plan?.account(widget.id);
      if (plan == null || a == null) return const SizedBox();
      final balance = plan.balanceOf(a.id)!;
      final history = [
        for (final e in plan.journal.entries.reversed)
          if (e.on(a.id) != 0) e,
      ];
      final unpaid =
          a.owed &&
          balance < 0 &&
          !nextDue(
            plan,
            today(),
          ).any((e) => plan.occurrence(e.id)!.schedule.pays == a.id);
      final stuck = plan.archiveProblem(a.id);
      return ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(20),
        children: [
          sheetTitle(context, accountName(a)),
          space,
          heading(widget.money(a.owed ? -balance : balance), size: 30),
          note(context, '${a.kind.label} · ${accountUse(a)}'),
          if (unpaid) ...[
            space,
            note(
              context,
              'No bill in Planner pays this yet, so your spending limit does not include it. Add the bill and choose this account.',
            ),
          ],
          space,
          if (!a.archived) ...[
            if (openAccounts(plan).length > 1) ...[
              FilledButton(
                onPressed: widget.move,
                child: const Text('Move money'),
              ),
              const SizedBox(height: 8),
            ],
            OutlinedButton(
              onPressed: widget.correct,
              child: const Text('Correct balance'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: widget.edit,
              child: const Text('Edit name'),
            ),
            const SizedBox(height: 8),
          ],
          if (a.isGoal)
            note(context, 'This held the money of a goal that is closed.')
          else if (a.archived)
            OutlinedButton(
              onPressed: widget.archive,
              child: const Text('Bring back'),
            )
          else if (stuck == null)
            OutlinedButton(
              onPressed: widget.archive,
              child: const Text('Archive'),
            )
          else if (a.id != Account.main)
            note(context, 'Archive: $stuck'),
          space,
          heading('History', size: 18),
          space,
          if (a.id == Account.main) ...[
            line('Cash at setup', widget.money(plan.opening!)),
            const SizedBox(height: 8),
          ],
          if (history.isEmpty)
            note(context, 'Nothing recorded yet.')
          else
            ...history.take(count).map(widget.entry),
          if (history.length > count)
            OutlinedButton(
              onPressed: () => setState(() => count += _page),
              child: const Text('Show older'),
            ),
        ],
      );
    },
  );
}

/// Adds an account, or changes the name of [old].
class AccountForm extends StatefulWidget {
  final Plan plan;
  final Account? old;
  final SaveRecords save;
  const AccountForm(this.plan, this.save, {this.old, super.key});
  @override
  State<AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends State<AccountForm> {
  late final old = widget.old;
  late final name = TextEditingController(text: old?.name);
  late final digits = TextEditingController(text: old?.digits);
  final balance = TextEditingController();
  final id = newId();
  AccountKind kind = AccountKind.bank;
  bool aside = false;
  late bool? counted = _usually;
  bool busy = false;
  String? error;
  @override
  void dispose() {
    name.dispose();
    digits.dispose();
    balance.dispose();
    super.dispose();
  }

  bool get owed => kind == AccountKind.credit;

  /// Setup asks to leave savings out, so only those have a safe first guess.
  bool? get _usually => kind == AccountKind.savings ? false : null;

  Account get account => Account.make(
    id,
    name.text.trim(),
    kind,
    setAside: aside,
    digits: digits.text.trim().isEmpty ? null : digits.text.trim(),
  );

  String? get problem {
    final last = digits.text.trim(), typed = balance.text.trim();
    if (name.text.trim().isEmpty) return 'Enter a name.';
    if (last.isNotEmpty && !RegExp(r'^\d{1,4}$').hasMatch(last)) {
      return 'Enter only the last 4 digits, or leave it empty.';
    }
    if (old != null) return null;
    final n = parseCentavos(typed), main = widget.plan.balanceOf(Account.main)!;
    if (n == null) return 'Enter an amount. Use 0 for none.';
    if (owed || n == 0) return null;
    if (counted == null) {
      return 'Choose whether this money is already in your cash.';
    }
    if (counted! && n > main) {
      return 'Your cash is ${formatPesos(main)}, so it cannot include this much.';
    }
    return null;
  }

  Future<void> submit() async {
    final wrong = problem;
    if (wrong != null) return setState(() => error = wrong);
    setState(() => busy = true);
    final ok = await widget.save((now) {
      final plan = now!.plan;
      return now.copy(
        plan: old == null
            ? plan.addAccount(
                account,
                today(),
                balance: parseCentavos(balance.text)!,
                counted: !owed && (counted ?? false),
              )
            : plan.rename(old!.id, name.text, digits: account.digits),
      );
    });
    if (!mounted) return;
    if (ok) return closeSheet(context);
    setState(() {
      busy = false;
      error = 'Could not save. Please retry.';
    });
  }

  @override
  Widget build(BuildContext context) {
    void change(VoidCallback what) => setState(() {
      what();
      error = null;
    });
    final n = parseCentavos(balance.text) ?? 0;
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(20),
      children: [
        sheetTitle(context, old == null ? 'Add account' : 'Edit account'),
        space,
        if (old == null) ...[
          Wrap(
            spacing: 8,
            children: [
              for (final k in AccountKind.values)
                ChoiceChip(
                  label: Text(k.label),
                  selected: kind == k,
                  onSelected: (_) => change(() {
                    kind = k;
                    aside = k == AccountKind.savings;
                    counted = _usually;
                  }),
                ),
            ],
          ),
          space,
        ],
        TextField(
          controller: name,
          maxLength: 30,
          decoration: const InputDecoration(labelText: 'Name'),
        ),
        const SizedBox(height: 8),
        wholeField(digits, 'Last 4 digits (optional)'),
        const SizedBox(height: 8),
        note(context, 'Never type a full account number or a password here.'),
        if (old == null) ...[
          space,
          amountField(
            balance,
            owed ? 'You owe today' : 'Balance today',
            changed: (_) => change(() {}),
          ),
          if (!owed && kind != AccountKind.savings)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Set aside, do not count as cash'),
              value: aside,
              onChanged: (v) => change(() => aside = v),
            ),
          if (!owed && n > 0) ...[
            space,
            heading('Is this money already in your cash?', size: 18),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final (label, value) in const [
                  ('Yes, already counted', true),
                  ('No, not counted yet', false),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: counted == value,
                    onSelected: (_) => change(() => counted = value),
                  ),
              ],
            ),
            if (counted != null) ...[
              const SizedBox(height: 8),
              note(context, switch ((counted!, aside)) {
                (true, false) =>
                  'It moves out of your main cash. Your total stays the same.',
                (true, true) => 'It moves out of your cash, so your spending limit goes down.',
                (false, false) =>
                  'It is added, so your cash goes up by ${formatPesos(n)}.',
                (false, true) => 'Your spending limit stays the same.',
              }),
            ],
          ],
          if (owed) ...[
            space,
            note(
              context,
              'This never adds to your cash. Add its bill in Planner so that your limit includes it.',
            ),
          ],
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
          child: Text(old == null ? 'Save account' : 'Save changes'),
        ),
      ],
    );
  }
}

/// Records money moved between two accounts. The app moves nothing itself.
class TransferForm extends StatefulWidget {
  final Plan plan;
  final String? from;
  final SaveRecords save;
  const TransferForm(this.plan, this.save, {this.from, super.key});
  @override
  State<TransferForm> createState() => _TransferState();
}

class _TransferState extends State<TransferForm> {
  final amount = TextEditingController(), id = newId();
  late final all = openAccounts(widget.plan);
  late String from = widget.from ?? Account.main;
  late String to = all.firstWhere((a) => a.id != from).id;
  Day day = today();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final n = parseCentavos(amount.text);
    if (n == null || n <= 0) {
      return setState(() => error = 'Enter a positive amount.');
    }
    setState(() => busy = true);
    final ok = await widget.save(
      (now) => now!.copy(plan: now.plan.transfer(id, day, from, to, n)),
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
    final n = parseCentavos(amount.text) ?? 0;
    final out = widget.plan.account(from)!, into = widget.plan.account(to)!;
    final change = (into.spendable ? n : 0) - (out.spendable ? n : 0);
    final low = !out.owed && widget.plan.balanceOf(from)! < n;
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(20),
      children: [
        sheetTitle(context, 'Move money'),
        space,
        note(
          context,
          'Record a move you already made. Budgetmates does not move real money.',
        ),
        space,
        ...accountChips(
          'From',
          all,
          from,
          (id) => setState(() {
            if (id == to) to = from;
            from = id;
          }),
        ),
        ...accountChips(
          'To',
          [
            for (final a in all)
              if (a.id != from) a,
          ],
          to,
          (id) => setState(() => to = id),
        ),
        if (all.length == 2) ...[line('To', accountName(into)), space],
        amountField(amount, 'Amount', changed: (_) => setState(() {})),
        space,
        dateButton(
          context,
          day,
          'Date',
          false,
          (d) => setState(() => day = d),
          past: true,
        ),
        space,
        if (n > 0)
          note(
            context,
            [
              if (change == 0)
                'Your cash total stays the same.'
              else
                'Your cash goes ${change > 0 ? 'up' : 'down'} by ${formatPesos(n)}.',
              if (into.owed) 'You will owe less.',
              if (out.owed) 'You will owe more.',
              if (low)
                '${accountName(out)} would go below ₱0. Check its balance first.',
            ].join(' '),
          ),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        space,
        FilledButton(
          onPressed: busy ? null : submit,
          child: const Text('Save move'),
        ),
      ],
    );
  }
}
