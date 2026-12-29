import 'dart:io';

import 'package:budgetmates_money/budgetmates_money.dart' show formatPesos;
import 'package:material_ui/material_ui.dart';

import 'data/records.dart';
import 'format.dart';
import 'phone.dart';
import 'privacy.dart';
import 'style.dart';

Widget _password(
  TextEditingController text,
  String label,
  bool shown,
  VoidCallback show,
) => TextField(
  controller: text,
  obscureText: !shown,
  autocorrect: false,
  enableSuggestions: false,
  decoration: InputDecoration(
    labelText: label,
    suffixIcon: IconButton(
      tooltip: shown ? 'Hide password' : 'Show password',
      onPressed: show,
      icon: Icon(
        shown ? Icons.visibility_outlined : Icons.visibility_off_outlined,
      ),
    ),
  ),
);

String _why(Object e) => e is RecordsProblem
    ? '${e.message}.'
    : 'Something went wrong. Nothing was changed.';

/// Saves everything into one locked file, wherever the person chooses.
class BackupForm extends StatefulWidget {
  final RecordStore store;
  final Phone phone;
  final VoidCallback restore;

  /// Runs after a backup was saved.
  final VoidCallback? saved;
  const BackupForm(
    this.store,
    this.phone,
    this.restore, {
    this.saved,
    super.key,
  });
  @override
  State<BackupForm> createState() => _BackupFormState();
}

class _BackupFormState extends State<BackupForm> {
  final first = TextEditingController(), second = TextEditingController();
  bool busy = false, shown = false;
  String? error, done;
  @override
  void dispose() {
    first.dispose();
    second.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final password = first.text;
    final wrong = password.length < 10
        ? 'Use at least 10 characters.'
        : password != second.text
        ? 'The passwords do not match.'
        : null;
    setState(() {
      error = wrong;
      done = null;
      busy = wrong == null;
    });
    if (wrong != null) return;
    String? problem;
    var saved = false;
    try {
      final file = await widget.store.backup(password);
      saved = await widget.phone.saveFile(
        file,
        'budgetmates-${today()}.backup',
      );
      if (!saved) problem = 'No backup was saved.';
    } catch (e) {
      problem = _why(e);
    }
    await widget.store.clearTemp().catchError((_) {});
    if (saved) widget.saved?.call();
    if (!mounted) return;
    setState(() {
      busy = false;
      error = problem;
      if (saved) {
        done = 'Backup saved. Keep the password somewhere safe.';
        first.clear();
        second.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    void show() => setState(() => shown = !shown);
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(20),
      children: [
        sheetTitle(context, 'Backup and restore'),
        space,
        note(
          context,
          'Saves your plan, history and photos in one locked file. Keep a copy outside this phone.',
        ),
        space,
        _password(first, 'New password', shown, show),
        space,
        _password(second, 'Type it again', shown, show),
        space,
        note(
          context,
          'Make a new password just for this. If you forget it, nobody can open the backup.',
        ),
        space,
        if (error != null) ...[warning(context, error!), space],
        if (done != null) ...[
          Semantics(liveRegion: true, child: note(context, done!)),
          space,
        ],
        FilledButton(
          onPressed: busy ? null : submit,
          child: Text(busy ? 'Working…' : 'Save a backup'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: busy ? null : widget.restore,
          child: const Text('Restore a backup'),
        ),
      ],
    );
  }
}

/// Opens a backup, shows what is inside, and replaces the plan when told to.
class RestoreForm extends StatefulWidget {
  final RecordStore store;
  final Phone phone;
  final Preferences keep;

  /// Asks when there is something to replace. False means keep it.
  final Future<bool> Function() confirm;
  final Future<bool> Function() use;
  const RestoreForm({
    required this.store,
    required this.phone,
    required this.keep,
    required this.confirm,
    required this.use,
    super.key,
  });
  @override
  State<RestoreForm> createState() => _RestoreFormState();
}

class _RestoreFormState extends State<RestoreForm> {
  final password = TextEditingController();
  File? file;
  BackupInfo? found;
  bool busy = false, shown = false;
  String? error;
  @override
  void dispose() {
    password.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() work) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await work();
    } catch (e) {
      error = _why(e);
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> choose() => run(() async {
    final picked = await widget.phone.openFile();
    if (picked == null) return;
    file = picked;
    found = null;
  });

  Future<void> check() => run(() async {
    found = await widget.store.stage(file!, password.text, widget.keep);
  });

  Future<void> use() async {
    if (!await widget.confirm() || !mounted) return;
    await run(() async {
      if (!await widget.use()) error = 'Could not restore. Please retry.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final f = found;
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(20),
      children: [
        sheetTitle(context, 'Restore a backup'),
        space,
        if (f == null) ...[
          note(context, 'Choose a file that Budgetmates saved earlier.'),
          space,
          if (file != null) ...[
            _password(
              password,
              'Backup password',
              shown,
              () => setState(() => shown = !shown),
            ),
            space,
          ],
        ] else ...[
          line('Name', f.records.name),
          line('Cash', formatPesos(f.records.plan.cash!)),
          line('Entries', '${f.records.plan.journal.entries.length}'),
          line('Photos', '${f.photos}'),
          space,
          note(
            context,
            'Reminders and app lock stay as they are set on this phone.',
          ),
          space,
        ],
        if (error != null) ...[warning(context, error!), space],
        if (f != null)
          FilledButton(
            onPressed: busy ? null : use,
            child: Text(busy ? 'Working…' : 'Use this backup'),
          )
        else if (file != null)
          FilledButton(
            onPressed: busy ? null : check,
            child: Text(busy ? 'Working…' : 'Check backup'),
          ),
        if (f != null || file != null) const SizedBox(height: 8),
        OutlinedButton(
          onPressed: busy ? null : choose,
          child: Text(file == null ? 'Choose backup file' : 'Choose another'),
        ),
      ],
    );
  }
}
