/// Where money is kept, or what is owed.
enum AccountKind {
  cash('Cash'),
  bank('Bank'),
  wallet('E-wallet'),
  savings('Savings'),
  credit('Credit card or loan');

  final String label;
  const AccountKind(this.label);
}

/// One account. The start of its ID says how its money counts, so the kind,
/// the history and the totals can never disagree.
final class Account {
  static const main = 'cash';

  /// The account every plan has. Its opening balance is the cash from setup.
  static const first = Account(main, 'Cash', AccountKind.cash);

  final String id;
  final String name;
  final AccountKind kind;

  /// The last digits of its number, to tell accounts apart. Never more than 4.
  final String? digits;
  final bool archived;
  const Account(
    this.id,
    this.name,
    this.kind, {
    this.digits,
    this.archived = false,
  });

  /// A new account. Money that is [setAside] is never counted as cash.
  factory Account.make(
    String key,
    String name,
    AccountKind kind, {
    bool setAside = false,
    String? digits,
  }) => Account(
    kind == AccountKind.credit
        ? 'debt:$key'
        : setAside || kind == AccountKind.savings
        ? 'saved:$key'
        : 'cash:$key',
    name,
    kind,
    digits: digits,
  );

  /// The account that holds the money set aside for a goal.
  static String forGoal(String goal) => 'saved:goal-$goal';
  bool get isGoal => id.startsWith('saved:goal-');

  bool get spendable => isCash(id);
  bool get owed => isDebt(id);

  static bool isCash(String id) => id == main || id.startsWith('cash:');
  static bool isDebt(String id) => id.startsWith('debt:');

  /// Whether [id] is an account of the person, not income or spending.
  static bool isOwn(String id) =>
      isCash(id) || isDebt(id) || id.startsWith('saved:');

  bool get valid =>
      isOwn(id) &&
      owed == (kind == AccountKind.credit) &&
      name.trim().isNotEmpty &&
      (digits == null || RegExp(r'^\d{1,4}$').hasMatch(digits!));

  Account archive(bool archived) =>
      Account(id, name, kind, digits: digits, archived: archived);
}
