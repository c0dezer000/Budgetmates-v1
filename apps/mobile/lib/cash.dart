import 'dart:math';

import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'style.dart';

/// Explains an amount: what counts, on which date, and what is left each day.
class CashSheet extends StatefulWidget {
  final Plan plan;
  final Span span;

  /// Hides amounts when the person asked for that.
  final String Function(int) money;
  final ValueChanged<CashEvent> open;
  final VoidCallback review, correct, addPay;
  const CashSheet({
    required this.plan,
    required this.span,
    required this.money,
    required this.open,
    required this.review,
    required this.correct,
    required this.addPay,
    super.key,
  });
  @override
  State<CashSheet> createState() => _CashSheetState();
}

class _CashSheetState extends State<CashSheet> {
  late Span span = widget.span;

  /// Closes this sheet before the next one opens.
  void then(VoidCallback next) {
    Navigator.pop(context);
    next();
  }

  @override
  Widget build(BuildContext context) {
    final view = cashByDate(widget.plan, today(), span), f = view.forecast;
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(21),
      children: [
        sheetTitle(context, switch (span) {
          Span.today => 'Today',
          Span.payday => 'Until payday',
          Span.month => f == null ? 'Month' : 'Until ${dateLabel(f.end)}',
        }),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final (s, name) in const [
              (Span.today, 'Today'),
              (Span.payday, 'Until payday'),
              (Span.month, 'Month'),
            ])
              ChoiceChip(
                label: Text(name),
                selected: span == s,
                onSelected: (_) => setState(() => span = s),
              ),
          ],
        ),
        space,
        if (f == null) ...unknown() else ...known(f),
      ],
    );
  }

  /// Names what is missing instead of guessing.
  List<Widget> unknown() {
    final payday = widget.plan.nextPayday;
    return [
      note(
        context,
        payday == null
            ? 'Add your regular pay to see the month.'
            : 'Add your regular pay to see past ${dateLabel(payday)}. The amount is not known yet.',
      ),
      space,
      OutlinedButton(
        onPressed: () => then(widget.addPay),
        child: const Text('Add pay'),
      ),
    ];
  }

  List<Widget> known(Forecast f) {
    final money = widget.money, days = f.days;
    return [
      ...sums(f),
      ...warnings(f),
      space,
      heading('Day by day', size: 18),
      space,
      if (days.isEmpty)
        note(context, switch (span) {
          Span.today => 'Nothing is due today.',
          Span.payday => 'Nothing is due before payday.',
          Span.month => 'Nothing is due or expected.',
        })
      else
        for (final d in days) dayCard(f, d),
      space,
      if (f.missedPay.isNotEmpty) ...[
        note(
          context,
          'Some pay has not been recorded in full. The rest is not counted.',
        ),
        space,
      ],
      note(context, switch (span) {
        Span.today => 'Overdue bills count today. Only entered bills count.',
        Span.payday =>
          'Only entered bills through ${dateLabel(f.end)} count. Bills due on payday come before your pay. Future income is excluded. An unlisted cost reduces this amount when recorded.',
        Span.month => 'This is what happens if your pay arrives on time. Only entered bills count, and bills come before pay on the same day. Safe to spend does not use pay that has not arrived.',
      }),
      if (money(0) != formatPesos(0)) ...[
        space,
        note(context, 'Amounts are hidden.'),
      ],
      space,
      FilledButton(
        onPressed: () => then(widget.review),
        child: const Text('Review bills'),
      ),
      const SizedBox(height: 8),
      OutlinedButton(
        onPressed: () => then(widget.correct),
        child: const Text('Correct cash'),
      ),
    ];
  }

  List<Widget> sums(Forecast f) {
    final money = widget.money;
    if (span == Span.payday) {
      final a = availableUntilPayday(widget.plan, today());
      return [
        line('Cash today', money(f.opening)),
        line('Bills until payday', money(-a.due!)),
        line('Protected buffer', money(-f.buffer)),
        const Divider(),
        if (a.cashShort! > 0) line('Cash short', money(a.cashShort!)),
        if (a.bufferGap == 0)
          line('Available', money(a.amount!))
        else if (f.buffer > 0)
          line('Buffer gap', money(a.bufferGap!)),
      ];
    }
    return [
      line('Cash today', money(f.opening)),
      if (span == Span.month) line('Expected pay', money(f.cashIn)),
      line(
        span == Span.today ? 'Due today' : 'Bills due',
        money(f.cashOut == 0 ? 0 : -f.cashOut),
      ),
      const Divider(),
      line(
        span == Span.today ? 'Left after today' : 'Cash on ${dateLabel(f.end)}',
        money(f.closing),
      ),
      if (span == Span.month)
        line('Lowest cash · ${dateLabel(f.lowestDay)}', money(f.lowest)),
      line('Protected buffer', money(f.buffer)),
    ];
  }

  /// The first tight date, with the bill behind it.
  List<Widget> warnings(Forecast f) {
    Widget red(String text) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        text,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    );
    final cause = f.firstCause;
    return [
      if (f.buffer > 0)
        if (f.firstBelowBuffer case final day?)
          red(
            'First below buffer on ${dateLabel(day)}${cause == null ? '' : ', after ${cause.name}'}',
          ),
      if (f.firstShort case final day?)
        red('Cash first runs out on ${dateLabel(day)}'),
    ];
  }

  Widget dayCard(Forecast f, CashDay d) {
    const bold = TextStyle(fontWeight: FontWeight.w700, fontSize: 15);
    final money = widget.money;
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(17),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(child: Text(dateLabel(d.day), style: bold)),
                    const SizedBox(width: 12),
                    Semantics(
                      label: 'Cash left',
                      child: Text(money(d.closing), style: bold),
                    ),
                  ],
                ),
              ),
              if (d.lowest < f.buffer)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 2, 14, 0),
                  child: Text(
                    shortfall(d.lowest, d.closing, f.buffer, money),
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              for (final e in d.events)
                InkWell(
                  onTap: () => then(() => widget.open(e)),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 4,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(e.name),
                                if (e.due < e.day)
                                  note(
                                    context,
                                    'Overdue · ${dateLabel(e.due)}',
                                    size: 13,
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            e.amount > 0
                                ? '+${money(e.amount)}'
                                : money(e.amount),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cash from today to the end of a forecast. It changes only on real dates, so
/// the line moves in steps.
class CashCurve extends StatelessWidget {
  final Forecast forecast;
  const CashCurve(this.forecast, {super.key});
  @override
  Widget build(BuildContext context) {
    final f = forecast, colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label:
              'Cash from ${formatPesos(f.opening)} today to ${formatPesos(f.closing)} on ${dateLabel(f.end)}. '
              'Lowest ${formatPesos(f.lowest)} on ${dateLabel(f.lowestDay)}.',
          child: SizedBox(
            height: 110,
            child: CustomPaint(painter: _CurvePainter(f, colors)),
          ),
        ),
        const SizedBox(height: 6),
        ExcludeSemantics(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(child: note(context, 'Today', size: 12)),
              if (f.buffer > 0)
                Flexible(child: note(context, '- - Buffer', size: 12)),
              Flexible(child: note(context, dateLabel(f.end), size: 12)),
            ],
          ),
        ),
      ],
    );
  }
}

