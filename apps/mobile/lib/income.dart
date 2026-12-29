import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import 'data/records.dart';
import 'format.dart';
import 'style.dart';

/// Expected and received income, month by month.
class IncomeSheet extends StatefulWidget {
  final ValueListenable<Records?> live;
  final String Function(int) money;

  /// Draws pay that can be recorded or edited.
  final Widget Function(CashEvent) due;
  final VoidCallback addPay, addIncome;
  const IncomeSheet({
    required this.live,
    required this.money,
    required this.due,
    required this.addPay,
    required this.addIncome,
    super.key,
  });
  @override
  State<IncomeSheet> createState() => _IncomeState();
}

class _IncomeState extends State<IncomeSheet> {
  int months = 0;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: widget.live,
    builder: (context, records, _) {
      if (records == null) return const SizedBox();
      final plan = records.plan, now = today(), money = widget.money;
      final month = Day(now.year, now.month, 1).addMonths(months);
      final i = incomeOf(plan, now, month), next = nextPay(plan, now);
      int sum(int Function(IncomeSource) of) =>
          i.sources.fold(0, (n, s) => n + of(s));
      final late = sum((s) => s.late), possible = sum((s) => s.possible);
      return ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(20),
        children: [
          sheetTitle(context, 'Income'),
          space,
          Row(
            children: [
              Expanded(child: heading(monthLabel(month), size: 18)),
              IconButton(
                tooltip: 'Previous month',
                onPressed: months > -24 ? () => setState(() => months--) : null,
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              IconButton(
                tooltip: 'Next month',
                onPressed: months < 12 ? () => setState(() => months++) : null,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          line('Pay you count on', money(sum((s) => s.expected))),
          if (possible > 0) line('May also come', money(possible)),
          line('Received', money(sum((s) => s.received) + i.other)),
          if (late > 0) line('Late', money(late)),
          for (final s in i.sources) ...[
            space,
            heading(s.name, size: 16),
            line(
              s.expected > 0 ? 'Expected' : 'May come',
              money(s.expected + s.possible),
            ),
            line('Received', money(s.received)),
            if (s.late > 0) line('Late', money(s.late)),
          ],
          if (i.other > 0) ...[
            space,
            line('Other income received', money(i.other)),
          ],
          if (i.sources.isEmpty && i.other == 0) ...[
            space,
            note(context, 'No income in this month.'),
          ],
          if (months == 0 && next.isNotEmpty) ...[
            space,
            heading('Coming', size: 18),
            space,
            ...next.map(widget.due),
          ],
          space,
          FilledButton(onPressed: widget.addPay, child: const Text('Add pay')),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: widget.addIncome,
            child: const Text('Add income received'),
          ),
          space,
          note(
            context,
            'Pay counts in the month it was due. Refunds and moved money are not income. Late or uncertain pay is never in your limit until you record it.',
          ),
        ],
      );
    },
  );
}
