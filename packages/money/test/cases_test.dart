import 'dart:convert';
import 'dart:io';

import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:test/test.dart';

typedef Json = Map<String, dynamic>;

Repeat repeat(Object? v) => switch (v) {
  null || 'once' => Repeat.once,
  'weekly' => Repeat.weekly,
  'two-weeks' => Repeat.everyTwoWeeks,
  {'monthly': final List<dynamic> days, 'every': final int n} => Repeat.monthly(
    days.cast<int>(),
    every: n,
  ),
  {'monthly': final List<dynamic> days} => Repeat.monthly(days.cast<int>()),
  _ => throw FormatException('Unknown repeat', v),
};

Plan plan(Json m) => Plan(
  opening: m['opening'] as int?,
  buffer: m['buffer'] as int?,
  nextPayday: m['nextPayday'] == null
      ? null
      : Day.parse(m['nextPayday'] as String),
  schedules: [
    for (final s in (m['schedules'] as List<dynamic>).cast<Json>())
      Schedule(
        id: s['id'] as String,
        name: s['name'] as String,
        flow: Flow.values.byName(s['flow'] as String),
        amount: s['amount'] as int,
        first: Day.parse(s['first'] as String),
        repeat: repeat(s['repeat']),
        times: s['times'] as int?,
        reliable: s['reliable'] as bool? ?? true,
        pays: s['pays'] as String?,
      ),
  ],
);

Plan apply(Plan p, Json step, Day today) => switch (step) {
  {'spend': final String id, 'amount': final int n} => p.spend(
    id,
    today,
    id,
    n,
    account: step['from'] as String? ?? 'cash',
  ),
  {'account': final String id, 'balance': final int n} => p.addAccount(
    Account(
      id,
      id,
      id.startsWith('debt:') ? AccountKind.credit : AccountKind.bank,
    ),
    today,
    balance: n,
    counted: step['counted'] as bool,
  ),
  {
    'transfer': final String from,
    'to': final String to,
    'id': final String id,
    'amount': final int n,
  } =>
    p.transfer(id, today, from, to, n),
  {
    'balance': final String account,
    'id': final String id,
    'actual': final int n,
  } =>
    p.correctBalance(id, today, account, n),
  {'amend': final String id, 'amount': final int n} => p.amend(
    id,
    today,
    amount: n,
    income: step['income'] as bool?,
  ),
  {'receive': final String id, 'amount': final int n} => p.receive(
    id,
    today,
    id,
    n,
  ),
  {'refund': final String of, 'id': final String id, 'amount': final int n} =>
    p.refund(id, of, today, n),
  {'pause': final String due, 'until': final String day} => p.pause(
    due,
    Day.parse(day),
  ),
  {'change': final String due} => p.changeDate(
    due,
    amount: step['amount'] as int?,
    day: step['day'] == null ? null : Day.parse(step['day'] as String),
  ),
  {'skip': final String due} => p.skip(due),
  {'unskip': final String due} => p.unskip(due),
  {'stop': final String due} => p.stopAt(due),
  {'changeFrom': final String due, 'id': final String id} => p.changeFrom(
    due,
    id,
    name: id,
    amount: step['amount'] as int,
    day: Day.parse(step['day'] as String),
    repeat: repeat(step['repeat']),
    times: step['times'] as int?,
  ),
  {'reverse': final String id} => p.reverse(id, today),
  {'settle': final String due, 'id': final String id, 'amount': final int n} =>
    p.settle(id, due, today, n, account: step['from'] as String? ?? 'cash'),
  {'correct': final String id, 'cash': final int n} => p.correctCash(
    id,
    today,
    n,
  ),
  {'loan': final String id, 'amount': final int n, 'times': final int times} =>
    p.addLoan(
      id,
      id,
      today,
      first: Day.parse(step['first'] as String),
      amount: n,
      times: times,
      finalAmount: step['last'] as int?,
    ),
  {'payOff': final String loan, 'id': final String id, 'amount': final int n} =>
    p.payOff(id, today, 'debt:$loan', n),
  {'fee': final String loan, 'id': final String id, 'amount': final int n} =>
    p.addFee(id, today, 'debt:$loan', n),
  _ => throw FormatException('Unknown step', step),
};

Purchase purchase(Json m) {
  final i = m['installments'] as Json?, r = m['running'] as Json?;
  return Purchase(
    day: Day.parse(m['day'] as String),
    price: m['price'] as int,
    installments: i == null
        ? null
        : (
            count: i['count'] as int,
            amount: i['amount'] as int,
            dueDay: i['dueDay'] as int,
            finalAmount: null,
          ),
    running: r == null
        ? null
        : (amount: r['amount'] as int, dueDay: r['dueDay'] as int),
  );
}

Json forecastFacts(Forecast f, Json want) => {
  'firstBelowBuffer': f.firstBelowBuffer?.toString(),
  'firstShort': f.firstShort?.toString(),
  'missedPay': [for (final o in f.missedPay) o.id],
  'dips': [
    for (final d in f.dips)
      {
        'day': '${d.day}',
        'cash': d.cash,
        'bufferGap': d.bufferGap,
        'cashShort': d.cashShort,
      },
  ],
  'cashOn': {
    for (final day in (want['cashOn'] as Json? ?? {}).keys)
      day: f.cashOn(Day.parse(day)),
  },
};

