import 'package:budgetmates_money/budgetmates_money.dart';

import '../format.dart';
import 'records.dart';

/// One changed value, for the history of changes. It is never edited.
final class Edit {
  /// Milliseconds since 1970. Edits saved together share it.
  final int at;
  final String action;

  /// What changed, such as the name of a bill.
  final String subject;
  final String field;
  final String? before, after;

  /// Whether the values are centavos.
  final bool money;
  const Edit(
    this.at,
    this.action,
    this.subject,
    this.field,
    this.before,
    this.after, {
    this.money = false,
  });

  List<Object?> get row => [
    at,
    action,
    subject,
    field,
    before,
    after,
    money ? 1 : 0,
  ];
}

typedef _Facts = Map<String, Object?>;

/// Marks a value as centavos.
final class _Money {
  final int amount;
  const _Money(this.amount);
}

_Money? _peso(int? n) => n == null ? null : _Money(n);
String _onOff(bool v) => v ? 'On' : 'Off';

_Facts _settings(Records r) => {
  'Name': r.name,
  'Cash at setup': _peso(r.plan.opening),
  'Buffer': _peso(r.plan.buffer),
  'Next payday': r.plan.nextPayday,
};

_Facts _choices(Preferences p) => {
  'App lock': _onOff(p.lock),
  'Reminders': p.remind.isEmpty
      ? 'Off'
      : 'Days before: ${([...p.remind]..sort()).join(', ')}',
  'Reminder time':
      '${'${p.remindAt ~/ 60}'.padLeft(2, '0')}:${'${p.remindAt % 60}'.padLeft(2, '0')}',
  'Last backup': p.backedUp,
};

String _repeat(Repeat r) => [
  if (r.isOnce) 'Once' else repeatLabel(r),
  if (r.monthDays.isNotEmpty) 'day ${r.monthDays.join(' and ')}',
].join(', ');

_Facts _schedule(Schedule s) => {
  'Name': s.name,
  'Amount': _Money(s.amount),
  'First date': s.first,
  'Repeats': _repeat(s.repeat),
  'Number of payments': s.times,
  'Last date': s.until,
  'Last amount': _peso(s.finalAmount),
  'Before deductions': _peso(s.gross),
  if (s.flow == Flow.income) 'Counted on': s.reliable ? 'Yes' : 'No',
  'Stopped from': s.stop,
  for (final MapEntry(:key, :value) in s.changes.entries) ...{
    '$key skipped': value.skipped ? 'Yes' : null,
    '$key amount': _peso(value.amount),
    '$key moved to': value.day,
  },
};

_Facts _account(Account a) => {
  'Name': a.name,
  'Type': a.kind.label,
  'Last digits': a.digits,
  'Archived': a.archived ? 'Yes' : 'No',
};

_Facts _goal(Goal g) => {
  'Name': g.name,
  'Target': _Money(g.target),
  'Date': g.day,
  'Removed': g.removed ? 'Yes' : 'No',
};

String _entry(Entry e) => switch (e) {
  _ when e.reverses != null => 'Reversed',
  _ when e.isOpening => 'Opening balance',
  _ when e.paysOff != null => 'Debt paid off',
  _ when e.isCorrection => 'Balance corrected',
  _ when e.moves => 'Money moved',
  _ when e.refunds != null => 'Refund recorded',
  _ when e.settles != null => e.arrives ? 'Pay recorded' : 'Payment recorded',
  _ => e.arrives ? 'Income recorded' : 'Expense recorded',
};

/// What saving [after] over [before] changes. Reading alerts is not a change
/// to the plan, so it is left out.
List<Edit> editsBetween(Records? before, Records after, int at) {
  final edits = <Edit>[];
  void compare(String action, String subject, _Facts was, _Facts now) {
    for (final field in {...was.keys, ...now.keys}) {
      final a = was[field], b = now[field];
      String? text(Object? v) => v is _Money ? '${v.amount}' : v?.toString();
      if (text(a) == text(b)) continue;
      edits.add(
        Edit(
          at,
          action,
          subject,
          field,
          text(a),
          text(b),
          money: a is _Money || b is _Money,
        ),
      );
    }
  }

  if (before == null) {
    compare(
      after.original == null ? 'Plan created' : 'Plan moved from version 1',
      after.name,
      const {},
      _settings(after),
    );
  } else {
    compare(
      'Settings changed',
      'Plan settings',
      _settings(before),
      _settings(after),
    );
    compare(
      'Settings changed',
      'Reminders, lock and backup',
      _choices(before.prefs),
      _choices(after.prefs),
    );
  }

  void all<T>(
    Iterable<T> was,
    Iterable<T> now,
    String Function(T) id,
    String Function(T) name,
    String Function(T) what,
    _Facts Function(T) facts,
  ) {
    final old = {for (final x in was) id(x): x};
    for (final x in now) {
      final o = old[id(x)];
      if (o == null) {
        compare('${what(x)} added', name(x), const {}, facts(x));
      } else {
        compare('${what(x)} changed', name(x), facts(o), facts(x));
      }
    }
  }

  all(
    before?.plan.accounts ?? const [Account.first],
    after.plan.accounts,
    (a) => a.id,
    (a) => a.name,
    (_) => 'Account',
    _account,
  );
  all(
    before?.plan.schedules ?? const <Schedule>[],
    after.plan.schedules,
    (s) => s.id,
    (s) => s.name,
    (s) => s.flow == Flow.income ? 'Pay' : 'Bill',
    _schedule,
  );
  all(
    before?.goals ?? const <Goal>[],
    after.goals,
    (g) => g.id,
    (g) => g.name,
    (_) => 'Goal',
    _goal,
  );
  final known = before?.plan.journal.entries.length ?? 0;
  for (final e in after.plan.journal.entries.skip(known)) {
    compare(_entry(e), e.title, const {}, {
      'Amount': _Money(e.amount),
      'Date': e.day,
    });
  }
  return edits;
}
