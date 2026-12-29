import 'dart:async';
import 'dart:math';

import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import 'accounts.dart';
import 'activity.dart';
import 'backup.dart';
import 'buy.dart';
import 'calendar.dart';
import 'cash.dart';
import 'checklist.dart';
import 'data/record_book.dart';
import 'data/records.dart';
import 'format.dart';
import 'goals.dart';
import 'inbox.dart';
import 'installments.dart';
import 'income.dart';
import 'forms.dart';
import 'phone.dart';
import 'privacy.dart';
import 'receipts.dart';
import 'reminders.dart';
import 'settings.dart';
import 'style.dart';
import 'what_if.dart';

void main() =>
    runApp(Budgetmates(store: DeviceRecords(), phone: DevicePhone()));

class Budgetmates extends StatefulWidget {
  final RecordStore store;
  final Phone phone;
  const Budgetmates({
    required this.store,
    this.phone = const NoPhone(),
    super.key,
  });
  @override
  State<Budgetmates> createState() => _BudgetmatesState();
}

class _BudgetmatesState extends State<Budgetmates> {
  Look look = Look.system;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Budgetmates',
    debugShowCheckedModeBanner: false,
    theme: theme(Brightness.light),
    darkTheme: theme(Brightness.dark),
    themeMode: switch (look) {
      Look.system => ThemeMode.system,
      Look.light => ThemeMode.light,
      Look.dark => ThemeMode.dark,
    },
    home: Payday(
      store: widget.store,
      phone: widget.phone,
      look: (next) {
        if (next != look) setState(() => look = next);
      },
    ),
  );
}

class Payday extends StatefulWidget {
  final RecordStore store;
  final Phone phone;

  /// Told which look the person chose.
  final ValueChanged<Look>? look;
  const Payday({
    required this.store,
    this.phone = const NoPhone(),
    this.look,
    super.key,
  });
  @override
  State<Payday> createState() => _PaydayState();
}

class _PaydayState extends State<Payday> with WidgetsBindingObserver {
  /// What is saved now. Open sheets follow it.
  final live = ValueNotifier<Records?>(null);
  Records? get records => live.value;
  set records(Records? next) => live.value = next;
  Records get r => records!;
  Plan get plan => r.plan;
  Available get now => availableUntilPayday(plan, clock);

