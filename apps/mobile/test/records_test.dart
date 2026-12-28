import 'dart:convert';
import 'dart:io';

import 'package:budgetmates/budget.dart';
import 'package:budgetmates/data/first_version.dart';
import 'package:budgetmates/data/record_book.dart';
import 'package:budgetmates/data/records.dart';
import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

class FakeSecrets implements Secrets {
  final Map<String, String> values = {};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
}

final today = Day(2027, 1, 2);
final key = 'ab' * 32;

Records sample() => Records(
  'Test',
  Plan(
        opening: 1500000,
        buffer: 100000,
        schedules: [
          Schedule(
            id: 'pay',
            name: 'Pay',
            flow: Flow.income,
            amount: 1500000,
            first: Day(2027, 1, 15),
            repeat: Repeat.monthly([1, 15]),
          ),
          Schedule(
            id: 'loan',
            name: 'Zebra monitor',
            flow: Flow.installment,
            amount: 220000,
            first: Day(2027, 1, 10),
            repeat: Repeat.monthly([10]),
            times: 4,
            finalAmount: 170000,
          ),
          Schedule(
            id: 'gig',
            name: 'Side job',
            flow: Flow.income,
            amount: 5,
            first: Day(2027, 1, 9),
            repeat: Repeat.weekly,
            until: Day(2027, 5, 1),
            reliable: false,
          ),
        ],
      )
      .spend('a', today, 'Lunch', 35000)
      .reverse('a', today + 1)
      .settle('b', 'loan@2027-01-10', today, 100000)
      .correctCash('c', today, 1450000),
  goals: [Goal('g', 'Laptop', 4500000, Day(2027, 8, 2))],
);

/// Every kind of record the first version could hold.
Budget firstVersion() {
  DateTime d(int day) => DateTime(2027, 1, day);
  var b = Budget('Test', 1500000, 100000, d(15), [
    Item(Kind.bill, 'Rent', 600000, d(5)),
    Item(Kind.bill, 'Monitor', 220000, d(10)),
    Item(Kind.bill, 'Old bill', 90000, d(11)),
    Item(Kind.goal, 'Laptop', 4500000, d(30)),
    Item(Kind.goal, 'Dropped', 100, d(30)),
    Item(Kind.income, 'Gift', 5000, d(1)),
    Item(Kind.expense, 'Lunch', 35000, d(2)),
  ]);
  b = b.reverse(b.items[6]).reverse(b.items[4]);
  // Paid, undone and paid again.
  b = b.settle(b.items[0], d(2));
  b = b.reverse(b.items.last);
  b = b.settle(b.items[0], d(3));
  // Paid, undone, then removed.
  b = b.settle(b.items[2], d(2));
  b = b.reverse(b.items.last);
  return b.reverse(b.items[2]);
}

