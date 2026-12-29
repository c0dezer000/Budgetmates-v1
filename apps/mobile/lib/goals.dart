import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import 'data/records.dart';
import 'format.dart';
import 'forms.dart';
import 'style.dart';

List<Goal> openGoals(Records r) => [
  for (final g in r.goals)
    if (!g.removed) g,
];

/// Money that can be set aside today without touching bills or the buffer.
/// Null when the plan cannot say yet.
int? spare(Plan plan) => availableUntilPayday(plan, today()).amount;

/// One goal: what is saved, what is missing, and what to do next.
class GoalSheet extends StatelessWidget {
  final ValueListenable<Records?> live;
  final String id;
  final String Function(int) money;
  final VoidCallback add, take, buy, edit, remove;
  const GoalSheet({
    required this.live,
    required this.id,
    required this.money,
    required this.add,
    required this.take,
    required this.buy,
    required this.edit,
    required this.remove,
    super.key,
  });
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: live,
    builder: (context, records, _) {
      final g = records?.goals.where((g) => g.id == id).firstOrNull;
      if (records == null || g == null || g.removed) return const SizedBox();
      final plan = records.plan, now = today(), saved = plan.savedFor(id);
      final gap = fundingGap(g.target, saved);
      final pace = gap == 0 ? null : saveFirst(plan, now, gap, g.day);
      final done = saved >= g.target ? 1.0 : saved / g.target;
      return ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(20),
        children: [
          sheetTitle(context, g.name),
          space,
          heading(money(saved), size: 30),
          note(context, 'set aside of ${money(g.target)}'),
          space,
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: done,
              minHeight: 10,
              semanticsLabel: 'Saved',
              semanticsValue: '${(done * 100).floor()}%',
            ),
          ),
          space,
          line('Still to save', money(gap)),
          line('Target date', dateLabel(g.day)),
          if (pace != null)
            line(
              pace.paydays == 1
                  ? 'Needed on 1 payday'
                  : 'Needed on each of ${pace.paydays} paydays',
              money(pace.each),
            )
          else if (gap > 0)
            note(
              context,
              g.day <= now
                  ? 'The target date has passed. Choose a new one.'
                  : 'No payday with an amount comes before the target date.',
            ),
          space,
          if (gap > 0) ...[
            FilledButton(onPressed: add, child: const Text('Set money aside')),
            const SizedBox(height: 8),
          ],
          OutlinedButton(
            onPressed: buy,
            child: const Text('Compare ways to buy'),
          ),
          const SizedBox(height: 8),
          if (saved > 0) ...[
            OutlinedButton(
              onPressed: take,
              child: const Text('Take money back'),
            ),
            const SizedBox(height: 8),
          ],
          OutlinedButton(onPressed: edit, child: const Text('Edit goal')),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: remove, child: const Text('Remove goal')),
          space,
          note(
            context,
            'Money set aside stays in your own bank or wallet. Budgetmates only leaves it out of your spending limit.',
          ),
        ],
      );
    },
  );
}

/// Adds a goal that starts from [name] and [target], or edits [old].
class GoalForm extends StatefulWidget {
  final SaveRecords save;
  final Goal? old;
  final String? name, about;
  final int? target;
  final Day? day;
  const GoalForm(
    this.save, {
    this.old,
    this.name,
    this.target,
    this.day,
    this.about,
    super.key,
  });
  @override
  State<GoalForm> createState() => _GoalFormState();
}

