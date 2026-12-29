import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import 'cash.dart';
import 'format.dart';
import 'style.dart';

/// A month of bills, pay and cash. Tapping a day explains it.
class CalendarView extends StatefulWidget {
  final Plan plan;
  final Day now;

  /// Hides amounts when the person asked for that.
  final String Function(int) money;
  final Widget Function(CashEvent) due;
  final Widget Function(Entry) entry;
  final ValueChanged<Day> addBill;
  const CalendarView({
    required this.plan,
    required this.now,
    required this.money,
    required this.due,
    required this.entry,
    required this.addBill,
    super.key,
  });
  @override
  State<CalendarView> createState() => _CalendarViewState();
}

class _CalendarViewState extends State<CalendarView> {
  late Day chosen = widget.now;
  Day get month => Day(chosen.year, chosen.month, 1);
  Day get thisMonth => Day(widget.now.year, widget.now.month, 1);

  /// The month of the first entry, or this one.
  Day get oldest {
    final first = widget.plan.journal.entries
        .map((e) => e.day)
        .fold(widget.now, (a, b) => b < a ? b : a);
    return Day(first.year, first.month, 1);
  }

  void move(int months) {
    final next = month.addMonths(months);
    setState(() => chosen = next == thisMonth ? widget.now : next);
  }

  @override
  Widget build(BuildContext context) {
    final view = calendarMonth(widget.plan, widget.now, month);
    final day = view.days[chosen.dayOfMonth - 1];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: heading(monthLabel(month), size: 21),
              ),
            ),
            IconButton(
              tooltip: 'Previous month',
              onPressed: month > oldest ? () => move(-1) : null,
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            IconButton(
              tooltip: 'Next month',
              onPressed: month < thisMonth.addMonths(24) ? () => move(1) : null,
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        if (chosen != widget.now)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => chosen = widget.now),
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              child: const Text('Go to today'),
            ),
          ),
        const SizedBox(height: 6),
        panel(context, [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
            child: grid(view.days),
          ),
        ]),
        const SizedBox(height: 8),
        key(context),
        space,
        ...details(day, view.knownUntil, view.missing),
      ],
    );
  }

  Widget grid(List<CalendarDay> days) {
    const names = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];
    final cells = <Widget>[
      for (var i = 0; i < days.first.day.weekday; i++) const SizedBox(),
      for (final d in days) cell(d),
    ];
    while (cells.length % 7 != 0) {
      cells.add(const SizedBox());
    }
    return Column(
      children: [
        ExcludeSemantics(
          child: Row(
            children: [
              for (final n in names)
                Expanded(child: Center(child: note(context, n, size: 12))),
            ],
          ),
        ),
        for (var i = 0; i < cells.length; i += 7)
          Row(
            children: [
              for (final c in cells.sublist(i, i + 7)) Expanded(child: c),
            ],
          ),
      ],
    );
  }

  bool tight(CalendarDay d) =>
      d.lowest != null && d.lowest! < widget.plan.buffer!;

  Widget cell(CalendarDay d) {
    final colors = Theme.of(context).colorScheme, on = d.day == chosen;
    final bills = d.events.where((e) => e.amount < 0).length;
    final pays = d.events.length - bills, late = d.waiting.length;
    String many(int n, String one, String after) =>
        '$n $one${n == 1 ? '' : 's'} $after';
    return Semantics(
      key: ValueKey('${d.day}'),
      button: true,
      selected: on,
      excludeSemantics: true,
      onTap: () => setState(() => chosen = d.day),
      label: [
        dateLabel(d.day),
        if (bills > 0) many(bills, 'bill', 'due'),
        if (pays > 0) '$pays pay expected',
        if (late > 0) '$late pay not received',
        if (d.entries.isNotEmpty) '${d.entries.length} recorded',
        if (tight(d)) d.lowest! < 0 ? 'cash short' : 'below buffer',
      ].join(', '),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => setState(() => chosen = d.day),
        child: Container(
          height: 48,
          decoration: BoxDecoration(
            color: on ? const Color(0xffcef8e4) : null,
            border: d.day == widget.now
                ? Border.all(color: colors.primary)
                : null,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Large text stops where the day would no longer fit.
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.4,
                child: Text(
                  '${d.day.dayOfMonth}',
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.2,
                    fontWeight: on || d.day == widget.now
                        ? FontWeight.w800
                        : FontWeight.w500,
                    color: on
                        ? ink
                        : d.day < widget.now
                        ? colors.onSurfaceVariant
                        : null,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              SizedBox(
                height: 9,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 3,
                  children: [
                    if (bills > 0) mark(Mark.bill, on),
                    if (pays + late > 0) mark(Mark.pay, on),
                    if (tight(d)) mark(Mark.tight, on),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Each mark has its own shape, so colour is never the only sign.
  Widget mark(Mark m, bool light) {
    final dark = !light && Theme.of(context).brightness == Brightness.dark;
    return switch (m) {
      Mark.bill => Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(
          color: dark ? const Color(0xfffff0c8) : const Color(0xff85560d),
          shape: BoxShape.circle,
        ),
      ),
      Mark.pay => Icon(
        Icons.add_rounded,
        size: 11,
        color: dark ? const Color(0xff74e4c4) : teal,
      ),
      Mark.tight => Icon(
        Icons.warning_rounded,
        size: 10,
        color: dark ? const Color(0xffffafa5) : const Color(0xffaf3933),
      ),
    };
  }

  Widget key(BuildContext context) => ExcludeSemantics(
    child: Wrap(
      spacing: 14,
      runSpacing: 4,
      children: [
        for (final (m, name) in const [
          (Mark.bill, 'Bill'),
          (Mark.pay, 'Pay'),
          (Mark.tight, 'Below buffer'),
        ])
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 5,
            children: [mark(m, false), note(context, name, size: 12)],
          ),
      ],
    ),
  );

  List<Widget> details(CalendarDay d, Day known, String? missing) {
    final money = widget.money, past = d.day < widget.now;
    final now = d.day == widget.now;
    final any = [...d.events, ...d.waiting, ...d.entries].isNotEmpty;
    return [
      Semantics(header: true, child: heading(dateLabel(d.day), size: 21)),
      const SizedBox(height: 6),
      if (d.closing case final closing?) ...[
        if (past) ...[
          line('Cash at the end of the day', money(closing)),
          note(context, 'Leaves out entries you reversed since.'),
        ] else ...[
          line(now ? 'Cash now' : 'Cash before', money(d.opening!)),
          if (d.events.isNotEmpty) line('Cash after', money(closing)),
        ],
        if (!past && tight(d))
          Text(
            shortfall(d.lowest!, closing, widget.plan.buffer!, money),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ] else if (!past)
        note(
          context,
          missing == 'pay amount'
              ? 'Add your regular pay to see your cash from ${dateLabel(known + 1)} on.'
              : 'Add your next pay to see your cash after ${dateLabel(known)}.',
        ),
      space,
      if (!any) note(context, 'Nothing is due or recorded.'),
      ...d.waiting.map(widget.due),
      if (d.waiting.isNotEmpty) ...[
        note(context, 'Pay is not counted until you record it.'),
        space,
      ],
      ...d.events.map(widget.due),
      ...d.entries.map(widget.entry),
      if (!past) ...[
        space,
        OutlinedButton(
          onPressed: () => widget.addBill(d.day),
          child: const Text('Add bill on this day'),
        ),
      ],
    ];
  }
}

enum Mark { bill, pay, tight }