Json answer(Json c, Plan p, Day today) {
  final want = c['expect'] as Json;
  final facts = <String, dynamic>{
    'cash': p.cash,
    'entries': p.journal.entries.length,
    'balances': {
      for (final id in (want['balances'] as Json? ?? {}).keys)
        id: p.balanceOf(id),
    },
    'refundable': {
      for (final id in (want['refundable'] as Json? ?? {}).keys)
        id: p.refundable(id),
    },
    'worth': [
      p.netWorth.liquid,
      p.netWorth.saved,
      p.netWorth.owed,
      p.netWorth.total,
    ],
    'left': {
      for (final id in (want['left'] as Json? ?? {}).keys)
        id: p.left(p.occurrence(id)!),
    },
  };
  switch (c['ask']) {
    case 'available':
      final a = availableUntilPayday(
        p,
        today,
        trying: c['purchase'] == null ? null : purchase(c['purchase'] as Json),
      );
      facts.addAll({
        'available': a.amount,
        'bufferGap': a.bufferGap,
        'cashShort': a.cashShort,
        'missing': a.missing,
        'payday': a.payday?.toString(),
        'lowest': a.window?.lowest,
        'lowestDay': a.window?.lowestDay.toString(),
      });
    case 'by date':
      final span = Span.values.byName(c['span'] as String);
      final v = cashByDate(p, today, span), f = v.forecast;
      if (f != null) facts.addAll(forecastFacts(f, want));
      facts.addAll({
        'missing': v.missing,
        'end': f?.end.toString(),
        'cashIn': f?.cashIn,
        'cashOut': f?.cashOut,
        'closing': f?.closing,
        'lowest': f?.lowest,
        'lowestDay': f?.lowestDay.toString(),
        'firstCause': f?.firstCause?.id,
        'days': f == null
            ? null
            : [
                for (final d in f.days)
                  ['${d.day}', d.opening, d.lowest, d.closing],
              ],
      });
    case 'loans':
      facts.addAll({
        'owed': loans(p).fold<int>(0, (n, l) => n + l.owed),
        'months': [for (final m in loanMonths(p, today)) m.due],
        'free': debtFree(p, today)?.toString(),
      });
    case 'income':
      final i = incomeOf(p, today, Day.parse(c['month'] as String));
      facts.addAll({
        'other': i.other,
        'sources': [
          for (final s in i.sources)
            [s.name, s.expected, s.possible, s.received, s.late],
        ],
      });
    case 'reminders':
      facts['reminders'] = [
        for (final r in billReminders(p, today, {
          ...(c['days'] as List).cast<int>(),
        }, Day.parse(c['until'] as String)))
          [
            '${r.day}',
            '${r.due}',
            [for (final b in r.bills) b.id],
          ],
      ];
    case 'calendar':
      final m = calendarMonth(p, today, Day.parse(c['month'] as String));
      final byDay = {for (final d in m.days) '${d.day}': d};
      Json pick(String k, Object? Function(CalendarDay) of) => {
        for (final day in (want[k] as Json? ?? {}).keys) day: of(byDay[day]!),
      };
      facts.addAll({
        'count': m.days.length,
        'missing': m.missing,
        'knownUntil': m.knownUntil.toString(),
        'cash': pick(
          'cash',
          (d) => d.closing == null ? null : [d.opening, d.lowest, d.closing],
        ),
        'due': pick('due', (d) => [for (final e in d.events) e.id]),
        'waiting': pick('waiting', (d) => [for (final e in d.waiting) e.id]),
        'recorded': pick('recorded', (d) => [for (final e in d.entries) e.id]),
      });
    case 'forecast':
      final f = forecast(p, today, Day.parse(c['until'] as String))!;
      facts.addAll(forecastFacts(f, want));
    case 'purchase':
      final q = purchase(c['purchase'] as Json);
      facts.addAll(forecastFacts(checkPurchase(p, today, q).after!, want));
      facts.addAll({
        'safeDay': earliestSafeDay(p, today, q)?.toString(),
        'premium': q.premium,
        'total': q.totalOver(12),
      });
    case 'purchase check':
      final q = purchase(c['purchase'] as Json);
      final check = checkPurchase(p, today, q);
      facts.addAll({
        'missing': check.missing,
        'safe': check.safe,
        'safeDay': earliestSafeDay(p, today, q)?.toString(),
      });
    case 'due':
      final months = want['months'] as Json;
      final due = {for (final m in months.keys) m: 0};
      final flow = Flow.values.byName(c['flow'] as String);
      for (final s in p.schedules.where((s) => s.flow == flow)) {
        for (final o in s.through(Day.parse('${months.keys.last}-28'))) {
          final m = '${o.day}'.substring(0, 7);
          due[m] = due[m]! + p.left(o);
        }
      }
      facts.addAll({
        'months': due,
        'sum': due.values.fold<int>(0, (a, b) => a + b),
      });
    default:
      fail('Unknown question ${c['ask']}');
  }
  return facts;
}

void main() {
  final files = Directory('cases').listSync().whereType<File>().toList();
  test('case files are found', () => expect(files.length, 12));
  for (final file in files) {
    final m = jsonDecode(file.readAsStringSync()) as Json;
    final today = Day.parse(m['today'] as String);
    group(file.uri.pathSegments.last, () {
      for (final c in (m['cases'] as List<dynamic>).cast<Json>()) {
        test(c['name'] as String, () {
          var p = plan((c['plan'] ?? m['plan']) as Json);
          for (final s in (c['do'] as List<dynamic>? ?? []).cast<Json>()) {
            p = apply(p, s, today);
          }
          final want = c['expect'] as Json, got = answer(c, p, today);
          for (final k in want.keys) {
            expect(got.containsKey(k), isTrue, reason: 'nothing answers $k');
            if (k == 'dips' && (want[k] as List<dynamic>).isNotEmpty) {
              // Later dips are allowed. The listed ones must come first.
              final dips = got[k] as List<dynamic>;
              expect(dips.length, (want[k] as List<dynamic>).length);
            }
            expect(got[k], want[k], reason: k);
          }
        });
      }
    });
  }
}
