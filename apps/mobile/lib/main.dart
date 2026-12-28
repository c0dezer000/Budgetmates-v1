import 'dart:async';

import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:material_ui/material_ui.dart';

import 'data/record_book.dart';
import 'data/records.dart';
import 'format.dart';
import 'forms.dart';
import 'style.dart';

void main() => runApp(Budgetmates(store: DeviceRecords()));

class Budgetmates extends StatelessWidget {
  final RecordStore store;
  const Budgetmates({required this.store, super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Budgetmates',
    debugShowCheckedModeBanner: false,
    theme: theme(Brightness.light),
    darkTheme: theme(Brightness.dark),
    home: Payday(store: store),
  );
}

class Payday extends StatefulWidget {
  final RecordStore store;
  const Payday({required this.store, super.key});
  @override
  State<Payday> createState() => _PaydayState();
}

class _PaydayState extends State<Payday> with WidgetsBindingObserver {
  Records? records;
  Records get r => records!;
  Plan get plan => r.plan;
  Available get now => availableUntilPayday(plan, clock);

  /// Why the records could not be opened.
  String? problem;
  bool loading = true, failed = false, saving = false, hidden = false;
  int tab = 0;
  Day clock = today();
  late final Timer timer;
  static const names = ['Home', 'Activity', 'Planner', 'Goals', 'Assistant'];
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    timer = Timer.periodic(const Duration(minutes: 1), (_) => refresh());
    load();
  }

  void refresh() {
    if (mounted && clock != today()) setState(() => clock = today());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }

