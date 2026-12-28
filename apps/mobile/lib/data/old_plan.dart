import 'dart:convert';

/// Reads the plan saved by the first app version. Only the move uses it.
enum Kind { expense, income, bill, goal }

class Item {
  final Kind kind;
  final String title;
  final int amount;
  final DateTime day;
  final bool voided;

  /// The position of the bill this payment belongs to.
  final int? billIndex;
  Item.read(Map<String, dynamic> m)
    : kind = Kind.values.byName(m['kind'] as String),
      title = m['title'] as String,
      amount = m['amount'] as int,
      day = DateTime.parse(m['day'] as String),
      voided = m['voided'] as bool,
      billIndex = m['billIndex'] as int?;
}

class Budget {
  final String name;
  final int opening, buffer;
  final DateTime payday;
  final List<Item> items;

  factory Budget.decode(String raw) {
    final m = jsonDecode(raw) as Map<String, dynamic>;
    if (m['v'] != 1) throw const FormatException('Unsupported plan version');
    final plan = Budget._(m);
    if (!plan._sound) throw const FormatException('Damaged plan');
    return plan;
  }

  Budget._(Map<String, dynamic> m)
    : name = m['name'] as String,
      opening = m['opening'] as int,
      buffer = m['buffer'] as int,
      payday = DateTime.parse(m['payday'] as String),
      items = List.unmodifiable([
        for (final e in m['items'] as List<dynamic>)
          Item.read(e as Map<String, dynamic>),
      ]);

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

  /// Unpaid bills.
  List<Item> get bills {
    final paid = {
      for (final e in items)
        if (!e.voided && e.billIndex != null) items[e.billIndex!],
    };
    return [
      for (final i in items)
        if (i.kind == Kind.bill && !i.voided && !paid.contains(i)) i,
    ];
  }

  int get goals => items.where((i) => i.kind == Kind.goal && !i.voided).length;

  int get cash => items.where((i) => !i.voided).fold(opening, (n, i) {
    return switch (i.kind) {
      Kind.income => n + i.amount,
      Kind.expense => n - i.amount,
      _ => n,
    };
  });
}
