import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import 'data/edits.dart';
import 'data/records.dart';
import 'format.dart';
import 'forms.dart';
import 'style.dart';

/// Shown in Help. A test keeps it the same as pubspec.yaml.
const appVersion = '0.24.0';

/// Light, dark, or the same as the phone.
class LookSheet extends StatelessWidget {
  final ValueListenable<Records?> live;
  final SaveRecords save;
  const LookSheet(this.live, this.save, {super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: live,
    builder: (context, records, _) => ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(20),
      children: [
        sheetTitle(context, 'Appearance'),
        space,
        Wrap(
          spacing: 8,
          children: [
            for (final l in Look.values)
              ChoiceChip(
                label: Text(l.label),
                selected: records?.prefs.look == l,
                onSelected: (_) =>
                    save((now) => now!.copy(prefs: now.prefs.copy(look: l))),
              ),
          ],
        ),
      ],
    ),
  );
}

/// What the app does with money and data, in plain words.
class HelpSheet extends StatelessWidget {
  /// Opens the full policy.
  final VoidCallback policy;
  const HelpSheet(this.policy, {super.key});
  @override
  Widget build(BuildContext context) => ListView(
    shrinkWrap: true,
    padding: const EdgeInsets.all(20),
    children: [
      sheetTitle(context, 'Help and privacy'),
      for (final (title, text) in const [
        (
          'How your limit works',
          'It is your cash, less the bills due up to your next payday and the buffer you keep. Pay counts only after you record it.',
        ),
        (
          'Where your data is',
          'On this phone, encrypted. There is no account and no server. Nothing is shared.',
        ),
        (
          'What Budgetmates never does',
          'It never moves money, never connects to your bank and never asks for a bank or shopping password.',
        ),
        (
          'If you lose your phone',
          'Only a backup you saved somewhere else can bring your plan back. Nobody can open it without its password.',
        ),
        (
          'If you made a mistake',
          'Open the entry in Activity to correct or reverse it. The old entry stays in your history.',
        ),
      ]) ...[
        space,
        heading(title, size: 16),
        const SizedBox(height: 4),
        note(context, text),
      ],
      space,
      OutlinedButton(onPressed: policy, child: const Text('Privacy policy')),
      space,
      note(context, 'Version $appVersion', size: 13),
    ],
  );
}

/// The privacy policy that comes with the app, so it can be read offline.
class PolicySheet extends StatefulWidget {
  const PolicySheet({super.key});
  @override
  State<PolicySheet> createState() => _PolicyState();
}

class _PolicyState extends State<PolicySheet> {
  late final text = DefaultAssetBundle.of(context)
      .loadString('assets/privacy.md');

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: text,
    builder: (context, loaded) => ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(20),
      children: [
        sheetTitle(context, 'Privacy policy'),
        for (final part in (loaded.data ?? '').split('\n'))
          if (part.startsWith('## ')) ...[
            space,
            heading(part.substring(3), size: 16),
          ] else if (part.trim().isNotEmpty && !part.startsWith('# '))
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: note(context, part.replaceFirst(RegExp('^- '), '• ')),
            ),
      ],
    ),
  );
}

final _date = RegExp(r'\d{4}-\d\d-\d\d');

/// Every change to the plan, the newest first.
class EditsSheet extends StatefulWidget {
  final RecordStore store;
  final String Function(int) money;
  const EditsSheet(this.store, this.money, {super.key});
  @override
  State<EditsSheet> createState() => _EditsState();
}

class _EditsState extends State<EditsSheet> {
  static const _page = 100;
  int count = _page;
  late Future<List<Edit>> edits = widget.store.edits(count);

  void load({int more = 0}) => setState(() {
    count += more;
    edits = widget.store.edits(count);
  });

  String value(Edit e, String? text) => text == null
      ? 'None'
      : e.money
      ? widget.money(int.parse(text))
      : _date.stringMatch(text) == text
      ? dateLabel(Day.parse(text))
      : text;

  Widget group(List<Edit> all) {
    final e = all.first;
    final at = DateTime.fromMillisecondsSinceEpoch(e.at);
    final clock = at.toUtc().add(const Duration(hours: 8));
    String two(int n) => '$n'.padLeft(2, '0');
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: panel(context, [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              heading(e.subject, size: 16),
              const SizedBox(height: 4),
              note(
                context,
                '${e.action} · ${dateLabel(Day.manila(at))}, ${two(clock.hour)}:${two(clock.minute)}',
                size: 13,
              ),
              const SizedBox(height: 8),
              for (final x in all)
                Text(
                  [
                    '${x.field.replaceAllMapped(_date, (m) => dateLabel(Day.parse(m[0]!)))}: ',
                    if (x.before != null) '${value(x, x.before)} to ',
                    value(x, x.after),
                  ].join(),
                ),
            ],
          ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: edits,
    builder: (context, found) {
      final all = found.data ?? const <Edit>[];
      final groups = <List<Edit>>[];
      for (final e in all) {
        final last = groups.lastOrNull?.first;
        if (last != null &&
            last.at == e.at &&
            last.action == e.action &&
            last.subject == e.subject) {
          groups.last.add(e);
        } else {
          groups.add([e]);
        }
      }
      final whole = all.length < count;
      return ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(20),
        children: [
          sheetTitle(context, 'History of changes'),
          space,
          note(
            context,
            'Every change to this plan on this phone, in Manila time. It cannot be edited.',
          ),
          space,
          if (found.hasError) ...[
            const Text('The history could not be opened.'),
            space,
            OutlinedButton(onPressed: load, child: const Text('Retry')),
          ] else if (found.hasData && all.isEmpty)
            note(context, 'No changes recorded yet.'),
          ...groups.map(group),
          if (found.hasData &&
              whole &&
              !all.any((e) => e.action.startsWith('Plan ')))
            note(
              context,
              'Changes made before this history was added are not listed. Your entries are all in Activity.',
            ),
          if (!whole)
            OutlinedButton(
              onPressed: () => load(more: _page),
              child: const Text('Show older'),
            ),
        ],
      );
    },
  );
}