  @override
  void dispose() {
    timer.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      failed = false;
      problem = null;
    });
    try {
      records = await widget.store.load();
    } catch (e) {
      failed = true;
      problem = e is RecordsProblem ? e.message : null;
    }
    if (mounted) setState(() => loading = false);
  }

  Future<bool> save(Records next) => change(next);

  /// Null deletes everything.
  Future<bool> change(Records? next) async {
    if (saving) return false;
    saving = true;
    try {
      await (next == null ? widget.store.erase() : widget.store.save(next));
      if (mounted) {
        setState(() {
          records = next;
          if (next == null) {
            tab = 0;
            hidden = false;
          }
        });
      }
      return true;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unable to save on this device. Try again.'),
          ),
        );
      }
      return false;
    } finally {
      saving = false;
    }
  }

  String money(int n) => hidden ? '••••' : formatPesos(n);
  void go(int i) => setState(() => tab = i);
  void sheet(Widget child) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
    builder: (c) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(c).height * .84,
          maxWidth: 540,
        ),
        child: child,
      ),
    ),
  );
  void enter(Adding? kind) {
    if (hidden && kind == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Show amounts to use the purchase preview.'),
        ),
      );
      return;
    }
    sheet(EntryForm(r, kind, save));
  }

  void settings() {
    if (hidden) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Show amounts to change your plan.')),
      );
      return;
    }
    sheet(Setup(save, current: r));
  }

  void explain() {
    final a = now;
    if (a.window == null) return settings();
    final gap = a.bufferGap!, short = a.cashShort!;
    sheet(
      ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(22),
        children: [
          heading('Until payday'),
          space,
          line('Cash today', money(plan.cash!)),
          line('Bills until payday', money(-a.due!)),
          line('Protected buffer', money(-plan.buffer!)),
          const Divider(),
          if (short > 0) line('Cash short', money(short)),
          if (gap == 0)
            line('Available', money(a.amount!))
          else if (plan.buffer! > 0)
            line('Buffer gap', money(gap)),
          space,
          note(
            context,
            'Only entered bills through ${dateLabel(a.payday!)} count. Bills due on payday come before your pay. Future income is excluded. An unlisted cost reduces this amount when recorded.',
          ),
          space,
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              go(2);
            },
            child: const Text('Review bills'),
          ),
        ],
      ),
    );
  }

  Future<bool> confirm(String title, String message, String button) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(button),
            ),
          ],
        ),
      ) ??
      false;
  Future<void> erase() async {
    if (await confirm(
      'Delete personal plan?',
      'This erases the local plan, activity, bills and goals. There is no cloud copy.',
      'Delete plan',
    )) {
      await change(null);
    }
  }

  Widget empty(IconData icon, String title, String help, Adding k) =>
      panel(context, [
        Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              badge(icon),
              space,
              heading(title, size: 18),
              const SizedBox(height: 6),
              note(context, help),
              space,
              OutlinedButton.icon(
                onPressed: () => enter(k),
                icon: const Icon(Icons.add),
                label: Text('Add ${k.name}'),
              ),
            ],
          ),
        ),
      ]);
  Widget tile(
    IconData icon,
    int color,
    String title,
    String detail,
    int amount, {
    bool crossed = false,
    VoidCallback? onTap,
  }) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.all(15),
      child: Row(
        children: [
          badge(icon, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                note(context, detail),
                Text(
                  money(amount),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    decoration: crossed ? TextDecoration.lineThrough : null,
                  ),
                ),
              ],
            ),
          ),
          if (onTap != null) const Icon(Icons.chevron_right),
        ],
      ),
    ),
  );

  Widget billTile(CashEvent bill) => tile(
    Icons.receipt_long_outlined,
    3,
    bill.name,
    '${bill.due < clock ? 'Overdue' : 'Due'} · ${dateLabel(bill.due)}',
    -bill.amount,
    onTap: () => billDetails(bill),
  );

  Widget goalTile(Goal goal) => tile(
    Icons.flag_outlined,
    2,
    goal.name,
    'Target · ${dateLabel(goal.day)}',
    goal.target,
    onTap: () => details(
      goal.name,
      goal.target,
      goal.day,
      about: 'Target only · no money reserved.',
      button: 'Remove',
      question: 'Remove this item?',
      warning: 'Your totals will update. No funds will move.',
      next: () => r.copy(
        goals: [for (final g in r.goals) g.id == goal.id ? g.remove() : g],
      ),
    ),
  );

  Widget entryTile(Entry e) {
    final undo = e.reverses != null, undone = plan.journal.isReversed(e.id);
    final state = undo
        ? 'Undo'
        : undone
        ? 'Reversed'
        : e.cash > 0
        ? 'Received'
        : 'Spent';
    return tile(
      undo
          ? Icons.undo
          : e.cash > 0
          ? Icons.south_west
          : Icons.north_east,
      e.cash > 0 ? 0 : 1,
      e.title,
      '$state · ${dateLabel(e.day)}',
      e.cash.abs(),
      crossed: undone,
      onTap: undo || undone
          ? null
          : () => details(
              e.title,
              e.cash.abs(),
              e.day,
              button: 'Reverse entry',
              question: 'Reverse this entry?',
              warning: e.settles != null
                  ? 'Cash and the original unpaid bill will be restored.'
                  : 'Your totals will update. No funds will move.',
              next: () => r.copy(plan: plan.reverse(e.id, today())),
            ),
    );
  }

  void billDetails(CashEvent bill) {
    final payment = newId();
    details(
      bill.name,
      -bill.amount,
      bill.due,
      first: FilledButton(
        onPressed: () async {
          final paid = r.copy(
            plan: plan.settle(payment, bill.id, today(), -bill.amount),
          );
          if (await save(paid) && mounted) Navigator.pop(context);
        },
        child: const Text('Record full payment today'),
      ),
      button: 'Remove',
      question: 'Remove this item?',
      warning: 'Your totals will update. No funds will move.',
      next: () {
        final id = plan.occurrence(bill.id)!.schedule.id;
        return r.copy(plan: plan.endSchedule(id, bill.due + -1));
      },
    );
  }

  void details(
    String title,
    int amount,
    Day day, {
    String? about,
    Widget? first,
    required String button,
    required String question,
    required String warning,
    required Records Function() next,
  }) => sheet(
    ListView(
      padding: const EdgeInsets.all(20),
      shrinkWrap: true,
      children: [
        heading(title),
        space,
        heading(money(amount), size: 30),
        note(context, dateLabel(day)),
        space,
        if (about != null) note(context, about),
        ?first,
        TextButton(
          onPressed: () async {
            final before = records;
            if (await confirm(question, warning, 'Confirm') &&
                mounted &&
                identical(records, before)) {
              if (await save(next()) && mounted) Navigator.pop(context);
            }
          },
          child: Text(button),
        ),
      ],
    ),
  );

  Widget hero() {
    final a = now, stale = a.window == null;
    final gap = a.bufferGap ?? 0, short = a.cashShort ?? 0;
    return Horizon(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(19, 16, 16, 14),
        child: DefaultTextStyle(
          style: const TextStyle(color: Colors.white, fontSize: 15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      stale
                          ? 'Payday reached'
                          : short > 0
                          ? 'Cash short'
                          : gap > 0
                          ? 'Buffer gap'
                          : 'Safe to spend',
                    ),
                  ),
                  IconButton(
                    tooltip: hidden ? 'Show amounts' : 'Hide amounts',
                    onPressed: () => setState(() => hidden = !hidden),
                    icon: Icon(
                      hidden
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ],
              ),
              FractionallySizedBox(
                widthFactor: .78,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    stale
                        ? 'Update plan'
                        : money(
                            short > 0
                                ? short
                                : gap > 0
                                ? gap
                                : a.amount!,
                          ),
                    style: const TextStyle(
                      fontSize: 42,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.4,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                stale
                    ? 'Log income separately'
                    : 'Before ${dateLabel(a.payday!)}',
              ),
              const SizedBox(height: 26),
              FilledButton.tonal(
                onPressed: stale ? settings : explain,
                style: FilledButton.styleFrom(
                  backgroundColor: mint,
                  foregroundColor: ink,
                ),
                child: Text(stale ? 'Set next payday' : 'See breakdown  →'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget quick(String label, IconData icon, int color, VoidCallback onTap) =>
      Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              children: [
                badge(icon, color: color),
                const SizedBox(height: 7),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
  Widget action(String label, IconData icon, VoidCallback onTap) => ListTile(
    leading: Icon(icon),
    title: Text(label),
    trailing: const Icon(Icons.chevron_right),
    onTap: onTap,
  );
  List<Widget> page() {
    final bills = nextDue(plan, clock);
    final ledger = plan.journal.entries.reversed;
    final goals = r.goals.where((g) => !g.removed);
    final due = now.due;
    switch (tab) {
      case 1:
        return [
          heading('Activity', size: 30),
          space,
          line('Opening cash', money(plan.opening!)),
          line('Current cash', money(plan.cash!)),
          space,
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: () => enter(Adding.expense),
                child: const Text('Add expense'),
              ),
              OutlinedButton(
                onPressed: () => enter(Adding.income),
                child: const Text('Add income'),
              ),
            ],
          ),
          space,
          if (ledger.isEmpty)
            note(context, 'Payments and reversals will appear here.')
          else
            ...ledger.map(entryTile),
        ];
      case 2:
        return [
          heading('Planner', size: 30),
          space,
          note(context, 'One-time bills · Manila dates'),
          line('Until payday', due == null ? 'Set your payday' : money(due)),
          space,
          FilledButton.icon(
            onPressed: () => enter(Adding.bill),
            icon: const Icon(Icons.add),
            label: const Text('Add bill'),
          ),
          space,
          if (bills.isEmpty)
            note(
              context,
              'No bills scheduled. Include every obligation before relying on your limit.',
            )
          else
            ...bills.map(billTile),
          space,
          action(
            'Check a purchase',
            Icons.shopping_bag_outlined,
            () => enter(null),
          ),
        ];
      case 3:
        return [
          heading('Goals', size: 30),
          space,
          note(
            context,
            'Keep a shortlist of savings targets. Adding a goal does not reserve funds.',
          ),
          space,
          if (goals.isEmpty)
            empty(
              Icons.flag_outlined,
              'What are you saving for?',
              'Give your next purchase a target date.',
              Adding.goal,
            )
          else ...[
            FilledButton(
              onPressed: () => enter(Adding.goal),
              child: const Text('New goal'),
            ),
            space,
            ...goals.map(goalTile),
          ],
        ];
      case 4:
        return [
          heading('Assistant', size: 30),
          space,
          note(context, 'Answers from this plan · calculated on your device'),
          space,
          panel(context, [
            action('How much can I spend?', Icons.wallet_outlined, explain),
            action(
              'Can I afford a purchase?',
              Icons.shopping_bag_outlined,
              () => enter(null),
            ),
            action('Which bills are due?', Icons.event_outlined, () => go(2)),
          ]),
        ];
      default:
        return [
          heading('Hello, ${r.name}', size: 26),
          note(context, 'Personal  ·  ${dateLabel(clock)}'),
          space,
          hero(),
          space,
          panel(context, [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                quick(
                  'Expense',
                  Icons.north_east,
                  1,
                  () => enter(Adding.expense),
                ),
                quick(
                  'Income',
                  Icons.south_west,
                  0,
                  () => enter(Adding.income),
                ),
                quick(
                  'Add bill',
                  Icons.receipt_long_outlined,
                  3,
                  () => enter(Adding.bill),
                ),
                quick(
                  'Try price',
                  Icons.shopping_bag_outlined,
                  2,
                  () => enter(null),
                ),
              ],
            ),
          ]),
          space,
          Row(
            children: [
              Expanded(child: heading('Upcoming bills', size: 20)),
              TextButton(onPressed: () => go(2), child: const Text('See all')),
            ],
          ),
          if (bills.isEmpty)
            empty(
              Icons.calendar_month_outlined,
              'Add your unpaid bills',
              'Your spending limit excludes any costs you haven’t entered.',
              Adding.bill,
            )
          else
            panel(context, bills.take(3).map(billTile).toList()),
          space,
          heading('Cash overview', size: 20),
          space,
          panel(context, [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  line('Cash today', money(plan.cash!)),
                  line(
                    'Reserved for bills',
                    due == null ? 'Set your payday' : money(due),
                  ),
                  line('Buffer', money(plan.buffer!)),
                ],
              ),
            ),
          ]),
          space,
          TextButton(onPressed: erase, child: const Text('Delete local plan')),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = records != null;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : failed
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${problem == null ? '' : '$problem. '}Nothing was changed or deleted.',
                            textAlign: TextAlign.center,
                          ),
                          space,
                          FilledButton(
                            onPressed: load,
                            child: const Text('Could not open plan · Retry'),
                          ),
                        ],
                      ),
                    ),
                  )
                : !active
                ? Setup(save)
                : Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 8,
                        ),
                        child: Row(
                          children: [
                            const Expanded(child: Brand()),
                            IconButton(
                              tooltip: 'Plan settings',
                              onPressed: settings,
                              icon: const Icon(Icons.tune_rounded),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: Duration(
                            milliseconds:
                                MediaQuery.disableAnimationsOf(context)
                                ? 0
                                : 220,
                          ),
                          child: ListView(
                            key: ValueKey(tab),
                            padding: const EdgeInsets.fromLTRB(20, 8, 20, 36),
                            children: page(),
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
      bottomNavigationBar: !active
          ? null
          : NavigationBar(
              selectedIndex: tab,
              onDestinationSelected: go,
              labelBehavior: MediaQuery.sizeOf(context).width < 370
                  ? NavigationDestinationLabelBehavior.onlyShowSelected
                  : NavigationDestinationLabelBehavior.alwaysShow,
              destinations: [
                for (int i = 0; i < 5; i++)
                  NavigationDestination(
                    icon: Icon(
                      const [
                        Icons.home_outlined,
                        Icons.swap_vert,
                        Icons.calendar_month_outlined,
                        Icons.flag_outlined,
                        Icons.auto_awesome_outlined,
                      ][i],
                    ),
                    label: names[i],
                  ),
              ],
            ),
    );
  }
}
