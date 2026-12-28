import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'budget.dart';
import 'forms.dart';
import 'style.dart';
import 'vault.dart';

void main() => runApp(Budgetmates(store: DeviceStore()));

class Budgetmates extends StatelessWidget {
  final PlanStore store;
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
  final PlanStore store;
  const Payday({required this.store, super.key});
  @override
  State<Payday> createState() => _PaydayState();
}

class _PaydayState extends State<Payday> with WidgetsBindingObserver {
  Budget? plan;
  Budget get b => plan!;
  bool loading = true, failed = false, saving = false, hidden = false;
  int tab = 0;
  DateTime clock = today();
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
    });
    try {
      plan = await widget.store.load();
    } catch (_) {
      failed = true;
    }
    if (mounted) setState(() => loading = false);
  }

  Future<bool> save(Budget? next) async {
    if (saving) return false;
    saving = true;
    try {
      await widget.store.write(next);
      if (mounted) {
        setState(() {
          plan = next;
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

  String money(int n) => hidden ? '••••' : peso(n);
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
  void enter(Kind? kind) {
    if (hidden && kind == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Show amounts to use the purchase preview.'),
        ),
      );
      return;
    }
    sheet(EntryForm(b, kind, save));
  }

  void settings() {
    if (hidden) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Show amounts to change your plan.')),
      );
      return;
    }
    sheet(Setup(save, current: b));
  }

  void explain() => sheet(
    ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(22),
      children: [
        heading('Until payday'),
        space,
        line('Cash today', money(b.cash)),
        line('Bills before payday', money(-b.reserved)),
        line('Protected buffer', money(-b.buffer)),
        const Divider(),
        if (b.lowest < 0) line('Cash short', money(-b.lowest)),
        if (b.room >= 0 || b.buffer > 0)
          line(b.room < 0 ? 'Buffer gap' : 'Available', money(b.room.abs())),
        space,
        note(
          context,
          'Only entered bills before ${dateLabel(b.payday)} count. Bills on payday and future income are excluded. An unlisted cost reduces this amount when recorded.',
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
      await save(null);
    }
  }

  Widget empty(IconData icon, String title, String help, Kind k) =>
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
  Widget tile(Item item) {
    final bill = item.kind == Kind.bill,
        goal = item.kind == Kind.goal,
        income = item.kind == Kind.income;
    final state = item.voided
        ? 'Reversed'
        : bill
        ? (item.day.isBefore(clock) ? 'Overdue' : 'Due')
        : goal
        ? 'Target'
        : income
        ? 'Received'
        : 'Spent';
    return InkWell(
      onTap: item.voided ? null : () => details(item),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Row(
          children: [
            badge(
              bill
                  ? Icons.receipt_long_outlined
                  : goal
                  ? Icons.flag_outlined
                  : income
                  ? Icons.south_west
                  : Icons.north_east,
              color: goal
                  ? 2
                  : bill
                  ? 3
                  : income
                  ? 0
                  : 1,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  note(context, '$state · ${dateLabel(item.day)}'),
                  Text(
                    money(item.amount),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      decoration: item.voided
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                ],
              ),
            ),
            if (!item.voided) const Icon(Icons.chevron_right),
          ],
        ),
      ),
    );
  }

  void details(Item i) {
    final bill = i.kind == Kind.bill, goal = i.kind == Kind.goal;
    sheet(
      ListView(
        padding: const EdgeInsets.all(20),
        shrinkWrap: true,
        children: [
          heading(i.title),
          space,
          heading(money(i.amount), size: 30),
          note(context, dateLabel(i.day)),
          space,
          if (goal) note(context, 'Target only · no money reserved.'),
          if (bill)
            FilledButton(
              onPressed: () async {
                if (await save(b.settle(i, today())) && mounted) {
                  Navigator.pop(context);
                }
              },
              child: const Text('Record full payment today'),
            ),
          TextButton(
            onPressed: () async {
              final before = b;
              if (await confirm(
                    bill || goal ? 'Remove this item?' : 'Reverse this entry?',
                    i.billIndex != null
                        ? 'Cash and the original unpaid bill will be restored.'
                        : 'Your totals will update. No funds will move.',
                    'Confirm',
                  ) &&
                  mounted &&
                  identical(plan, before)) {
                if (await save(b.reverse(i)) && mounted) Navigator.pop(context);
              }
            },
            child: Text(bill || goal ? 'Remove' : 'Reverse entry'),
          ),
        ],
      ),
    );
  }

  Widget hero() {
    final stale = b.expired(clock);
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
                          : b.lowest < 0
                          ? 'Cash short'
                          : b.room < 0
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
                        : money(b.lowest < 0 ? -b.lowest : b.room.abs()),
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
                    : 'Before ${dateLabel(b.payday)}',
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
    final bills = b.bills, ledger = b.ledger, goals = b.goals;
    switch (tab) {
      case 1:
        return [
          heading('Activity', size: 30),
          space,
          line('Opening cash', money(b.opening)),
          line('Current cash', money(b.cash)),
          space,
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: () => enter(Kind.expense),
                child: const Text('Add expense'),
              ),
              OutlinedButton(
                onPressed: () => enter(Kind.income),
                child: const Text('Add income'),
              ),
            ],
          ),
          space,
          if (ledger.isEmpty)
            note(context, 'Payments and reversals will appear here.')
          else
            ...ledger.map(tile),
        ];
      case 2:
        return [
          heading('Planner', size: 30),
          space,
          note(context, 'One-time bills · Manila dates'),
          line('Before payday', money(b.reserved)),
          space,
          FilledButton.icon(
            onPressed: () => enter(Kind.bill),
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
            ...bills.map(tile),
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
              Kind.goal,
            )
          else ...[
            FilledButton(
              onPressed: () => enter(Kind.goal),
              child: const Text('New goal'),
            ),
            space,
            ...goals.map(tile),
          ],
        ];
      case 4:
        return [
          heading('Assistant', size: 30),
          space,
          note(context, 'Answers from this plan · calculated on your device'),
          space,
          panel(context, [
            action(
              'How much can I spend?',
              Icons.wallet_outlined,
              b.expired(clock) ? settings : explain,
            ),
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
          heading('Hello, ${b.name}', size: 26),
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
                  () => enter(Kind.expense),
                ),
                quick('Income', Icons.south_west, 0, () => enter(Kind.income)),
                quick(
                  'Add bill',
                  Icons.receipt_long_outlined,
                  3,
                  () => enter(Kind.bill),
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
              Kind.bill,
            )
          else
            panel(context, bills.take(3).map(tile).toList()),
          space,
          heading('Cash overview', size: 20),
          space,
          panel(context, [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  line('Cash today', money(b.cash)),
                  line('Reserved for bills', money(b.reserved)),
                  line('Buffer', money(b.buffer)),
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
    final active = plan != null;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : failed
                ? Center(
                    child: FilledButton(
                      onPressed: load,
                      child: const Text('Could not open plan · Retry'),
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
