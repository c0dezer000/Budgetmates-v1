import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import 'data/records.dart';
import 'format.dart';
import 'forms.dart';
import 'goals.dart';
import 'style.dart';

/// Looks further ahead and tries bad news. Nothing here is saved.
class WhatIfSheet extends StatefulWidget {
  final ValueListenable<Records?> live;
  final String Function(int) money;

  /// Opens a bill to change its date, or a goal to take money back.
  final ValueChanged<Occurrence> move;
  final ValueChanged<String> goal;
  const WhatIfSheet({
    required this.live,
    required this.money,
    required this.move,
    required this.goal,
    super.key,
  });
  @override
  State<WhatIfSheet> createState() => _WhatIfState();
}

class _WhatIfState extends State<WhatIfSheet> {
  int days = 30, lessPay = 0, payLate = 0, moreBills = 0;
  Day? until;
  final emergency = TextEditingController();
  @override
  void dispose() {
    emergency.dispose();
    super.dispose();
  }

  Widget pick(
    String title,
    List<(String, int)> all,
    int now,
    ValueChanged<int> then,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      heading(title, size: 16),
      const SizedBox(height: 4),
      Wrap(
        spacing: 8,
        children: [
          for (final (label, value) in all)
            ChoiceChip(
              label: Text(label),
              selected: now == value,
              onSelected: (_) => setState(() => then(value)),
            ),
        ],
      ),
      const SizedBox(height: 12),
    ],
  );

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: widget.live,
    builder: (context, records, _) {
      if (records == null) return const SizedBox();
      final plan = records.plan, now = today();
      final typed = emergency.text.trim();
      final need = typed.isEmpty ? 0 : parseCentavos(typed);
      final w = WhatIf(
        lessPay: lessPay,
        payLate: payLate,
        moreBills: moreBills,
        emergency: need ?? 0,
      );
      final end = days == 0 && until != null
          ? until!
          : days == 365
          ? now.addMonths(12)
          : now + (days == 0 ? 30 : days);
      final tried = tryOut(plan, now, end, w), f = tried.forecast;
      return ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(20),
        children: [
          sheetTitle(context, 'What if?'),
          space,
          note(context, 'Try changes safely. Your plan stays the same.'),
          space,
          pick(
            'Look ahead',
            const [
              ('30 days', 30),
              ('90 days', 90),
              ('12 months', 365),
              ('Other', 0),
            ],
            days,
            (v) => days = v,
          ),
          if (days == 0) ...[
            dateButton(
              context,
              until,
              'Until',
              true,
              (d) => setState(() => until = d),
            ),
            space,
          ],
          pick(
            'Pay is lower',
            const [('No', 0), ('10%', 10), ('25%', 25), ('50%', 50)],
            lessPay,
            (v) => lessPay = v,
          ),
          pick(
            'Next pay is late',
            const [('No', 0), ('3 days', 3), ('7 days', 7), ('14 days', 14)],
            payLate,
            (v) => payLate = v,
          ),
          pick(
            'Bills are higher',
            const [('No', 0), ('10%', 10), ('20%', 20), ('30%', 30)],
            moreBills,
            (v) => moreBills = v,
          ),
          amountField(
            emergency,
            'Emergency today (optional)',
            changed: (_) => setState(() {}),
          ),
          space,
          if (need == null)
            note(context, 'Check the emergency amount.')
          else if (f == null)
            note(
              context,
              'Still missing in your plan: ${tried.missing.join(', ')}.',
            )
          else
            ...result(records, f, w),
        ],
      );
    },
  );

  List<Widget> result(Records records, Forecast f, WhatIf w) {
    final money = widget.money, plan = records.plan;
    final usual = tryOut(plan, f.today, f.end, const WhatIf()).forecast!;
    final dip = f.dips.firstOrNull, short = f.firstShort;
    final error = Theme.of(context).colorScheme.error;
    return [
      panel(context, [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              heading('Until ${dateLabel(f.end)}', size: 18),
              const SizedBox(height: 8),
              Text(
                dip == null
                    ? 'Your bills and buffer stay covered.'
                    : [
                        if (f.buffer > 0)
                          'Below your buffer from ${dateLabel(dip.start)}.',
                        if (short != null)
                          'Cash runs out on ${dateLabel(short)}.',
                      ].join(' '),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: dip == null
                      ? Theme.of(context).colorScheme.primary
                      : error,
                ),
              ),
              line('Lowest cash · ${dateLabel(f.lowestDay)}', money(f.lowest)),
              if (w.changes) line('Without these changes', money(usual.lowest)),
              line('Cash on the last day', money(f.closing)),
              if (w.changes)
                line('Without these changes', money(usual.closing)),
            ],
          ),
        ),
      ]),
      space,
      if (dip != null) ...recovery(records, f),
      note(
        context,
        'Assumes later pay arrives on time. Installments stay the same when bills are higher. Only entered bills count.',
      ),
    ];
  }

  /// What would bring the plan back to safe.
  List<Widget> recovery(Records records, Forecast f) {
    final money = widget.money, plan = records.plan;
    final low = f.dips.reduce((a, b) => b.bufferGap > a.bufferGap ? b : a);
    final gap = low.bufferGap;
    final moves = fixes(plan, f);
    final saved = [
      for (final g in openGoals(records))
        if (plan.savedFor(g.id) > 0) g,
    ];
    return [
      heading('Ways to recover', size: 21),
      space,
      line('Needed by ${dateLabel(low.day)}', money(gap)),
      for (final m in moves.take(3)) ...[
        const SizedBox(height: 8),
        note(
          context,
          'Ask to pay ${m.due.name} on ${dateLabel(m.to)}, after your pay. ${m.gapLeft == 0 ? 'That is enough.' : 'You would still need ${money(m.gapLeft)}.'}',
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () => widget.move(plan.occurrence(m.due.id)!),
          child: Text('Change ${m.due.name}'),
        ),
      ],
      for (final g in saved.take(3)) ...[
        const SizedBox(height: 8),
        note(
          context,
          'You set aside ${money(plan.savedFor(g.id))} for ${g.name}. ${plan.savedFor(g.id) >= gap ? 'That is enough.' : 'It covers part of it.'}',
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () => widget.goal(g.id),
          child: Text('Open ${g.name}'),
        ),
      ],
      if (moves.isEmpty && saved.isEmpty) ...[
        const SizedBox(height: 8),
        note(
          context,
          'Moving one bill does not help here. Look for a cost to skip, or extra income before that day.',
        ),
      ],
      space,
    ];
  }
}
