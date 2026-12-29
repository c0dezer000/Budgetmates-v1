import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'style.dart';

/// What to show in the history.
enum Kind {
  all('All'),
  spent('Spent'),
  received('Received'),
  planned('Bills and pay'),
  moved('Moved'),
  corrections('Corrections'),
  undone('Undone');

  final String label;
  const Kind(this.label);

  bool has(Entry e, Journal j) {
    final counts = e.reverses == null && !j.isReversed(e.id);
    return switch (this) {
      all => true,
      spent => counts && !e.isCorrection && !e.moves && !e.arrives,
      received => counts && !e.isCorrection && !e.moves && e.arrives,
      moved => counts && e.moves,
      planned => counts && e.settles != null,
      corrections =>
        e.isCorrection ||
            e.corrects != null ||
            j.correctionOf(e.reverses ?? e.id) != null,
      undone => !counts,
    };
  }
}

/// Which dates to show.
enum When { any, thisMonth, lastMonth, chosen }

/// Matches a name, a note, a category, an amount such as 1,200.50, or a date such as Jan 5.
bool matches(Entry e, String typed, {required bool amounts}) {
  final q = typed.trim().toLowerCase();
  if (q.isEmpty ||
      [
        e.title,
        e.note,
        e.category?.label,
      ].any((s) => s != null && s.toLowerCase().contains(q))) {
    return true;
  }
  if (RegExp('[a-z]').hasMatch(q)) {
    return dateLabel(e.day).toLowerCase().contains(q);
  }
  String plain(String s) => s.replaceAll(RegExp(r'[₱,\s]'), '');
  final number = plain(q);
  return amounts &&
      number.isNotEmpty &&
      plain(formatPesos(e.amount)).startsWith(number);
}

/// The searchable history, newest first and grouped by day.
class ActivityList extends StatefulWidget {
  final Journal journal;

  /// When amounts are hidden, searching for one would give it away.
  final bool hidden;
  final Widget Function(Entry) tile;
  const ActivityList({
    required this.journal,
    required this.hidden,
    required this.tile,
    super.key,
  });
  @override
  State<ActivityList> createState() => _ActivityListState();
}

class _ActivityListState extends State<ActivityList> {
  static const _page = 100;
  final search = TextEditingController();
  Kind kind = Kind.all;
  Category? category;
  When when = When.any;
  DateTimeRange? range;
  int count = _page;
  bool open = false;

  /// Filters in use always stay in view.
  bool get filters =>
      open || kind != Kind.all || category != null || when != When.any;
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void change(VoidCallback what) => setState(() {
    what();
    count = _page;
  });

  (Day, Day)? get dates {
    final now = today(), start = Day(now.year, now.month, 1);
    return switch (when) {
      When.any => null,
      When.thisMonth => (start, now.monthEnd),
      When.lastMonth => (start.addMonths(-1), start + -1),
      When.chosen => (
        Day(range!.start.year, range!.start.month, range!.start.day),
        Day(range!.end.year, range!.end.month, range!.end.day),
      ),
    };
  }

  Future<void> choose() async {
    final now = today();
    DateTime date(Day d) => DateTime(d.year, d.month, d.dayOfMonth);
    final first = widget.journal.entries
        .map((e) => e.day)
        .fold(now, (a, b) => b < a ? b : a);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: date(first),
      lastDate: date(now),
      initialDateRange: range,
    );
    if (picked == null || !mounted) return;
    change(() {
      range = picked;
      when = When.chosen;
    });
  }

  @override
  Widget build(BuildContext context) {
    final j = widget.journal, limits = dates, entries = j.entries;
    if (entries.isEmpty) {
      return note(context, 'Payments and reversals will appear here.');
    }
    final found =
        [
          for (final (i, e) in entries.indexed)
            if (kind.has(e, j) &&
                (category == null || e.category == category) &&
                (limits == null ||
                    (e.day >= limits.$1 && e.day <= limits.$2)) &&
                matches(e, search.text, amounts: !widget.hidden))
              (i, e),
        ]..sort((a, b) {
          final byDay = b.$2.day.compareTo(a.$2.day);
          return byDay != 0 ? byDay : b.$1.compareTo(a.$1);
        });
    final used = [
      for (final c in Category.values)
        if (entries.any((e) => e.category == c)) c,
    ];
    final shown = found.take(count).map((f) => f.$2).toList();
    Widget chip(String label, bool on, VoidCallback tap) =>
        ChoiceChip(label: Text(label), selected: on, onSelected: (_) => tap());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Labelled(
          'Search activity',
          icons: 72,
          (label) => TextField(
            controller: search,
            onChanged: (_) => change(() {}),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              labelText: label,
              hintText: 'Name, amount or date',
              hintMaxLines: 2,
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (search.text.isNotEmpty)
                    IconButton(
                      tooltip: 'Clear',
                      onPressed: () => change(search.clear),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  IconButton(
                    tooltip: 'Filters',
                    isSelected: filters,
                    onPressed: () => setState(() => open = !open),
                    icon: const Icon(Icons.filter_list_rounded),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (filters) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              for (final k in Kind.values)
                chip(k.label, kind == k, () => change(() => kind = k)),
            ],
          ),
          if (used.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                chip(
                  'Any category',
                  category == null,
                  () => change(() => category = null),
                ),
                for (final c in used)
                  chip(
                    c.label,
                    category == c,
                    () => change(() => category = c),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              chip(
                'Any date',
                when == When.any,
                () => change(() => when = When.any),
              ),
              chip(
                'This month',
                when == When.thisMonth,
                () => change(() => when = When.thisMonth),
              ),
              chip(
                'Last month',
                when == When.lastMonth,
                () => change(() => when = When.lastMonth),
              ),
              chip(
                when == When.chosen
                    ? '${dateLabel(limits!.$1)} – ${dateLabel(limits.$2)}'
                    : 'Choose dates',
                when == When.chosen,
                choose,
              ),
            ],
          ),
        ],
        space,
        if (shown.isEmpty) ...[
          note(context, 'Nothing matches your search.'),
          space,
          OutlinedButton(
            onPressed: () => change(() {
              search.clear();
              kind = Kind.all;
              category = null;
              when = When.any;
            }),
            child: const Text('Clear search'),
          ),
        ],
        for (final (i, e) in shown.indexed) ...[
          if (i == 0 || shown[i - 1].day != e.day)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 8, bottom: 8),
              child: Semantics(
                header: true,
                child: note(context, dayName(e.day), size: 13),
              ),
            ),
          widget.tile(e),
        ],
        if (found.length > shown.length)
          OutlinedButton(
            onPressed: () => setState(() => count += _page),
            child: const Text('Show older'),
          ),
      ],
    );
  }
}

String dayName(Day d) => d == today()
    ? 'Today'
    : d == today() + -1
    ? 'Yesterday'
    : dateLabel(d);
