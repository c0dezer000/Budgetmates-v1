import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import 'accounts.dart' show Tile;
import 'data/records.dart';
import 'format.dart';
import 'forms.dart';
import 'style.dart';

/// Days after which a backup is worth repeating.
const backupAfter = 30;

/// Something to look at. [alert] is null for a backup.
typedef Notice = ({String id, PlanAlert? alert});

/// Everything that needs attention, read or not.
List<Notice> notices(Records r, Day today) {
  final last = r.prefs.backedUp;
  final old = last == null || last + backupAfter <= today;
  return [
    for (final a in alerts(r.plan, today)) (id: a.id, alert: a),
    if (old && r.plan.journal.entries.isNotEmpty)
      (id: 'backup:${last ?? 'never'}', alert: null),
  ];
}

/// Which part of the inbox a notice is in.
enum Box {
  unread('Unread'),
  read('Read'),
  later('Later');

  final String label;
  const Box(this.label);

  static Box of(Records r, Notice n, Day today) => switch (r.inbox[n.id]) {
    null => unread,
    (read: _, :final until?) => until > today ? later : unread,
    (read: true, until: null) => read,
    _ => unread,
  };
}

int unreadCount(Records r, Day today) =>
    notices(r, today).where((n) => Box.of(r, n, today) == Box.unread).length;

/// Remembers a choice about one notice. The plan itself never changes, and
/// choices about notices that are gone are forgotten.
Records marked(
  Records r,
  Day today,
  String id, {
  bool read = false,
  Day? until,
}) {
  final here = {for (final n in notices(r, today)) n.id};
  return r.copy(
    inbox: {
      for (final e in r.inbox.entries)
        if (here.contains(e.key)) e.key: e.value,
      if (here.contains(id)) id: (read: read, until: until),
    },
  );
}

class InboxSheet extends StatefulWidget {
  final ValueListenable<Records?> live;
  final String Function(int) money;
  final Tile tile;
  final SaveRecords save;

  /// Opens the bill, pay or screen where the notice can be solved.
  final void Function(Notice) open;
  final VoidCallback reminders;
  const InboxSheet({
    required this.live,
    required this.money,
    required this.tile,
    required this.save,
    required this.open,
    required this.reminders,
    super.key,
  });
  @override
  State<InboxSheet> createState() => _InboxState();
}

class _InboxState extends State<InboxSheet> {
  Box box = Box.unread;

  void mark(String id, {bool read = false, Day? until}) =>
      widget.save((now) => marked(now!, today(), id, read: read, until: until));

  (IconData, int, String, String) words(Notice n) {
    final a = n.alert;
    if (a == null) {
      return (
        Icons.shield_outlined,
        2,
        'Save a backup',
        n.id.endsWith('never')
            ? 'Your plan is only on this phone'
            : 'Your last one is over $backupAfter days old',
      );
    }
    final day = dateLabel(a.day), name = a.event?.name ?? '';
    return switch (a.kind) {
      AlertKind.cashShort => (
        Icons.warning_amber_rounded,
        1,
        'Cash short',
        'On $day, before your next pay',
      ),
      AlertKind.bufferGap => (
        Icons.shield_outlined,
        3,
        'Below your buffer',
        'From $day. You still have cash',
      ),
      AlertKind.late => (
        Icons.receipt_long_outlined,
        1,
        name,
        'Overdue since $day',
      ),
      AlertKind.soon => (Icons.receipt_long_outlined, 3, name, 'Due $day'),
      AlertKind.pay => (
        Icons.south_west,
        0,
        name,
        'Expected $day. Has it arrived?',
      ),
      AlertKind.payday => (
        Icons.calendar_month_outlined,
        3,
        'Set your next payday',
        'Your limit needs it',
      ),
    };
  }

  Widget row(Notice n) {
    final (icon, color, title, detail) = words(n);
    final amount = n.alert?.amount;
    Widget action(String label, VoidCallback tap) => TextButton(
      onPressed: tap,
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 10),
      ),
      child: Text(label, semanticsLabel: '$label: $title'),
    );
    final now = today();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        widget.tile(
          icon,
          color,
          title,
          detail,
          amount == 0 ? null : amount,
          onTap: () => widget.open(n),
        ),
        Wrap(
          children: [
            if (box == Box.unread) ...[
              action('Mark read', () => mark(n.id, read: true)),
              action('Tomorrow', () => mark(n.id, until: now + 1)),
              action('In a week', () => mark(n.id, until: now + 7)),
            ] else
              action('Mark unread', () => mark(n.id)),
          ],
        ),
        const SizedBox(height: 6),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: widget.live,
    builder: (context, records, _) {
      if (records == null) return const SizedBox();
      final now = today(), all = notices(records, now);
      List<Notice> of(Box b) => [
        for (final n in all)
          if (Box.of(records, n, now) == b) n,
      ];
      final shown = of(box);
      return ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(20),
        children: [
          sheetTitle(context, 'Alerts'),
          space,
          Wrap(
            spacing: 8,
            children: [
              for (final b in Box.values)
                ChoiceChip(
                  label: Text('${b.label} (${of(b).length})'),
                  selected: box == b,
                  onSelected: (_) => setState(() => box = b),
                ),
            ],
          ),
          space,
          if (shown.isEmpty)
            note(
              context,
              box == Box.unread ? 'You are all caught up.' : 'Nothing here.',
            )
          else
            ...shown.map(row),
          space,
          note(
            context,
            'Marking an alert as read never pays a bill. An alert goes away when its bill is paid or its cause is gone.',
          ),
          space,
          OutlinedButton(
            onPressed: widget.reminders,
            child: const Text('Reminder settings'),
          ),
        ],
      );
    },
  );
}
