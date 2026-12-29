import 'account.dart';
import 'day.dart';
import 'journal.dart';
import 'plan.dart';
import 'schedule.dart';

/// One installment plan or loan with a fixed number of payments.
final class Loan {
  final Account account;
  final int owed;

  /// The payments still to make, by date.
  final List<({Occurrence due, int left})> left;
  const Loan(this.account, this.owed, this.left);

  Occurrence? get next => left.firstOrNull?.due;
  Day? get end => left.lastOrNull?.due.day;

  /// Whether the payments add up to what is owed.
  bool get matches => left.fold(0, (n, p) => n + p.left) == owed;
}

/// Every plan with something left, the one that is due next first.
List<Loan> loans(Plan plan) {
  final all = <Loan>[];
  for (final a in plan.accounts.where((a) => a.owed && !a.archived)) {
    final own = plan.schedules.where((s) => s.pays == a.id);
    if (own.isEmpty || own.any((s) => s.times == null && !s.repeat.isOnce)) {
      continue;
    }
    final left = [
      for (final s in own)
        for (final x in s.slots)
          if (!x.skipped)
            if (s.occurrenceOf(x) case final o when plan.left(o) > 0)
              (due: o, left: plan.left(o)),
    ]..sort((a, b) => a.due.day.compareTo(b.due.day));
    final owed = -plan.balanceOf(a.id)!;
    if (owed > 0 || left.isNotEmpty) all.add(Loan(a, owed, left));
  }
  final last = Day(9999, 12, 31);
  return all
    ..sort((a, b) => (a.next?.day ?? last).compareTo(b.next?.day ?? last));
}

/// What all plans need each month, from this month to the last one with a
/// payment. Late payments count in this month.
List<({Day month, int due})> loanMonths(Plan plan, Day today) {
  final now = Day(today.year, today.month, 1), sums = <int>[];
  for (final loan in loans(plan)) {
    for (final p in loan.left) {
      final at = (p.due.day.year - now.year) * 12 + p.due.day.month - now.month;
      final i = at < 0 ? 0 : at;
      while (sums.length <= i) {
        sums.add(0);
      }
      sums[i] += p.left;
    }
  }
  return [for (final (i, n) in sums.indexed) (month: now.addMonths(i), due: n)];
}

/// The day of the last payment of all plans. Null when some plan has no dates
/// for all it owes, so the day is not known.
Day? debtFree(Plan plan, Day today) {
  var last = today;
  for (final l in loans(plan)) {
    if (!l.matches) return null;
    if (l.end! > last) last = l.end!;
  }
  return last;
}

extension LoanMoney on Plan {
  /// Adds a plan that is already running. Nothing is spent now: what is left
  /// to pay becomes owed.
  Plan addLoan(
    String id,
    String name,
    Day today, {
    required Day first,
    required int amount,
    required int times,
    int? finalAmount,
  }) {
    final a = Account('debt:$id', name, AccountKind.credit);
    if (account(a.id) != null) return this;
    return addAccount(
      a,
      today,
      balance: amount * (times - 1) + (finalAmount ?? amount),
    ).addSchedule(
      Schedule(
        id: '$id-due',
        name: name,
        flow: Flow.installment,
        amount: amount,
        first: first,
        repeat: Repeat.monthly([first.dayOfMonth]),
        times: times,
        finalAmount: finalAmount,
        pays: a.id,
      ),
    );
  }

  /// Pays everything that is left of a debt with [paid], once.
  ///
  /// Less than what is owed is a discount. More is a fee, which is spending.
  /// Its later dates are no longer due, until this is undone.
  Plan payOff(
    String id,
    Day day,
    String debt,
    int paid, {
    String from = Account.main,
  }) {
    final own = Entry.payingOff(debt, id);
    if (journal[own] != null) return this;
    final a = account(debt), pay = account(from);
    final owed = -(balanceOf(debt) ?? 0);
    if (a == null || !a.owed || a.archived || owed <= 0 || paid <= 0) {
      throw ArgumentError('There is nothing to pay off');
    }
    if (pay == null || pay.archived || pay.owed) {
      throw ArgumentError('Choose where the money came from');
    }
    return post(
      Entry(
        id: own,
        day: day,
        title: '${a.name} paid off',
        lines: [
          (account: from, amount: -paid),
          if (paid > owed) (account: 'expense', amount: paid - owed),
          if (paid < owed) (account: 'equity', amount: paid - owed),
          (account: debt, amount: owed),
        ],
      ),
    );
  }

  /// Adds a late fee to the next payment of a plan.
  Plan addFee(String id, Day day, String debt, int fee) {
    bool saved(Entry e) => e.feeFor != null && e.id.endsWith(':$id');
    if (journal.entries.any(saved)) return this;
    final loan = loans(this).where((l) => l.account.id == debt).firstOrNull;
    final next = loan?.next;
    if (next == null || fee <= 0) throw ArgumentError('No payment to add to');
    return spend(
      Entry.feeOn(next.id, id),
      day,
      '${loan!.account.name} fee',
      fee,
      account: debt,
    ).changeDate(next.id, amount: next.amount + fee);
  }
}
