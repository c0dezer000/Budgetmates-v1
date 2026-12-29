import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:budgetmates/data/edits.dart';
import 'package:budgetmates/data/records.dart';
import 'package:budgetmates/format.dart';
import 'package:budgetmates/phone.dart';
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
    noted.insertAll(0, editsBetween(value, next, saves));
    value = next;
  }

  final noted = <Edit>[];
  @override
  Future<List<Edit>> edits(int count) async => noted.take(count).toList();
  @override
  Future<void> erase() async {
    value = null;
    pictures.clear();
  }

  /// Photos by ID, each with the entry it belongs to.
  final pictures = <String, (String, Uint8List)>{};
  bool full = false;
  @override
  Future<List<String>> photos(Set<String> entries) async => [
    for (final MapEntry(:key, :value) in pictures.entries)
      if (entries.contains(value.$1)) key,
  ];
  @override
  Future<Uint8List?> photo(String id) async => pictures[id]?.$2;
  @override
  Future<void> addPhoto(String id, String entry, Uint8List image) async {
    if (full) throw const RecordsProblem('Your phone is full');
    pictures[id] = (entry, image);
  }

  @override
  Future<void> removePhoto(String id) async => pictures.remove(id);
  @override
  Future<void> keepPhotos(Set<String> entries) async =>
      pictures.removeWhere((_, p) => !entries.contains(p.$1));
  @override
  Future<List<String>> drafts(Set<String> entries) async => {
    for (final p in pictures.values)
      if (!entries.contains(p.$1)) p.$1,
  }.toList();

  /// The password of the last backup, and what a restore would bring.
  String? password;
  Records? inBackup;
  Records? staged;
  bool cleared = false;
  @override
  Future<File> backup(String password) async {
    this.password = password;
    return File('backup');
  }

  @override
  Future<BackupInfo> stage(File from, String password, Preferences keep) async {
    if (password != this.password) {
      throw const RecordsProblem('Wrong password');
    }
    staged = inBackup!.copy(prefs: keep);
    return (records: staged!, photos: 2);
  }

  @override
  Future<void> useStaged() async => value = staged;
  @override
  Future<void> clearTemp() async => cleared = true;
}

/// A phone whose answers the test chooses.
class FakePhone implements Phone {
  bool allowed = true, granted = true, broken = false;
  List<Alert> alerts = [];
  int sets = 0;
  bool? previewHidden;

  /// The answers to give, in order. The last one repeats.
  List<Unlock> answers = [Unlock.done];
  Completer<void>? prompt;
  int prompts = 0;
  @override
  Future<bool> alertsAllowed() async => allowed;
  @override
  Future<bool> askForAlerts() async => allowed = granted;
  @override
  Future<void> setAlerts(List<Alert> next) async {
    sets++;
    if (broken) throw StateError('alarms');
    alerts = next;
  }

  @override
  Future<Unlock> unlock(String why) async {
    prompts++;
    final answer = answers.length > 1 ? answers.removeAt(0) : answers.single;
    await prompt?.future;
    return answer;
  }

  String? savedAs;
  bool saves = true;
  File? opens = File('backup');
  List<Uint8List> picks = [];
  @override
  Future<bool> saveFile(File from, String name) async {
    if (saves) savedAs = name;
    return saves;
  }

  @override
  Future<File?> openFile() async => opens;
  @override
  Future<List<Uint8List>> pickPhotos({required bool camera}) async {
    if (camera && noCamera) {
      throw const RecordsProblem('This phone has no camera app');
    }
    cameras.add(camera);
    return picks;
  }

  bool noCamera = false;
  List<Uint8List> lost = [];
  @override
  Future<List<Uint8List>> lostPhotos() async => lost;
  final cameras = <bool>[];
  @override
  Future<void> hidePreview(bool hide) async => previewHidden = hide;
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
