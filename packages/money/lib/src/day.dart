/// A calendar day with no time and no time zone.
final class Day implements Comparable<Day> {
  /// Whole days since 1 January 1970.
  final int number;
  const Day._(this.number);

  factory Day(int year, int month, int day) {
    final d = DateTime.utc(year, month, day);
    if (d.year != year || d.month != month || d.day != day) {
      throw FormatException('Not a real day: $year-$month-$day');
    }
    return Day._(d.millisecondsSinceEpoch ~/ _msPerDay);
  }

  /// Uses the last day of the month when [day] does not exist in it.
  factory Day.clamped(int year, int month, int day) {
    final last = DateTime.utc(year, month + 1, 0).day;
    return Day(year, month, day < last ? day : last);
  }

  factory Day.parse(String s) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s);
    if (m == null) throw FormatException('Expected YYYY-MM-DD', s);
    return Day(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  }

  /// The day in Manila, which is always eight hours ahead of UTC.
  factory Day.manila(DateTime moment) {
    final d = moment.toUtc().add(const Duration(hours: 8));
    return Day(d.year, d.month, d.day);
  }

  static const _msPerDay = 86400000;
  DateTime get _utc =>
      DateTime.fromMillisecondsSinceEpoch(number * _msPerDay, isUtc: true);
  int get year => _utc.year;
  int get month => _utc.month;
  int get dayOfMonth => _utc.day;

  /// 0 for Sunday to 6 for Saturday.
  int get weekday => (number + 4) % 7;

  Day operator +(int days) => Day._(number + days);
  bool operator <(Day other) => number < other.number;
  bool operator <=(Day other) => number <= other.number;
  bool operator >(Day other) => number > other.number;
  bool operator >=(Day other) => number >= other.number;

  /// The last day of its month.
  bool get endsMonth => (this + 1).dayOfMonth == 1;

  Day get monthEnd => Day.clamped(year, month, 31);

  Day addMonths(int months) {
    final index = year * 12 + month - 1 + months;
    return Day.clamped(index ~/ 12, index % 12 + 1, dayOfMonth);
  }

  @override
  int compareTo(Day other) => number.compareTo(other.number);
  @override
  bool operator ==(Object other) => other is Day && other.number == number;
  @override
  int get hashCode => number;
  @override
  String toString() => isoDay(year, month, dayOfMonth);
}

String isoDay(int year, int month, int day) =>
    '${'$year'.padLeft(4, '0')}-${'$month'.padLeft(2, '0')}-${'$day'.padLeft(2, '0')}';
