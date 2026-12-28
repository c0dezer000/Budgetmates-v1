import 'dart:convert';

int? cents(String s) {
  final v = s.trim();
  if (!RegExp(r'^\d{1,10}(\.\d{1,2})?$').hasMatch(v)) return null;
  final parts = v.split('.');
  return int.parse(parts.first) * 100 +
      (parts.length == 1 ? 0 : int.parse(parts.last.padRight(2, '0')));
}

String peso(int n) {
  final whole = (n.abs() ~/ 100).toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]},',
  );
  final fraction = n.abs() % 100;
  return '${n < 0 ? "−" : ""}₱$whole${fraction == 0 ? "" : ".${fraction.toString().padLeft(2, '0')}"}';
}

DateTime today() {
  final now = DateTime.now().toUtc().add(const Duration(hours: 8));
  return DateTime(now.year, now.month, now.day);
}

String dateLabel(DateTime d) {
  const months = 'Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec';
  return '${months.split(" ")[d.month - 1]} ${d.day}, ${d.year}';
}

enum Kind { expense, income, bill, goal }

class Item {
  final Kind kind;
  final String title;
  final int amount;
  final DateTime day;
  final bool voided;
  final int? billIndex;
  const Item(
    this.kind,
    this.title,
    this.amount,
    this.day, {
    this.voided = false,
    this.billIndex,
  });
  Item reverse() =>
      Item(kind, title, amount, day, voided: true, billIndex: billIndex);
  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'title': title,
    'amount': amount,
    'day': day.toIso8601String(),
    'voided': voided,
    'billIndex': billIndex,
  };
  factory Item.read(Map<String, dynamic> m) => Item(
    Kind.values.byName(m['kind'] as String),
    m['title'] as String,
    m['amount'] as int,
    DateTime.parse(m['day'] as String),
    voided: m['voided'] as bool,
    billIndex: m['billIndex'] as int?,
  );
}

class Budget {
  final String name;
  final int opening, buffer;
  final DateTime payday;
  final List<Item> items;
  Budget(
    this.name,
    this.opening,
    this.buffer,
    this.payday, [
    List<Item> entries = const [],
  ]) : items = List.unmodifiable(entries);
  Budget withItems(List<Item> rows) =>
      Budget(name, opening, buffer, payday, rows);
  Budget add(Item item) => withItems([...items, item]);
  Budget reverse(Item item) =>
      withItems([for (final i in items) identical(i, item) ? i.reverse() : i]);
  Budget settle(Item bill, DateTime day) {
    if (bill.kind != Kind.bill || bill.voided || !bills.contains(bill)) {
      return this;
    }
    return add(
      Item(
        Kind.expense,
        bill.title,
        bill.amount,
        day,
        billIndex: items.indexOf(bill),
      ),
    );
  }

  List<Item> get ledger => items.reversed
      .where((i) => i.kind == Kind.expense || i.kind == Kind.income)
      .toList();
  List<Item> get bills {
    final paid = {
      for (final e in items)
        if (!e.voided && e.billIndex != null) items[e.billIndex!],
    };
    return items
        .where((i) => i.kind == Kind.bill && !i.voided && !paid.contains(i))
        .toList()
      ..sort((a, b) => a.day.compareTo(b.day));
  }

  List<Item> get goals =>
      items.where((i) => i.kind == Kind.goal && !i.voided).toList();
  int get cash => ledger
      .where((i) => !i.voided)
      .fold<int>(
        opening,
        (n, i) => n + (i.kind == Kind.income ? i.amount : -i.amount),
      );
  int get reserved => bills
      .where((i) => i.day.isBefore(payday))
      .fold<int>(0, (n, i) => n + i.amount);
  int get room => cash - buffer - reserved;

  /// Cash left once every bill before payday is paid. Below zero is a real
  /// shortfall, which is not the same as dipping into the buffer.
  int get lowest => cash - reserved;
  bool expired(DateTime day) => !payday.isAfter(day);
  DateTime? breach(int quote, DateTime day) {
    var left = cash - buffer - quote;
    if (left < 0) return day;
    for (final i in bills) {
      if (!i.day.isBefore(payday)) break;
      left -= i.amount;
      if (left < 0) return i.day.isBefore(day) ? day : i.day;
    }
    return null;
  }

  String encode() => jsonEncode({
    'v': 1,
    'name': name,
    'opening': opening,
    'buffer': buffer,
    'payday': payday.toIso8601String(),
    'items': items,
  });
  factory Budget.decode(String raw) {
    final m = jsonDecode(raw) as Map<String, dynamic>;
    if (m['v'] != 1) throw const FormatException('Unsupported plan version');
    final plan = Budget(
      m['name'] as String,
      m['opening'] as int,
      m['buffer'] as int,
      DateTime.parse(m['payday'] as String),
      (m['items'] as List<dynamic>)
          .map((e) => Item.read(e as Map<String, dynamic>))
          .toList(),
    );
    if (!plan._sound) throw const FormatException('Damaged plan');
    return plan;
  }

  /// Catches records that parse but would crash the app or change the totals.
  bool get _sound =>
      opening >= 0 &&
      buffer >= 0 &&
      items.every((i) {
        final link = i.billIndex;
        return i.amount > 0 &&
            (link == null ||
                (i.kind == Kind.expense &&
                    link >= 0 &&
                    link < items.length &&
                    items[link].kind == Kind.bill));
      });
}
