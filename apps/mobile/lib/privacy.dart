import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'data/records.dart';
import 'forms.dart';
import 'phone.dart';
import 'style.dart';

/// What to tell the person when the phone did not unlock.
String? unlockProblem(Unlock result) => switch (result) {
  Unlock.done || Unlock.cancelled => null,
  Unlock.noScreenLock => 'Set a screen lock in your phone settings first, such as a PIN or fingerprint.',
  Unlock.tooManyTries => 'Too many tries. Wait a moment, then try again.',
  Unlock.failed => 'Your phone could not check your screen lock. Try again.',
};

/// Covers everything, open forms included, until the phone confirms.
class LockScreen extends StatelessWidget {
  final ValueNotifier<String?> problem;
  final VoidCallback unlock;
  const LockScreen(this.problem, this.unlock, {super.key});

  static Route<void> route(
    ValueNotifier<String?> problem,
    VoidCallback unlock,
  ) => PageRouteBuilder(
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero,
    pageBuilder: (_, _, _) => LockScreen(problem, unlock),
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) SystemNavigator.pop();
    },
    child: Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(22),
              children: [
                const Brand(),
                const SizedBox(height: 22),
                const Horizon(),
                const SizedBox(height: 28),
                heading('Budgetmates is locked', size: 29),
                space,
                note(
                  context,
                  'Use your fingerprint, face or phone screen lock to open it.',
                ),
                const SizedBox(height: 26),
                ValueListenableBuilder(
                  valueListenable: problem,
                  builder: (context, text, _) => text == null
                      ? const SizedBox()
                      : Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: warning(context, text),
                        ),
                ),
                FilledButton.icon(
                  onPressed: unlock,
                  icon: const Icon(Icons.lock_open_rounded),
                  label: const Text('Unlock'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

Widget warning(BuildContext context, String text) =>
    Text(text, style: TextStyle(color: Theme.of(context).colorScheme.error));

/// Reminders and app lock. Each choice is saved at once.
class PhoneOptions extends StatefulWidget {
  final Preferences current;
  final SaveRecords save;
  final Phone phone;
  final Future<Unlock> Function(String why) confirm;
  const PhoneOptions({
    required this.current,
    required this.save,
    required this.phone,
    required this.confirm,
    super.key,
  });
  @override
  State<PhoneOptions> createState() => _PhoneOptionsState();
}

class _PhoneOptionsState extends State<PhoneOptions>
    with WidgetsBindingObserver {
  late Preferences prefs = widget.current;
  bool busy = false, blocked = false;
  String? lockProblem;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// The person may come back from the phone's own settings.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) check();
  }

  Future<void> check() async {
    if (prefs.remind.isEmpty) return;
    final allowed = await widget.phone.alertsAllowed().catchError((_) => false);
    if (mounted) setState(() => blocked = !allowed);
  }

  /// Runs one change at a time.
  Future<void> once(Future<void> Function() work) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await work();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> change(Preferences Function(Preferences now) next) async {
    late Preferences saved;
    final ok = await widget.save((now) {
      saved = next(now!.prefs);
      return now.copy(prefs: saved);
    });
    if (ok && mounted) setState(() => prefs = saved);
  }

  Future<void> remind(bool on) => once(() async {
    if (on) {
      final allowed = await widget.phone.askForAlerts().catchError(
        (_) => false,
      );
      if (!mounted) return;
      setState(() => blocked = !allowed);
      if (!allowed) return;
    } else {
      blocked = false;
    }
    await change((p) => p.copy(remind: on ? const {0, 1} : const {}));
  });

  Future<void> day(int n, bool on) => once(() async {
    final next = {...prefs.remind};
    on ? next.add(n) : next.remove(n);
    // The switch turns them off, so one day always stays.
    if (next.isNotEmpty) await change((p) => p.copy(remind: next));
  });

  Future<void> time() => once(() async {
    final now = prefs.remindAt;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: now ~/ 60, minute: now % 60),
    );
    if (picked == null || !mounted) return;
    await change((p) => p.copy(remindAt: picked.hour * 60 + picked.minute));
  });

  Future<void> lock(bool on) => once(() async {
    final result = await widget.confirm(
      on ? 'Confirm to turn on app lock' : 'Confirm to turn off app lock',
    );
    if (!mounted) return;
    setState(() => lockProblem = unlockProblem(result));
    if (result == Unlock.done) await change((p) => p.copy(lock: on));
  });

  @override
  Widget build(BuildContext context) {
    final at = TimeOfDay(
      hour: prefs.remindAt ~/ 60,
      minute: prefs.remindAt % 60,
    );
    Widget option(String name, bool on, void Function(bool) set) =>
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(name),
          value: on,
          onChanged: busy ? null : set,
        );
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(20),
      children: [
        sheetTitle(context, 'Reminders and app lock'),
        space,
        option('Remind me about bills', prefs.remind.isNotEmpty, remind),
        if (prefs.remind.isNotEmpty) ...[
          Wrap(
            spacing: 8,
            children: [
              for (final (n, name) in const [
                (0, 'On the day'),
                (1, '1 day before'),
                (3, '3 days before'),
                (7, '7 days before'),
              ])
                FilterChip(
                  label: Text(name),
                  selected: prefs.remind.contains(n),
                  onSelected: busy ? null : (on) => day(n, on),
                ),
            ],
          ),
          space,
          OutlinedButton.icon(
            onPressed: busy ? null : time,
            icon: const Icon(Icons.schedule_rounded, size: 18),
            label: Text('Time · ${at.format(context)}'),
          ),
          space,
        ],
        if (blocked) ...[
          warning(
            context,
            'Notifications are off for Budgetmates. Turn them on in your phone settings.',
          ),
          space,
        ],
        note(
          context,
          'Manila time. They can arrive a little late and never show amounts.',
        ),
        const Divider(height: 32),
        option('Lock Budgetmates', prefs.lock, lock),
        if (lockProblem != null) ...[warning(context, lockProblem!), space],
        note(
          context,
          'Asks for your phone’s own fingerprint, face or screen lock each time you open or come back to the app. Bill names also stay out of reminders.',
        ),
      ],
    );
  }
}