class _GoalFormState extends State<GoalForm> {
  late final old = widget.old;
  final id = newId();
  late final name = TextEditingController(text: old?.name ?? widget.name);
  late final target = TextEditingController(
    text: switch (old?.target ?? widget.target) {
      final int n => plainPesos(n),
      null => '',
    },
  );
  late Day? day = old?.day ?? widget.day;
  bool busy = false;
  String? error;
  @override
  void dispose() {
    name.dispose();
    target.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final n = parseCentavos(target.text), title = name.text.trim();
    final on = day;
    if (title.isEmpty || n == null || n <= 0 || on == null) {
      return setState(
        () => error = 'Enter a name, a positive target and a date.',
      );
    }
    setState(() => busy = true);
    final ok = await widget.save((now) {
      final next = Goal(old?.id ?? id, title, n, on);
      final known = now!.goals.any((g) => g.id == next.id);
      return now.copy(
        goals: [
          for (final g in now.goals) g.id == next.id && !g.removed ? next : g,
          if (!known) next,
        ],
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
  Widget build(BuildContext context) => ListView(
    shrinkWrap: true,
    padding: const EdgeInsets.all(20),
    children: [
      sheetTitle(context, old == null ? 'New savings goal' : 'Edit goal'),
      space,
      if (widget.about != null) ...[note(context, widget.about!), space],
      TextField(
        controller: name,
        maxLength: 50,
        decoration: const InputDecoration(labelText: 'Name'),
      ),
      space,
      amountField(target, 'Target'),
      space,
      dateButton(
        context,
        day,
        'Target date',
        true,
        (d) => setState(() => day = d),
      ),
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
        child: Text(old == null ? 'Save goal' : 'Save changes'),
      ),
    ],
  );
}

/// Tries one amount per payday on every goal. Only the order is saved.
class TogetherSheet extends StatefulWidget {
  final ValueListenable<Records?> live;
  final String Function(int) money;
  final SaveRecords save;
  const TogetherSheet(this.live, this.money, this.save, {super.key});
  @override
  State<TogetherSheet> createState() => _TogetherState();
}

class _TogetherState extends State<TogetherSheet> {
  final each = TextEditingController();
  bool together = false;
  @override
  void dispose() {
    each.dispose();
    super.dispose();
  }

  /// Moves a goal one place up among the open ones.
  void up(String id) => widget.save((now) {
    final all = [...now!.goals];
    final at = all.indexWhere((g) => g.id == id);
    final above = all.lastIndexWhere((g) => !g.removed, at - 1);
    if (at < 1 || above < 0) return now;
    all.insert(above, all.removeAt(at));
    return now.copy(goals: all);
  });

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: widget.live,
    builder: (context, records, _) {
      if (records == null) return const SizedBox();
      final plan = records.plan, now = today(), goals = openGoals(records);
      final gaps = [
        for (final g in goals) fundingGap(g.target, plan.savedFor(g.id)),
      ];
      final amount = parseCentavos(each.text) ?? 0;
      final days = amount <= 0
          ? null
          : finishDays(plan, now, gaps, amount, together: together);
      return ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(20),
        children: [
          sheetTitle(context, 'Plan goals together'),
          space,
          note(context, 'See when each goal is reached. No money is moved.'),
          space,
          amountField(
            each,
            'Save on every payday',
            changed: (_) => setState(() {}),
          ),
          space,
          Wrap(
            spacing: 8,
            children: [
              for (final (label, value) in const [
                ('One after another', false),
                ('All together', true),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: together == value,
                  onSelected: (_) => setState(() => together = value),
                ),
            ],
          ),
          space,
          for (final (i, g) in goals.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: panel(context, [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            heading('${i + 1}. ${g.name}', size: 16),
                            const SizedBox(height: 4),
                            note(
                              context,
                              '${widget.money(gaps[i])} to go · wanted by ${dateLabel(g.day)}',
                              size: 13,
                            ),
                            if (days != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                switch (days[i]) {
                                  null => 'Not reached within 10 years',
                                  final d when gaps[i] == 0 || d <= now =>
                                    'Already reached',
                                  final d when d > g.day =>
                                    'Reached ${dateLabel(d)}, later than wanted',
                                  final d => 'Reached ${dateLabel(d)}',
                                },
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (i > 0)
                        IconButton(
                          tooltip: 'Move ${g.name} up',
                          onPressed: () => up(g.id),
                          icon: const Icon(Icons.arrow_upward_rounded),
                        ),
                    ],
                  ),
                ),
              ]),
            ),
          space,
          note(
            context,
            'Uses regular pay with an amount. It does not check whether you can spare this much. Safe to spend shows that.',
          ),
        ],
      );
    },
  );
}
