import 'dart:async';
import 'dart:convert';

import 'package:budgetmates/data/records.dart';
import 'package:budgetmates/format.dart';
import 'package:budgetmates_money/budgetmates_money.dart';

/// Keeps records in memory. A gate can hold a save open or make it fail.
class MemoryRecords implements RecordStore {
  Records? value;
  int saves = 0;
  Completer<void>? gate;
  MemoryRecords([this.value]);
  @override
  Future<Records?> load() async => value;
  @override
  Future<void> save(Records next) async {
    saves++;
    await gate?.future;
    value = next;
  }

  @override
  Future<void> erase() async => value = null;
}

Schedule bill(String name, int amount, int inDays) => Schedule(
  id: 'bill-$name',
  name: name,
  flow: Flow.bill,
  amount: amount,
  first: today() + inDays,
);

/// Pay is 13 days ahead, as in the owner's reproducible check.
Records records({
  int cash = 1500000,
  int buffer = 100000,
  List<Schedule>? bills,
}) => Records(
  'Test',
  Plan(
    opening: cash,
    buffer: buffer,
    nextPayday: today() + 13,
    schedules:
        bills ??
        [
          bill('Rent', 600000, 3),
          bill('Monitor', 220000, 8),
          bill('Essentials', 300000, 10),
        ],
  ),
);

/// The exact text the first app version saved.
String firstPlan({
  int opening = 1500000,
  int buffer = 100000,
  String payday = '2027-01-15',
  List<Map<String, Object?>> items = const [],
}) => jsonEncode({
  'v': 1,
  'name': 'Test',
  'opening': opening,
  'buffer': buffer,
  'payday': '${payday}T00:00:00.000',
  'items': items,
});

Map<String, Object?> item(
  String kind,
  String title,
  int amount,
  String day, {
  bool voided = false,
  int? bill,
}) => {
  'kind': kind,
  'title': title,
  'amount': amount,
  'day': '${day}T00:00:00.000',
  'voided': voided,
  'billIndex': bill,
};