  /// Why the records could not be opened.
  String? problem;
  bool loading = true, failed = false, saving = false, hidden = false;
  bool calendar = false;
  int tab = 0;
  Day clock = today();
  late final Timer timer;
  static const names = ['Home', 'Activity', 'Planner', 'Goals', 'Assistant'];
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    timer = Timer.periodic(const Duration(minutes: 1), (_) => refresh());
    start();
  }

  Future<void> start() async {
    List<Uint8List> lost;
    try {
      lost = await widget.phone.lostPhotos();
    } catch (_) {
      lost = [];
    }
    // Left behind only if the app stopped during a backup, a restore or a
    // photo.
    widget.store.clearTemp().ignore();
    if (!mounted) return;
    await load();
    if (lost.isEmpty || records == null) return;
    try {
      final entry = drafts.lastOrNull ?? newId();
      for (final photo in lost) {
        await widget.store.addPhoto(newId(), entry, photo);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Your last photo could not be kept. Take it again.'),
          ),
        );
      }
    }
    await findDrafts();
  }

  void refresh() {
    if (mounted && clock != today()) {
      setState(() => clock = today());
      applyChoices();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.hidden || AppLifecycleState.paused:
        // The phone's own PIN screen also sends the app to the back.
        if (!asking && lock()) askOnReturn = true;
      case AppLifecycleState.resumed:
        refresh();
        if (askOnReturn) unlock();
      default:
    }
  }

  /// The lock screen, while the app is locked.
  Route<void>? locked;

  /// Nothing is drawn before the first unlock, not even behind the lock.
  bool opened = false;
  bool asking = false, askOnReturn = false;
  final lockProblem = ValueNotifier<String?>(null);

  /// Covers the app when app lock is on. False when there is nothing to do.
  bool lock() {
    if (locked != null || records?.prefs.lock != true) return false;
    FocusManager.instance.primaryFocus?.unfocus();
    lockProblem.value = null;
    Navigator.of(context).push(locked = LockScreen.route(lockProblem, unlock));
    return true;
  }

  Future<void> unlock() async {
    if (asking || locked == null) return;
    askOnReturn = false;
    lockProblem.value = null;
    final result = await ask('Unlock Budgetmates');
    if (!mounted) return;
    lockProblem.value = unlockProblem(result);
    final cover = locked;
    if (result != Unlock.done || cover == null) return;
    setState(() {
      opened = true;
      locked = null;
    });
    Navigator.of(context).removeRoute(cover);
    if (homeAfter) home();
  }

  /// Closes every sheet, because they show an older plan. The lock stays.
  bool homeAfter = false;
  void home() {
    homeAfter = locked != null;
    if (!homeAfter) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  void backups() => sheet(
    BackupForm(
      widget.store,
      widget.phone,
      restore,
      saved: () =>
          save((now) => now!.copy(prefs: now.prefs.copy(backedUp: today()))),
    ),
  );

  void restore() => sheet(
    RestoreForm(
      store: widget.store,
      phone: widget.phone,
      keep: records?.prefs ?? const Preferences(),
      confirm: () async =>
          (records == null && !failed) ||
          await confirm(
            'Replace this plan?',
            'Everything in Budgetmates on this phone is replaced by the backup. This cannot be undone.',
            'Replace',
          ),
      use: useBackup,
    ),
  );

  Future<bool> useBackup() async {
    if (saving) return false;
    saving = true;
    try {
      await widget.store.useStaged();
      final next = await widget.store.load();
      widget.store.clearTemp().ignore();
      if (!mounted) return true;
      setState(() {
        records = next;
        failed = false;
        problem = null;
        opened = true;
        hidden = false;
        tab = 0;
      });
      applyChoices();
      home();
      return true;
    } catch (_) {
      await load();
      return false;
    } finally {
      saving = false;
    }
  }

  /// Asks the phone, and locks if the person left without confirming.
  Future<Unlock> ask(String why) async {
    if (asking) return Unlock.cancelled;
    asking = true;
    try {
      return await widget.phone.unlock(why);
    } catch (_) {
      return Unlock.failed;
    } finally {
      asking = false;
      final state = WidgetsBinding.instance.lifecycleState;
      if (mounted &&
          (state == AppLifecycleState.hidden ||
              state == AppLifecycleState.paused)) {
        lock();
      }
    }
  }

  List<Alert>? _alerts;
  Future<void> _phoneWork = Future.value();

  /// Gives the phone the current reminders and privacy choice.
  void applyChoices() {
    final r = records;
    widget.look?.call(r?.prefs.look ?? Look.system);
    final next = r == null ? <Alert>[] : alertsFor(r, DateTime.now());
    final hide = r?.prefs.lock ?? false;
    _phoneWork = _phoneWork.then((_) async {
      try {
        await widget.phone.hidePreview(hide);
      } catch (_) {
        // The lock itself still works.
      }
      if (listEquals(next, _alerts)) return;
      try {
        await widget.phone.setAlerts(next);
        _alerts = next;
      } catch (_) {
        _alerts = null;
        if (mounted && next.isNotEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Reminders could not be set. Open the app again to retry.',
              ),
            ),
          );
        }
      }
    });
  }

  void phoneOptions() => sheet(
    PhoneOptions(
      current: r.prefs,
      save: save,
      phone: widget.phone,
      confirm: ask,
    ),
  );

  @override
  void dispose() {
    timer.cancel();
    WidgetsBinding.instance.removeObserver(this);
    lockProblem.dispose();
    live.dispose();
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
      records = null;
      problem = e is RecordsProblem ? e.message : null;
    }
    if (!mounted) return;
    if (!failed) {
      await findDrafts();
      if (!mounted) return;
      applyChoices();
      if (records?.prefs.lock != true) opened = true;
    }
    setState(() => loading = false);
    if (!failed && !opened) {
      lock();
      await unlock();
    }
  }

  Future<bool> save(Records Function(Records? now) next) => change(next);

  /// Null deletes everything.
  Future<bool> change(Records Function(Records? now)? next) async {
    if (saving) return false;
    saving = true;
    try {
      final value = next?.call(records);
      await (value == null ? widget.store.erase() : widget.store.save(value));
      if (mounted) {
        setState(() {
          records = value;
          if (value == null) {
            tab = 0;
            hidden = false;
          }
        });
        applyChoices();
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
      // Part of it may be gone, so show what is really left.
      if (next == null) await load();
      return false;
    } finally {
      saving = false;
    }
  }

  String money(int n) => hidden ? '••••' : formatPesos(n);
  void go(int i) => setState(() => tab = i);
  Future<void> sheet(Widget child) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    elevation: 0,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x8c031e20),
    builder: (c) => Padding(
      // Clear of the keyboard, or of the phone's own bottom bar.
      padding: EdgeInsets.fromLTRB(
        12,
        0,
        12,
        12 +
            max(
              MediaQuery.viewInsetsOf(c).bottom,
              MediaQuery.viewPaddingOf(c).bottom,
            ),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(c).height * .84,
          maxWidth: 540,
        ),
        child: Material(
          color: Theme.of(c).scaffoldBackgroundColor,
          borderRadius: BorderRadius.circular(26),
          clipBehavior: Clip.antiAlias,
          child: child,
        ),
      ),
    ),
  );

  /// Asks to show amounts first when they are hidden.
  bool shown(String why) {
    if (hidden) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Show amounts to $why.')));
    }
    return !hidden;
  }

  Future<Records> addPay() async {
    await enter(Adding.pay);
    return r;
  }

  Future<void> enter(Adding? kind, {Day? on, String? draft}) async {
    if (kind == null && !shown('use the purchase preview')) return;
    await sheet(
      EntryForm(
        r,
        kind,
        save,
        on: on,
        draft: draft,
        compare: (price) => sheet(
          CompareSheet(
            r,
            save,
            addPay: addPay,
            price: price,
            later: (name, target, day) =>
                sheet(GoalForm(save, name: name, target: target, day: day)),
          ),
        ),
        photos: (id) => Receipts(
          store: widget.store,
          phone: widget.phone,
          entry: id,
          entries: {id},
          confirm: confirm,
          saved: false,
        ),
      ),
    );
    await findDrafts();
  }

  /// Entries whose photos were saved before the entry itself.
  List<String> drafts = const [];
  Set<String> get entryIds => {for (final e in plan.journal.entries) e.id};

  Future<void> findDrafts() async {
    if (records == null) return;
    List<String> next;
    try {
      next = await widget.store.drafts(entryIds);
    } catch (_) {
      // Opening an entry explains what is wrong with the photos.
      return;
    }
    if (!mounted || records == null) return;
    // An entry could have been saved while the photos were read.
    setState(() => drafts = [...next.where((d) => !entryIds.contains(d))]);
  }

  void openDraft(String id) {
    if (!shown('open this entry')) return;
    sheet(
      Builder(
        builder: (c) => ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(20),
          children: [
            sheetTitle(c, 'Unfinished entry'),
            space,
            note(
              c,
              'You added photos but did not save the entry. No amount was recorded.',
            ),
            Receipts(
              store: widget.store,
              phone: widget.phone,
              entry: id,
              entries: {id},
              confirm: confirm,
              saved: false,
            ),
            space,
            for (final (label, kind) in const [
              ('Finish as expense', Adding.expense),
              ('Finish as income', Adding.income),
            ]) ...[
              FilledButton(
                onPressed: () {
                  closeSheet(c);
                  enter(kind, draft: id);
                },
                child: Text(label),
              ),
              const SizedBox(height: 8),
            ],
            OutlinedButton(
              onPressed: () async {
                if (!await confirm(
                  'Delete these photos?',
                  'They were never part of a saved entry. This cannot be undone.',
                  'Delete',
                )) {
                  return;
                }
                try {
                  await widget.store.keepPhotos({
                    ...entryIds,
                    for (final d in drafts)
                      if (d != id) d,
                  });
                } catch (_) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Could not delete. Please retry.'),
                      ),
                    );
                  }
                  return;
                }
                if (c.mounted) closeSheet(c);
              },
              child: const Text('Delete photos'),
            ),
          ],
        ),
      ),
    ).then((_) => findDrafts());
  }

  void settings() {
    if (shown('change your plan')) {
      sheet(
        Setup(
          save,
          current: r,
          more: [
            ('Setup checklist', checklist),
            ('Accounts and net worth', accounts),
            ('Appearance', () => sheet(LookSheet(live, save))),
            ('Reminders and app lock', phoneOptions),
            ('Backup and restore', backups),
            (
              'History of changes',
              () => sheet(EditsSheet(widget.store, money)),
            ),
            (
              'Help and privacy',
              () => sheet(HelpSheet(() => sheet(const PolicySheet()))),
            ),
          ],
        ),
      );
    }
  }

  void checklist() => sheet(
    ChecklistSheet(
      live: live,
      money: money,
      save: save,
      open: (s) => switch (s) {
        SetupStep.pay => enter(Adding.pay),
        SetupStep.bills => enter(Adding.bill),
        SetupStep.accounts => accounts(),
        SetupStep.goal => enter(Adding.goal),
        SetupStep.reminders => phoneOptions(),
        SetupStep.backup => backups(),
      },
    ),
  );

  void correctCash() =>
      openAccounts(plan).length > 1 ? accounts() : correctBalance(Account.main);

  void correctBalance(String id) {
    if (!shown('correct your cash')) return;
    final a = plan.account(id)!, alone = openAccounts(plan).length == 1;
    final cash = plan.balanceOf(id)! * (a.owed ? -1 : 1);
    sheet(
      AmountForm(
        title: alone ? 'Correct cash' : 'Correct ${a.name}',
        label: alone
            ? 'Cash you have now'
            : a.owed
            ? 'You owe now'
            : 'Balance now',
        button: 'Save correction',
        facts: [
          line(alone ? 'Cash in this plan' : 'In this plan', money(cash)),
          note(
            context,
            'Use this when the real amount is different and you cannot name the entry.',
          ),
        ],
        problem: (n) => n == null
            ? 'Enter the amount you have now. Use 0 for none.'
            : n == cash
            ? 'That already matches your plan.'
            : null,
        effect: (n) =>
            'Adds a correction of ${formatPesos(n - cash)}. Your history stays.',
        next: (now, entry, n, _) =>
            now.copy(plan: now.plan.correctBalance(entry, today(), id, n)),
        save: save,
      ),
    );
  }

  void accounts() => sheet(
    AccountsSheet(
      live: live,
      money: money,
      tile: tile,
      open: openAccount,
      add: () {
        if (shown('add an account')) sheet(AccountForm(plan, save));
      },
      move: moveMoney,
    ),
  );

  void inbox() => sheet(
    InboxSheet(
      live: live,
      money: money,
      tile: tile,
      save: save,
      reminders: phoneOptions,
      open: (n) {
        final a = n.alert;
        if (a == null) return backups();
        if (a.event case final event?) return dueDetails(event);
        a.kind == AlertKind.payday ? settings() : explain();
      },
    ),
  );

  void income() => sheet(
    IncomeSheet(
      live: live,
      money: money,
      due: dueTile,
      addPay: () => enter(Adding.pay),
      addIncome: () => enter(Adding.income),
    ),
  );

  /// Records money that came back from [e].
  void refund(Entry e) {
    if (!shown('record a refund')) return;
    final most = plan.refundable(e.id);
    sheet(
      AmountForm(
        title: 'Refund',
        label: 'Amount returned',
        button: 'Record refund',
        facts: [
          line(e.title, money(e.amount)),
          if (most < e.amount) line('Can still come back', money(most)),
          note(context, 'Record it once the money is really back.'),
        ],
        accounts: openAccounts(plan),
        accountLabel: 'Returned to',
        account: plan.account(e.account)!.archived ? Account.main : e.account,
        dated: true,
        from: e.day,
        start: most,
        problem: (n) => n == null || n <= 0 || n > most
            ? 'Enter an amount up to ${formatPesos(most)}.'
            : null,
        next: (now, id, n, paid) => now.copy(
          plan: now.plan.refund(id, e.id, paid.day, n, account: paid.account),
        ),
        save: save,
      ),
    );
  }

  void moveMoney([String? from]) {
    if (shown('move money')) sheet(TransferForm(plan, save, from: from));
  }

  void openAccount(String id) {
    // The money of an open goal is managed there.
    final goal = openGoals(r).where((g) => Account.forGoal(g.id) == id);
    goal.isEmpty ? showAccount(id) : openGoal(goal.first.id);
  }

  void showAccount(String id) => sheet(
    AccountSheet(
      live: live,
      id: id,
      money: money,
      entry: entryTile,
      move: () => moveMoney(id),
      correct: () => correctBalance(id),
      edit: () => sheet(AccountForm(plan, save, old: plan.account(id))),
      archive: () => save(
        (now) => now!.copy(
          plan: now.plan.archive(id, !now.plan.account(id)!.archived),
        ),
      ),
    ),
  );

  void explain([Span span = Span.payday]) {
    if (now.window == null) return settings();
    sheet(
      CashSheet(
        plan: plan,
        span: span,
        money: money,
        open: dueDetails,
        review: () => go(2),
        correct: correctCash,
        addPay: () => enter(Adding.pay),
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
      'This erases your plan, history, bills, goals and photos on this phone. Backups you saved stay where you put them. Without a backup, this cannot be undone.',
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
    int? amount, {
    bool crossed = false,
    VoidCallback? onTap,
  }) {
    final style = TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w700,
      decoration: crossed ? TextDecoration.lineThrough : null,
    );
    // With large text, the amount goes under the name so both stay readable.
    final large = MediaQuery.textScalerOf(context).scale(10) > 12;
    final value = Text(
      amount == null ? '' : money(amount),
      textAlign: large ? TextAlign.start : TextAlign.end,
      style: style,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(17),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 17),
            child: Row(
              children: [
                badge(icon, color: color),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: style),
                      note(context, detail, size: 13),
                      if (large && amount != null) value,
                    ],
                  ),
                ),
                if (!large && amount != null) ...[
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 140),
                    child: value,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// A bill to pay, or pay to receive.
  Widget dueTile(CashEvent item) {
    final o = plan.occurrence(item.id)!, pay = item.amount > 0;
    final often = repeatLabel(o.schedule.repeat), part = plan.settled(o);
    final late = item.due < clock;
    final state = pay
        ? !o.schedule.reliable
              ? 'May come'
              : late
              ? 'Not received'
              : 'Expected'
        : late
        ? 'Overdue'
        : 'Due';
    return tile(
      pay ? Icons.south_west : Icons.receipt_long_outlined,
      pay ? 0 : 3,
      item.name,
      [
        '$state · ${dateLabel(item.due)}',
        if (often.isNotEmpty) often,
        if (part > 0) '${money(part)} ${pay ? 'received' : 'paid'}',
      ].join(' · '),
      item.amount.abs(),
      onTap: () => dueDetails(item),
    );
  }

  Widget goalTile(Goal goal) {
    final saved = plan.savedFor(goal.id);
    return tile(
      Icons.flag_outlined,
      2,
      goal.name,
      '${saved > 0 ? '${money(saved)} set aside' : 'Target'} · ${dateLabel(goal.day)}',
      goal.target,
      onTap: () => openGoal(goal.id),
    );
  }

  void whatIf() => sheet(
    WhatIfSheet(
      live: live,
      money: money,
      move: editDue,
      goal: openGoal,
      addPay: () => enter(Adding.pay),
    ),
  );

  void installments() => sheet(
    InstallmentsSheet(
      live: live,
      money: money,
      add: () {
        if (shown('add an installment plan')) sheet(LoanForm(save));
      },
      open: openLoan,
      tile: tile,
    ),
  );

  void openLoan(String id) => sheet(
    LoanSheet(
      live: live,
      id: id,
      money: money,
      payOff: () => payOff(id),
      fee: () => addFee(id),
      balance: () => correctBalance(id),
      pay: (loan) {
        final due = loan.next!;
        recordPart(
          CashEvent(
            due.id,
            due.schedule.name,
            due.day,
            due.day,
            -loan.left.first.left,
          ),
          full: true,
        );
      },
    ),
  );

  void payOff(String id) {
    if (!shown('pay this off')) return;
    final owed = -plan.balanceOf(id)!;
    sheet(
      AmountForm(
        title: 'Paid off early',
        label: 'Amount you paid',
        button: 'Record payment',
        start: owed,
        facts: [
          note(
            context,
            'Ask your lender for the exact amount first. Only record this after you paid.',
          ),
          line('Left to pay', money(owed)),
        ],
        problem: (n) => n == null || n <= 0 ? 'Enter what you paid.' : null,
        effect: (n) => n < owed
            ? 'You saved ${formatPesos(owed - n)}. Later payments are no longer due.'
            : n > owed
            ? 'Includes ${formatPesos(n - owed)} in fees. Later payments are no longer due.'
            : 'Later payments are no longer due.',
        next: (now, entry, n, paid) => now.copy(
          plan: now.plan.payOff(entry, paid.day, id, n, from: paid.account),
        ),
        accounts: openAccounts(plan, debts: false),
        save: save,
      ),
    );
  }

  void addFee(String id) {
    if (!shown('add a fee')) return;
    sheet(
      AmountForm(
        title: 'Add a late fee',
        label: 'Fee',
        button: 'Add fee',
        facts: [note(context, 'It is added to the next payment.')],
        problem: (n) => n == null || n <= 0 ? 'Enter the fee.' : null,
        next: (now, entry, n, _) =>
            now.copy(plan: now.plan.addFee(entry, today(), id, n)),
        save: save,
      ),
    );
  }

  Goal goalOf(String id) => r.goals.firstWhere((g) => g.id == id);

  void openGoal(String id) => sheet(
    Builder(
      builder: (c) => GoalSheet(
        live: live,
        id: id,
        money: money,
        add: () => moveGoalMoney(goalOf(id), aside: true),
        take: () => moveGoalMoney(goalOf(id), aside: false),
        edit: () {
          if (shown('edit this goal')) {
            sheet(GoalForm(save, old: goalOf(id)));
          }
        },
        buy: () {
          if (!shown('compare ways to buy')) return;
          closeSheet(c);
          final g = goalOf(id);
          sheet(
            CompareSheet(r, save, addPay: addPay, price: g.target, goal: g),
          );
        },
        remove: () async {
          final saved = plan.savedFor(id), entry = newId();
          if (!await confirm(
            'Remove this goal?',
            saved > 0
                ? '${money(saved)} goes back to your main cash. Your history stays.'
                : 'No money was set aside. No funds will move.',
            'Confirm',
          )) {
            return;
          }
          final ok = await save(
            (now) => now!.copy(
              plan: now.plan.closeGoal(entry, today(), id),
              goals: [for (final g in now.goals) g.id == id ? g.remove() : g],
            ),
          );
          if (ok && c.mounted) closeSheet(c);
        },
      ),
    ),
  );

  /// Sets money aside for [g], or takes it back.
  void moveGoalMoney(Goal g, {required bool aside}) {
    if (!shown('move this money')) return;
    final saved = plan.savedFor(g.id), cash = plan.balanceOf(Account.main)!;
    final gap = fundingGap(g.target, saved), free = spare(plan);
    final most = aside ? min(gap, max(cash, 0)) : saved;
    sheet(
      AmountForm(
        title: aside ? 'Set money aside' : 'Take money back',
        label: 'Amount',
        button: aside ? 'Set aside' : 'Take back',
        facts: [
          line(g.name, money(saved)),
          if (aside) line('Still to save', money(gap)),
          if (aside && free != null) line('Safe to spend', money(free)),
        ],
        problem: (n) => n == null || n <= 0 || n > most
            ? 'Enter an amount up to ${formatPesos(most)}.'
            : null,
        effect: (n) => !aside
            ? 'It counts as cash again.'
            : free == null
            ? 'It leaves your spending limit.'
            : n > free
            ? 'This is ${formatPesos(n - free)} more than you can spare before payday. Your bills or buffer would be short.'
            : 'Safe to spend goes down to ${formatPesos(free - n)}.',
        next: (now, id, n, _) => now.copy(
          plan: aside
              ? now.plan.reserve(id, today(), g.id, g.name, n)
              : now.plan.release(id, today(), g.id, n),
        ),
        save: save,
      ),
    );
  }

  /// Three months of bills, from what is entered.
  void emergencyFund() {
    if (!shown('start an emergency fund')) return;
    final month = monthlyBills(plan, clock);
    sheet(
      GoalForm(
        save,
        name: 'Emergency fund',
        target: month == 0 ? null : month * 3,
        about: month == 0
            ? 'Add your bills first to get a suggested target, or enter your own.'
            : 'Suggested: 3 months of your entered bills, at ${money(month)} a month. You can change it.',
      ),
    );
  }

  Widget entryTile(Entry e) {
    final undo = e.reverses != null, undone = plan.journal.isReversed(e.id);
    final fixed = plan.journal.correctionOf(e.id);
    final state = undo
        ? 'Undo'
        : fixed != null
        ? 'Replaced'
        : undone
        ? 'Reversed'
        : e.isCorrection
        ? e.isOpening
              ? 'Account added'
              : 'Corrected'
        : e.moves
        ? 'Moved'
        : e.refunds != null
        ? 'Refund'
        : e.arrives
        ? 'Received'
        : 'Spent';
    return tile(
      undo
          ? Icons.undo
          : e.moves
          ? Icons.swap_horiz
          : e.arrives
          ? Icons.south_west
          : Icons.north_east,
      e.moves
          ? 2
          : e.arrives
          ? 0
          : 1,
      e.title,
      [
        state,
        dateLabel(e.day),
        if (e.account != Account.main && !e.moves && !e.isOpening)
          ?plan.account(e.account)?.name,
        ?e.category?.label,
      ].join(' · '),
      e.amount,
      crossed: undone,
      onTap: () => entryDetails(e),
    );
  }

  /// What happened to an entry, and what can still be done with it.
  void entryDetails(Entry e) {
    final j = plan.journal, fixed = j.correctionOf(e.id);
    final old = e.corrects == null ? null : j[e.corrects!];
    final due = e.settles == null ? null : plan.occurrence(e.settles!);
    final counts = e.reverses == null && !j.isReversed(e.id);
    final back = plan.refunded(e.id);
    final wait = counts && back == 0 ? plan.reverseProblem(e.id) : null;
    final bought = plan.purchaseOf(e.id) != null;
    details(
      e.title,
      e.amount,
      e.day,
      about: [
        if (openAccounts(plan).length > 1 && !e.moves)
          '${e.isCorrection
              ? 'Account'
              : e.arrives
              ? 'Received in'
              : 'Paid from'}: ${accountName(plan.account(e.account)!)}',
        ?e.category?.label,
        ?e.note,
        if (back > 0)
          '${money(back)} came back. To correct or reverse this entry, reverse its refund first.',
        if (e.refunds != null)
          'Refund for the ${money(j[e.refunds!]!.amount)} spent on ${dateLabel(j[e.refunds!]!.day)}.',
        if (e.feeFor != null)
          'A late fee on ${plan.account(e.account)!.name}. It was added to the next payment.',
        ?wait,
        if (due != null)
          'For the ${due.schedule.flow == Flow.income ? 'pay expected' : 'bill due'} on ${dateLabel(due.day)}.',
        if (old != null)
          'Corrects ${old.title}, ${money(old.amount)} from ${dateLabel(old.day)}.',
        if (e.reverses != null)
          'Undoes the entry from ${dateLabel(j[e.reverses!]!.day)}.'
        else if (fixed != null)
          'Replaced by ${fixed.title}, ${money(fixed.amount)} on ${dateLabel(fixed.day)}. This one no longer counts.'
        else if (!counts)
          'Reversed on ${dateLabel(j['reverse:${e.id}']!.day)}. It no longer counts.',
      ].join('\n'),
      first: (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (e.reverses == null)
            if (hidden) ...[
              space,
              note(context, 'Show amounts to see receipt photos.'),
            ] else
              Receipts(
                store: widget.store,
                phone: widget.phone,
                entry: e.id,
                entries: {
                  for (Entry? x = e; x != null; x = j[x.corrects ?? '']) x.id,
                },
                confirm: confirm,
              ),
          if (plan.refundable(e.id) > 0) ...[
            space,
            OutlinedButton(
              onPressed: () {
                closeSheet(sheet);
                refund(e);
              },
              child: const Text('Record a refund'),
            ),
          ],
          if (counts && plan.canAmend(e.id)) ...[
            space,
            FilledButton(
              onPressed: () {
                closeSheet(sheet);
                correctEntry(e);
              },
              child: const Text('Correct entry'),
            ),
          ],
        ],
      ),
      button: counts && plan.canReverse(e.id) ? 'Reverse entry' : null,
      question: 'Reverse this entry?',
      warning: bought
          ? 'The whole purchase is undone: what you paid, what you still owe and its coming payments. No funds will move.'
          : e.feeFor != null
          ? 'The fee also comes off its payment. No funds will move.'
          : due == null
          ? 'Your totals will update. No funds will move.'
          : e.arrives
          ? 'Cash will go back, and this pay will be expected again.'
          : 'Cash and the original unpaid bill will be restored.',
      next: (now) => now.copy(plan: now.plan.reverse(e.id, today())),
    );
  }

  void correctEntry(Entry e) {
    if (shown('correct an entry')) sheet(AmendForm(plan, e, save));
  }

  void dueDetails(CashEvent item) {
    final o = plan.occurrence(item.id)!, id = newId();
    final pay = item.amount > 0, left = item.amount.abs();
    final part = plan.settled(o), repeats = !o.schedule.repeat.isOnce;
    final slot = o.schedule.find(o.id.split('@').last)!.slot;
    details(
      item.name,
      left,
      item.due,
      about: [
        if (part > 0)
          '${money(part)} of ${money(o.amount)} ${pay ? 'received' : 'paid'} so far.',
        if (o.amount != o.schedule.amount || o.day != slot.usual)
          'Changed for this date. Usually ${money(o.schedule.amount)} on ${dateLabel(slot.usual)}.',
      ].join('\n'),
      first: (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          space,
          FilledButton(
            onPressed: () async {
              // With more accounts, ask which one was used.
              if (openAccounts(plan).length > 1) {
                closeSheet(sheet);
                return recordPart(item, full: true);
              }
              final ok = await save(
                (now) => now!.copy(
                  plan: now.plan.settle(id, item.id, today(), left),
                ),
              );
              if (ok && sheet.mounted) closeSheet(sheet);
            },
            child: Text(
              pay
                  ? 'Record full pay received today'
                  : 'Record full payment today',
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () {
              closeSheet(sheet);
              recordPart(item);
            },
            child: Text(pay ? 'Received part' : 'Pay part'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () {
              closeSheet(sheet);
              editDue(o);
            },
            child: const Text('Edit'),
          ),
          if (!pay && item.due > clock + 31) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () {
                if (!shown('save for this bill')) return;
                closeSheet(sheet);
                this.sheet(
                  GoalForm(
                    save,
                    name: item.name,
                    target: left,
                    day: item.due,
                    about: 'Set a little aside on each payday, so this bill does not hit all at once. Take the money back when you pay it.',
                  ),
                );
              },
              child: const Text('Save for this bill'),
            ),
          ],
          if (repeats) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () {
                closeSheet(sheet);
                this.sheet(PauseForm(item, save));
              },
              child: const Text('Pause'),
            ),
          ],
        ],
      ),
      button: repeats ? 'Stop repeating' : 'Remove',
      question: repeats ? 'Stop this and later dates?' : 'Remove this item?',
      warning: repeats
          ? 'From ${dateLabel(item.due)} on, it is no longer expected. Your history stays.'
          : 'Your totals will update. No funds will move.',
      next: (now) => now.copy(plan: now.plan.stopAt(item.id)),
    );
  }

  void editDue(Occurrence o) {
    final pay = o.schedule.flow == Flow.income;
    if (!shown(pay ? 'edit this pay' : 'edit this bill')) return;
    sheet(EntryForm(r, pay ? Adding.pay : Adding.bill, save, change: o));
  }

  /// Dates left out on purpose. Old ones leave the list after a month.
  List<Occurrence> get skipped => [
    for (final s in plan.schedules)
      for (final o in plan.skipped(s.id))
        if (o.day >= clock + -31) o,
  ]..sort((a, b) => a.day.compareTo(b.day));

  Widget skippedTile(Occurrence o) => tile(
    Icons.event_busy_outlined,
    1,
    o.schedule.name,
    'Skipped · ${dateLabel(o.day)}',
    o.amount,
    onTap: () => details(
      o.schedule.name,
      o.amount,
      o.day,
      about: 'You skipped this date. It is not counted anywhere.',
      first: (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () async {
              final ok = await save(
                (now) => now!.copy(plan: now.plan.unskip(o.id)),
              );
              if (ok && sheet.mounted) closeSheet(sheet);
            },
            child: const Text('Bring back this date'),
          ),
          if (plan.skipped(o.schedule.id).last.day > o.day) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () async {
                final ok = await save(
                  (now) =>
                      now!.copy(plan: now.plan.resume(o.schedule.id, o.day)),
                );
                if (ok && sheet.mounted) closeSheet(sheet);
              },
              child: const Text('Bring back all from here'),
            ),
          ],
        ],
      ),
    ),
  );

  void recordPart(CashEvent item, {bool full = false}) {
    final pay = item.amount > 0, left = item.amount.abs();
    final pays = plan.occurrence(item.id)!.schedule.pays;
    if (!shown(pay ? 'record part of this pay' : 'record a part payment')) {
      return;
    }
    sheet(
      AmountForm(
        title: item.name,
        label: pay ? 'Amount received' : 'Amount paid',
        button: pay ? 'Record pay' : 'Record payment',
        facts: [
          line(pay ? 'Still expected' : 'Left to pay', money(left)),
          if (pay)
            note(context, 'If you received more, add the extra as income.'),
        ],
        problem: (n) => n == null || n <= 0 || n > left
            ? 'Enter an amount up to ${formatPesos(left)}.'
            : null,
        effect: (n) => n == left
            ? 'This settles it in full.'
            : pay
            ? '${formatPesos(left - n)} will still be missing. It is not counted until you record it.'
            : '${formatPesos(left - n)} will still be due on ${dateLabel(item.due)}.',
        accounts: [
          for (final a in openAccounts(plan, debts: !pay))
            if (a.id != pays) a,
        ],
        accountLabel: pay ? 'Received in' : 'Paid from',
        dated: true,
        start: full ? left : null,
        next: (now, id, n, paid) => now.copy(
          plan: now.plan.settle(
            id,
            item.id,
            paid.day,
            n,
            account: paid.account,
          ),
        ),
        save: save,
      ),
    );
  }

  void details(
    String title,
    int amount,
    Day day, {
    String? about,
    Widget Function(BuildContext sheet)? first,
    String? button,
    String? question,
    String? warning,
    Records Function(Records now)? next,
  }) => sheet(
    Builder(
      builder: (c) => ListView(
        padding: const EdgeInsets.all(20),
        shrinkWrap: true,
        children: [
          sheetTitle(c, title),
          space,
          heading(money(amount), size: 30),
          note(context, dateLabel(day)),
          space,
          if (about != null && about.isNotEmpty) note(context, about),
          ?first?.call(c),
          if (button != null && next != null) ...[
            space,
            OutlinedButton(
              onPressed: () async {
                final before = records;
                if (await confirm(question!, warning!, 'Confirm') &&
                    mounted &&
                    identical(records, before)) {
                  final ok = await save((now) => next(now!));
                  if (ok && c.mounted) closeSheet(c);
                }
              },
              child: Text(button),
            ),
          ],
        ],
      ),
    ),
  );

  Widget hero() {
    final a = now, stale = a.window == null;
    final gap = a.bufferGap ?? 0, short = a.cashShort ?? 0;
    return Horizon(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: Colors.white, fontSize: 15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      stale
                          ? plan.nextPayday == null
                                ? 'Payday needed'
                                : 'Payday reached'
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
                      fontSize: 39,
                      height: 1.1,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.75,
                      shadows: [
                        Shadow(color: Color(0x88003737), blurRadius: 14),
                      ],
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
              const SizedBox(height: 25),
              FilledButton.icon(
                onPressed: stale ? settings : () => explain(),
                style: FilledButton.styleFrom(
                  backgroundColor: mint,
                  foregroundColor: const Color(0xff004d46),
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  shape: const StadiumBorder(),
                ),
                iconAlignment: IconAlignment.end,
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                label: Text(
                  stale ? 'Set next payday' : 'See breakdown',
                  style: const TextStyle(fontSize: 14),
                ),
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
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: Column(
              children: [
                badge(icon, color: color),
                const SizedBox(height: 7),
                // Large text shrinks to fit instead of splitting a word.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  /// Buttons as wide as the page, one under the other.
  Widget buttons(List<Widget> all) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: all,
  );
  List<Widget> page() {
    final bills = nextDue(plan, clock), pays = nextPay(plan, clock);
    final arriving = pays.where((p) => p.due <= clock);
    final goals = r.goals.where((g) => !g.removed);
    final due = now.due;
    final curve = cashByDate(plan, clock, Span.month).forecast ?? now.window;
    switch (tab) {
      case 1:
        return [
          heading('Activity', size: 29),
          space,
          line('Opening cash', money(plan.opening!)),
          line('Current cash', money(plan.cash!)),
          space,
          buttons([
            FilledButton(
              onPressed: () => enter(Adding.expense),
              child: const Text('Add expense'),
            ),
            OutlinedButton(
              onPressed: () => enter(Adding.income),
              child: const Text('Add income'),
            ),
            OutlinedButton(
              onPressed: correctCash,
              child: const Text('Correct cash'),
            ),
          ]),
          space,
          ActivityList(journal: plan.journal, hidden: hidden, tile: entryTile),
        ];
      case 2:
        return [
          heading('Planner', size: 29),
          space,
          note(context, 'Bills and pay · Manila dates'),
          line('Until payday', due == null ? 'Set your payday' : money(due)),
          space,
          buttons([
            FilledButton(
              onPressed: () => enter(Adding.bill),
              child: const Text('Add bill'),
            ),
            OutlinedButton(
              onPressed: () => enter(Adding.pay),
              child: const Text('Add pay'),
            ),
          ]),
          space,
          Wrap(
            spacing: 8,
            children: [
              for (final (name, value) in const [
                ('List', false),
                ('Calendar', true),
              ])
                ChoiceChip(
                  label: Text(name),
                  selected: calendar == value,
                  onSelected: (_) => setState(() => calendar = value),
                ),
            ],
          ),
          space,
          if (calendar)
            CalendarView(
              plan: plan,
              now: clock,
              money: money,
              due: dueTile,
              entry: entryTile,
              addBill: (day) => enter(Adding.bill, on: day),
            )
          else ...[
            if (pays.isNotEmpty) ...[
              heading('Pay', size: 21),
              space,
              ...pays.map(dueTile),
              space,
              heading('Bills', size: 21),
              space,
            ],
            if (bills.isEmpty)
              note(
                context,
                'No bills scheduled. Include every obligation before relying on your limit.',
              )
            else
              ...bills.map(dueTile),
            if (skipped.isNotEmpty) ...[
              space,
              heading('Skipped', size: 21),
              space,
              ...skipped.map(skippedTile),
            ],
          ],
          space,
          buttons([
            OutlinedButton(
              onPressed: () => enter(null),
              child: const Text('Check a purchase'),
            ),
            OutlinedButton(
              onPressed: installments,
              child: const Text('Installments'),
            ),
            OutlinedButton(onPressed: whatIf, child: const Text('What if?')),
            OutlinedButton(
              onPressed: income,
              child: const Text('Income by month'),
            ),
          ]),
        ];
      case 3:
        return [
          heading('Goals', size: 29),
          space,
          note(
            context,
            'Set money aside for what you want. It leaves your spending limit until you need it.',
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
            buttons([
              FilledButton(
                onPressed: () => enter(Adding.goal),
                child: const Text('New savings goal'),
              ),
              if (goals.length > 1)
                OutlinedButton(
                  onPressed: () => sheet(TogetherSheet(live, money, save)),
                  child: const Text('Plan goals together'),
                ),
            ]),
            space,
            ...goals.map(goalTile),
            space,
          ],
          if (!goals.any((g) => g.name == 'Emergency fund'))
            OutlinedButton(
              onPressed: emergencyFund,
              child: const Text('Start an emergency fund'),
            ),
        ];
      case 4:
        return [
          heading('Assistant', size: 29),
          space,
          note(context, 'Answers from this plan · calculated on your device'),
          space,
          buttons([
            for (final (label, onTap) in [
              ('How much can I spend?', () => explain()),
              ('Can I afford a purchase?', () => enter(null)),
              ('Which bills are due?', () => go(2)),
            ])
              OutlinedButton(onPressed: onTap, child: Text(label)),
          ]),
        ];
      default:
        return [
          heading('Hello, ${r.name}', size: 29),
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
          for (final d in drafts.where((d) => !entryIds.contains(d)))
            tile(
              Icons.photo_camera_outlined,
              3,
              'Unfinished entry',
              'Its photos are saved. Tap to finish',
              null,
              onTap: () => openDraft(d),
            ),
          if (showsChecklist(r)) ...[
            tile(
              Icons.checklist_rounded,
              0,
              'Finish your plan',
              '${stepsDone(r)} of ${SetupStep.values.length} done',
              null,
              onTap: checklist,
            ),
            const SizedBox(height: 7),
          ],
          if (arriving.isNotEmpty) ...[
            heading('Has your pay arrived?', size: 21),
            space,
            ...arriving.map(dueTile),
            space,
          ],
          Row(
            children: [
              Expanded(child: heading('Upcoming bills', size: 21)),
              TextButton(
                onPressed: () => go(2),
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(48, 48),
                ),
                child: const Text('See all'),
              ),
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
            ...bills.take(3).map(dueTile),
          space,
          heading('Cash by date', size: 21),
          space,
          panel(context, [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (curve != null) ...[
                    if (hidden)
                      note(context, 'Show amounts to see the chart.')
                    else
                      CashCurve(curve),
                    const SizedBox(height: 10),
                  ],
                  line('Cash today', money(plan.cash!)),
                  line(
                    'Reserved for bills',
                    due == null ? 'Set your payday' : money(due),
                  ),
                  line('Buffer', money(plan.buffer!)),
                  if (openAccounts(plan).length > 1)
                    line('Net worth', money(plan.netWorth.total!)),
                  if (curve != null) ...[
                    line(
                      'Lowest cash · ${dateLabel(curve.lowestDay)}',
                      money(curve.lowest),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed: () => explain(Span.month),
                      child: const Text('See every date'),
                    ),
                  ],
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: accounts,
                    child: const Text('Accounts and net worth'),
                  ),
                ],
              ),
            ),
          ]),
          space,
          TextButton(
            onPressed: erase,
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Delete local plan'),
          ),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = records != null;
    // Locked since the start: nothing of the plan exists on screen yet.
    if (active && !opened) return const Scaffold();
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
                          const SizedBox(height: 8),
                          OutlinedButton(
                            onPressed: restore,
                            child: const Text('Restore a backup'),
                          ),
                        ],
                      ),
                    ),
                  )
                : !active
                ? Setup(save, backup: restore)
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
                            circleButton(
                              context,
                              'Alerts',
                              Icons.notifications_none_rounded,
                              inbox,
                              count: unreadCount(r, clock),
                            ),
                            const SizedBox(width: 8),
                            circleButton(
                              context,
                              'Plan settings',
                              Icons.tune_rounded,
                              settings,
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
          : DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
              ),
              child: NavigationBar(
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
                          Icons.swap_horiz,
                          Icons.calendar_month_outlined,
                          Icons.flag_outlined,
                          Icons.auto_awesome_outlined,
                        ][i],
                      ),
                      label: names[i],
                    ),
                ],
              ),
            ),
    );
  }
}