class _CurvePainter extends CustomPainter {
  final Forecast f;
  final ColorScheme colors;
  _CurvePainter(this.f, this.colors);

  @override
  void paint(Canvas canvas, Size size) {
    var high = max(f.opening, f.buffer);
    for (final d in f.days) {
      high = max(high, d.closing);
    }
    // Zero is always in view, so a small dip cannot look like a big one.
    final low = min(0, f.lowest), range = max(1, high - low);
    const edge = 6.0;
    final wide = size.width - 2 * edge, tall = size.height - 2 * edge;
    final span = max(1, f.end.number - f.today.number);
    double x(Day d) => edge + wide * (d.number - f.today.number) / span;
    double y(int cash) => edge + tall * (high - cash) / range;

    final thin = Paint()
      ..color = colors.outlineVariant
      ..strokeWidth = 1;
    canvas.drawLine(Offset(edge, y(0)), Offset(edge + wide, y(0)), thin);
    if (f.buffer > 0) {
      final dash = Paint()
        ..color = colors.onSurfaceVariant
        ..strokeWidth = 1;
      for (var at = edge; at < edge + wide; at += 8) {
        canvas.drawLine(
          Offset(at, y(f.buffer)),
          Offset(min(at + 4, edge + wide), y(f.buffer)),
          dash,
        );
      }
    }

    var cash = f.opening;
    final path = Path()..moveTo(edge, y(cash));
    for (final e in f.events) {
      path.lineTo(x(e.day), y(cash));
      cash += e.amount;
      path.lineTo(x(e.day), y(cash));
    }
    path.lineTo(edge + wide, y(cash));
    canvas.drawPath(
      path,
      Paint()
        ..color = colors.primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    final point = Offset(x(f.lowestDay), y(f.lowest));
    canvas
      ..drawCircle(point, 6, Paint()..color = colors.surface)
      ..drawCircle(
        point,
        4,
        Paint()..color = f.lowest < f.buffer ? colors.error : colors.primary,
      );
  }

  @override
  bool shouldRepaint(_CurvePainter old) => old.f != f || old.colors != colors;
}

/// Says how far below 0 or below the buffer a day gets.
String shortfall(
  int lowest,
  int closing,
  int buffer,
  String Function(int) money,
) => [
  lowest < 0
      ? 'Cash short ${money(-lowest)}'
      : '${money(buffer - lowest)} below buffer',
  if (closing > lowest) 'until your pay arrives',
].join(' ');