void main() {
  late Directory folder;
  late File file;
  late FakeSecrets secrets;
  final opened = <RecordFile>[];
  RecordFile open([String? k]) {
    final f = RecordFile.open(file, k ?? key);
    opened.add(f);
    return f;
  }

  setUp(() {
    folder = Directory.systemTemp.createTempSync('budgetmates_test');
    file = File('${folder.path}/records.db');
    secrets = FakeSecrets();
  });
  tearDown(() {
    for (final f in opened) {
      f.close();
    }
    opened.clear();
    folder.deleteSync(recursive: true);
  });

  final problem = throwsA(isA<RecordsProblem>());

  group('encrypted file', () {
    test('everything comes back the same', () {
      final f = open();
      expect(f.read(), isNull);
      f
        ..save(sample())
        ..close();
      final back = open().read()!;
      expect(back.sameAs(sample()), isTrue);
      expect(back.plan.cash, 1450000);
      expect(back.plan.journal['reverse:a']!.reverses, 'a');
    });
    test('names, amounts and SQL cannot be read from the file', () {
      open()
        ..save(sample())
        ..close();
      final text = latin1.decode(file.readAsBytesSync());
      for (final s in ['Zebra', 'Lunch', 'CREATE TABLE', 'SQLite format']) {
        expect(text.contains(s), isFalse, reason: s);
      }
    });
    test('another key or a damaged file is refused and left alone', () {
      open()
        ..save(sample())
        ..close();
      final good = file.readAsBytesSync();
      expect(() => open('cd' * 32), problem);
      expect(() => open('short'), problem);
      expect(file.readAsBytesSync(), good);
      for (final at in [10, good.length ~/ 2, good.length - 50]) {
        final bad = [...good]..[at] ^= 1;
        file.writeAsBytesSync(bad);
        expect(() => open().read(), problem, reason: 'byte $at');
        expect(file.readAsBytesSync(), bad);
      }
      file.writeAsBytesSync(good.sublist(0, good.length ~/ 2));
      expect(() => open().read(), problem);
      file.writeAsBytesSync(good);
      expect(open().read()!.sameAs(sample()), isTrue);
    });
    test('records from a newer app are refused', () {
      open()
        ..db.userVersion = 99
        ..close();
      expect(open, problem);
    });
    test('a save that fails halfway changes nothing', () {
      final f = open()..save(sample());
      f.db.execute('''
        CREATE TEMP TRIGGER stop BEFORE INSERT ON lines
        WHEN NEW.n = 1 BEGIN SELECT RAISE(ABORT, 'power cut'); END''');
      final next = Records(
        'Changed',
        sample().plan.spend('z', today, 'Dinner', 100),
        goals: sample().goals,
      );
      expect(() => f.save(next), throwsA(isA<SqliteException>()));
      expect(f.read()!.sameAs(sample()), isTrue);
      f.db.execute('DROP TRIGGER stop');
      f.save(next);
      expect(f.read()!.sameAs(next), isTrue);
    });
    test('saved history cannot be edited, dropped or replaced', () {
      final f = open()..save(sample());
      final p = sample().plan;
      expect(
        () => f.save(Records('Test', Plan(opening: 1, buffer: 1))),
        problem,
      );
      expect(
        () => f.save(
          Records('Test', Plan(opening: 1, buffer: 1, journal: p.journal)),
        ),
        problem,
      );
      for (final sql in [
        "UPDATE entries SET title = 'x'",
        'DELETE FROM lines',
        'UPDATE lines SET amount = amount * 2',
        'DELETE FROM entries',
      ]) {
        expect(() => f.db.execute(sql), throwsA(isA<SqliteException>()));
      }
      expect(f.read()!.sameAs(sample()), isTrue);
    });
    test('records that do not add up are never shown', () {
      final f = open()..save(sample());
      f.db.execute(
        "INSERT INTO entries VALUES (99, 'q', '2027-01-02', 'q', NULL, NULL)",
      );
      f.db.execute("INSERT INTO lines VALUES ('q', 0, 'cash', 5)");
      expect(f.read, problem);
    });
  });

  group('moving the first version', () {
    test('every record and total is kept', () {
      final old = firstVersion(), r = fromFirstVersion(old.encode());
      expect(r.plan.cash, old.cash);
      expect(availableUntilPayday(r.plan, today).amount, old.room);
      expect(r.plan.left(r.plan.occurrence('v1-0@2027-01-05')!), 0);
      expect(r.plan.left(r.plan.occurrence('v1-1@2027-01-10')!), 220000);
      expect(r.plan.occurrence('v1-2@2027-01-11'), isNull);
      expect(r.plan.schedules.map((s) => s.name), contains('Old bill'));
      expect([for (final g in r.goals) g.removed], [false, true]);
      expect(r.original, old.encode());
    });
    test('the plan from the owner\'s phone test', () {
      final old = Budget('Zero', 0, 0, DateTime(2027, 1, 15), [
        Item(Kind.income, 'Test', 1400000, DateTime(2026, 12, 28)),
        Item(Kind.bill, 'Rent', 600000, DateTime(2026, 12, 31)),
        Item(Kind.bill, 'Monitor', 220000, DateTime(2027, 1, 5)),
        Item(Kind.bill, 'Essentials', 300000, DateTime(2027, 1, 7)),
      ]);
      final r = fromFirstVersion(old.encode());
      expect(availableUntilPayday(r.plan, Day(2026, 12, 28)).amount, 280000);
    });
    test(
      'moves once, confirms, and clears the old copy on a later start',
      () async {
        final raw = firstVersion().encode();
        secrets.values[RecordBook.firstVersionName] = raw;
        var book = RecordBook(file, secrets);
        final moved = (await book.load())!;
        expect(secrets.values[RecordBook.firstVersionName], raw);
        book.close();
        book = RecordBook(file, secrets);
        expect((await book.load())!.sameAs(moved), isTrue);
        expect(
          secrets.values.containsKey(RecordBook.firstVersionName),
          isFalse,
        );
        book.close();
        book = RecordBook(file, secrets);
        expect((await book.load())!.original, raw);
        book.close();
      },
    );
    test('stopped before the save, it starts again', () async {
      secrets.values[RecordBook.firstVersionName] = firstVersion().encode();
      secrets.values[RecordBook.keyName] = key;
      open().close(); // An empty file is all that was left behind.
      final book = RecordBook(file, secrets);
      expect((await book.load())!.plan.cash, firstVersion().cash);
      book.close();
    });
    test('a damaged old plan is refused and kept', () async {
      const bad = '{"v":1,"name":"T"';
      secrets.values[RecordBook.firstVersionName] = bad;
      final book = RecordBook(file, secrets);
      await expectLater(book.load(), throwsA(anything));
      expect(secrets.values[RecordBook.firstVersionName], bad);
      book.close();
    });
    test('the stored copy of the old plan cannot be lost', () {
      final f = open(), r = fromFirstVersion(firstVersion().encode());
      f.save(r);
      expect(() => f.save(Records(r.name, r.plan, goals: r.goals)), problem);
      expect(f.read()!.original, r.original);
    });
    test('newer records win over an old copy', () async {
      secrets.values[RecordBook.firstVersionName] = firstVersion().encode();
      var book = RecordBook(file, secrets);
      final moved = (await book.load())!;
      final next = Records(
        moved.name,
        moved.plan.spend('n', today, 'New', 1),
        goals: moved.goals,
        original: moved.original,
      );
      await book.save(next);
      book.close();
      book = RecordBook(file, secrets);
      expect((await book.load())!.sameAs(next), isTrue);
      book.close();
    });
  });

  group('phone storage', () {
    test('a new install is empty', () async {
      final book = RecordBook(file, secrets);
      expect(await book.load(), isNull);
      book.close();
    });
    test('a missing key or file is reported, never replaced', () async {
      final book = RecordBook(file, secrets);
      await book.save(sample());
      book.close();
      final bytes = file.readAsBytesSync();
      final kept = secrets.values.remove(RecordBook.keyName)!;
      await expectLater(RecordBook(file, secrets).load(), problem);
      expect(secrets.values.containsKey(RecordBook.keyName), isFalse);
      expect(file.readAsBytesSync(), bytes);
      secrets.values[RecordBook.keyName] = kept;
      file.renameSync('${file.path}.away');
      await expectLater(RecordBook(file, secrets).load(), problem);
      expect(file.existsSync(), isFalse);
    });
    test('each install gets its own key', () async {
      final other = FakeSecrets();
      final a = RecordBook(file, secrets);
      final b = RecordBook(File('${folder.path}/b.db'), other);
      await a.load();
      await b.load();
      expect(
        secrets.values[RecordBook.keyName],
        isNot(other.values[RecordBook.keyName]),
      );
      a.close();
      b.close();
    });
    test('erase leaves nothing behind and the app starts empty', () async {
      secrets.values[RecordBook.firstVersionName] = firstVersion().encode();
      final book = RecordBook(file, secrets);
      await book.load();
      await book.erase();
      expect(secrets.values, isEmpty);
      expect(folder.listSync(), isEmpty);
      expect(await book.load(), isNull);
      book.close();
    });
  });
}
