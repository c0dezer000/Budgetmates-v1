import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import 'data/records.dart';
import 'format.dart';
import 'forms.dart';
import 'style.dart';

/// One part of a complete plan. Every one of them can wait.
enum SetupStep {
  pay('Pay amounts', 'So the forecast can look past payday'),
  bills('Bills', 'Your limit leaves out any bill you have not added'),
  accounts('Accounts', 'Banks, e-wallets, savings and cards'),
  goal('A goal', 'Something you are saving for'),
  reminders('Bill reminders', 'So no due date is missed'),
  backup('A backup', 'Your plan is only on this phone');

  final String label, why;
  const SetupStep(this.label, this.why);

  bool done(Records r) => switch (this) {
    pay => r.plan.schedules.any((s) => s.flow == Flow.income),
    bills => r.plan.schedules.any((s) => s.flow == Flow.bill),
    accounts => r.plan.accounts.any((a) => !a.isGoal && a.id != Account.main),
    goal => r.goals.any((g) => !g.removed),
    reminders => r.prefs.remind.isNotEmpty,
    backup => r.prefs.backedUp != null,
  };
}

int stepsDone(Records r) => SetupStep.values.where((s) => s.done(r)).length;

/// Whether Home still offers the checklist.
bool showsChecklist(Records r) =>
    r.prefs.checklist && stepsDone(r) < SetupStep.values.length;

/// The first forecast, what is missing from it, and what to add next.
class ChecklistSheet extends StatelessWidget {
  final ValueListenable<Records?> live;
  final String Function(int) money;
  final void Function(SetupStep) open;
  final SaveRecords save;
  const ChecklistSheet({
    required this.live,
    required this.money,
    required this.open,
    required this.save,
    super.key,
  });
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: live,
    builder: (context, records, _) {
      if (records == null) return const SizedBox();
      final a = availableUntilPayday(records.plan, today());
      final short = a.cashShort ?? 0, gap = a.bufferGap ?? 0;
      return ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(20),
        children: [
          sheetTitle(context, 'Your plan so far'),
          space,
          if (a.missing.isNotEmpty)
            note(
              context,
              'Not ready yet. Still missing: ${a.missing.join(', ')}.',
            )
          else ...[
            line(
              short > 0
                  ? 'Cash short'
                  : gap > 0
                  ? 'Buffer gap'
                  : 'Safe to spend',
              money(
                short > 0
                    ? short
                    : gap > 0
                    ? gap
                    : a.amount!,
              ),
            ),
            line('Until', dateLabel(a.payday!)),
          ],
          space,
          for (final s in SetupStep.values)
            if (s.done(records))
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.check_circle_rounded,
                  color: Theme.of(context).colorScheme.primary,
                  semanticLabel: 'Done',
                ),
                title: Text(s.label),
              )
            else
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.circle_outlined,
                  semanticLabel: 'Not done',
                ),
                title: Text(s.label),
                subtitle: Text(s.why),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => open(s),
              ),
          space,
          note(
            context,
            'You can skip any of these. Only you can see this plan. It stays on this phone and nothing is shared.',
          ),
          if (showsChecklist(records)) ...[
            space,
            OutlinedButton(
              onPressed: () async {
                final ok = await save(
                  (now) => now!.copy(prefs: now.prefs.copy(checklist: false)),
                );
                if (ok && context.mounted) closeSheet(context);
              },
              child: const Text('Hide from Home'),
            ),
          ],
        ],
      );
    },
  );
}
