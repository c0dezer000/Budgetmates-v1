import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Size;

import 'package:budgetmates/data/first_version.dart';
import 'package:budgetmates/data/record_book.dart';
import 'package:budgetmates/data/records.dart';
import 'package:budgetmates/format.dart' as format;
import 'package:budgetmates/main.dart';
import 'package:budgetmates/style.dart' show Horizon;
import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Icons, TextField, UniqueKey;
import 'package:sqlite3/sqlite3.dart';

import 'helpers.dart';

class FakeSecrets implements Secrets {
  final Map<String, String> values = {};
  bool full = false;

  /// This one cannot be deleted.
  String? keep;
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async {
    if (full) throw StateError('storage');
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    if (key == keep) throw StateError('storage');
    values.remove(key);
  }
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
final firstVersion = firstPlan(
  items: [
    item('bill', 'Rent', 600000, '2027-01-05'),
    item('bill', 'Monitor', 220000, '2027-01-10'),
    item('bill', 'Old bill', 90000, '2027-01-11', voided: true),
    item('goal', 'Laptop', 4500000, '2027-01-30'),
    item('goal', 'Dropped', 100, '2027-01-30', voided: true),
    item('income', 'Gift', 5000, '2027-01-01'),
    item('expense', 'Lunch', 35000, '2027-01-02', voided: true),
    // Paid, undone and paid again.
    item('expense', 'Rent', 600000, '2027-01-02', voided: true, bill: 0),
    item('expense', 'Rent', 600000, '2027-01-03', bill: 0),
    // Paid, undone, then removed.
    item('expense', 'Old bill', 90000, '2027-01-02', voided: true, bill: 2),
  ],
);

/// The amount on the main card. The lowest cash can be the same number.
Finder safeToSpend(String amount) =>
    find.descendant(of: find.byType(Horizon), matching: find.text(amount));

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
    test('a corrected payment and its links come back the same', () {
      final before = sample(), first = open()..save(before);
      final fixed = before.copy(
        plan: before.plan.amend('b', today + 1, amount: 50000),
      );
      first
        ..save(fixed)
        ..close();
      final again = open().read()!;
      expect(again.sameAs(fixed), isTrue);
      expect(again.plan.cash, before.plan.cash! + 50000);
      final link = again.plan.journal.correctionOf('b')!;
      expect((link.corrects, link.cash), ('b', -50000));
    });
    test('reminders and app lock come back the same', () {
      final next = sample().copy(
        prefs: const Preferences(remind: {3, 0}, remindAt: 1110, lock: true),
      );
      open()
        ..save(next)
        ..close();
      final again = open().read()!;
      expect(again.sameAs(next), isTrue);
      expect(again.prefs.remind, {0, 3});
      expect((again.prefs.remindAt, again.prefs.lock), (1110, true));
    });
    test('the order of goals survives a reopen', () {
      final first = sample();
      final trip = Goal('t', 'Trip', 500000, Day(2027, 9, 1));
      open()
        ..save(first.copy(goals: [...first.goals, trip]))
        ..save(first.copy(goals: [trip, ...first.goals]))
        ..close();
      expect(open().read()!.goals.map((g) => g.name), ['Trip', 'Laptop']);
    });
    test('records from before reminders open with both off', () {
      final old = open()..save(sample());
      for (final c in ['remind', 'remind_at', 'app_lock']) {
        old.db.execute('ALTER TABLE settings DROP COLUMN $c');
      }
      old.db.execute('ALTER TABLE goals DROP COLUMN place');
      old.db.execute('ALTER TABLE schedules DROP COLUMN every_months');
      old.db.execute('DROP TABLE edits');
      old.db.execute('ALTER TABLE settings DROP COLUMN look');
      old.db.execute('ALTER TABLE settings DROP COLUMN checklist');
      old.db.execute('DROP TABLE accounts');
      old.db.execute('DROP TABLE inbox');
      old.db.execute('ALTER TABLE entries DROP COLUMN refunds');
      old.db.execute('ALTER TABLE schedules DROP COLUMN gross');
      old.db.execute('ALTER TABLE settings DROP COLUMN backed_up');
      old.db.execute('ALTER TABLE schedules DROP COLUMN pays');
      for (final c in ['category', 'note']) {
        old.db.execute('ALTER TABLE entries DROP COLUMN $c');
      }
      for (final c in ['stop', 'changes']) {
        old.db.execute('ALTER TABLE schedules DROP COLUMN $c');
      }
      old.db.userVersion = 1;
      // Version 0.3.0 did not mark its files.
      old.db.execute('PRAGMA application_id = 0');
      old.close();
      final again = open().read()!;
      expect(again.sameAs(sample()), isTrue);
      expect(again.prefs.remind, isEmpty);
      expect(again.prefs.lock, isFalse);
    });
    test('an old plan opened once can never look like a new install', () {
      // Only settings, as after setup without any bill.
      final old = open()
        ..save(Records('Test', Plan(opening: 1500000, buffer: 100000)));
      old.db.execute('PRAGMA application_id = 0');
      old.close();
      open().close();
      final harmed = open();
      harmed.db.execute('DELETE FROM settings');
      expect(harmed.read, throwsA(isA<RecordsProblem>()));
    });
    test('an empty file is still a new install', () {
      open().close();
      expect(open().read(), isNull);
    });
    test('a yearly bill comes back yearly', () {
      final base = sample();
      final next = base.copy(
        plan: base.plan.addSchedule(
          Schedule(
            id: 'year',
            name: 'Insurance',
            flow: Flow.bill,
            amount: 5,
            first: today,
            repeat: Repeat.monthly([2], every: 12),
          ),
        ),
      );
      open()
        ..save(next)
        ..close();
      final again = open().read()!;
      expect(again.sameAs(next), isTrue);
      expect(again.plan.schedules.last.repeat.everyMonths, 12);
    });
    test('every change is written down once and cannot be edited', () {
      final base = sample();
      final file = open()..save(base);
      expect(file.edits().first.action, 'Plan created');
      final before = file.edits().length;
      // Reading an alert, or saving the same again, changes no plan.
      file
        ..save(base)
        ..save(base.copy(inbox: {'x': (read: true, until: null)}));
      expect(file.edits(), hasLength(before));
      final next = base.copy(
        prefs: base.prefs.copy(lock: true),
        plan: base.plan
            .withSettings(buffer: 200000, nextPayday: base.plan.nextPayday)
            .rename('cash', 'Wallet')
            .spend('new', today, 'Lunch', 35000)
            .stopAt('loan@${base.plan.schedules[1].first}'),
      );
      file.save(next);
      final added = file.edits().take(file.edits().length - before);
      expect(
        [for (final e in added) (e.action, e.subject, e.field)],
        [
          ('Settings changed', 'Plan settings', 'Buffer'),
          ('Settings changed', 'Reminders, lock and backup', 'App lock'),
          ('Account changed', 'Wallet', 'Name'),
          ('Bill changed', 'Zebra monitor', 'Stopped from'),
          ('Expense recorded', 'Lunch', 'Amount'),
          ('Expense recorded', 'Lunch', 'Date'),
        ],
      );
      final buffer = added.first;
      expect(
        (buffer.before, buffer.after, buffer.money),
        ('100000', '200000', true),
      );
      for (final sql in ['DELETE FROM edits', 'UPDATE edits SET after = 1']) {
        expect(() => file.db.execute(sql), throwsA(isA<SqliteException>()));
      }
      // A refused save writes nothing down either.
      final count = file.edits().length;
      expect(() => file.save(base), problem);
      expect(file.edits(), hasLength(count));
      file.close();
      expect(open().edits(), hasLength(count));
    });
    test('refunds, gross pay and alert choices come back the same', () {
      final day = Day.parse('2027-01-03'), base = sample();
      final next = base.copy(
        prefs: base.prefs.copy(backedUp: day),
        inbox: {
          'late:x': (read: true, until: null),
          'gap:y': (read: false, until: day),
        },
        plan: base.plan
            .spend('s', day, 'Shoes', 900)
            .refund('r', 's', day, 400)
            .addSchedule(
              Schedule(
                id: 'g',
                name: 'Pay',
                flow: Flow.income,
                amount: 5,
                gross: 9,
                first: day,
                reliable: false,
              ),
            ),
      );
      open()
        ..save(next)
        ..close();
      final file = open(), again = file.read()!;
      expect(again.sameAs(next), isTrue);
      expect(again.plan.refunded('s'), 400);
      expect(again.inbox['gap:y'], (read: false, until: day));
      expect(again.prefs.backedUp, day);
      // Choices about old alerts can go, unlike history.
      file.save(again.copy(inbox: {}));
      expect(file.read()!.inbox, isEmpty);
    });
    test('accounts come back the same and cannot be dropped', () {
      const bank = Account(
        'cash:b',
        'BPI',
        AccountKind.bank,
        digits: '1234',
        archived: true,
      );
      final base = sample();
      final next = base.copy(
        plan: base.plan
            .addAccount(
              const Account('debt:v', 'Visa', AccountKind.credit),
              Day.parse('2027-01-03'),
              balance: 5,
            )
            .rename('cash', 'Wallet')
            .addAccount(bank.archive(false), Day.parse('2027-01-03'))
            .archive('cash:b', true)
            .addSchedule(
              Schedule(
                id: 'visa',
                name: 'Visa',
                flow: Flow.bill,
                amount: 5,
                first: Day.parse('2027-02-03'),
                pays: 'debt:v',
              ),
            ),
      );
      final file = open()..save(next);
      expect(() => file.save(base), problem);
      file.close();
      final again = open().read()!;
      expect(again.sameAs(next), isTrue);
      expect(again.plan.accounts.map((a) => a.name), ['Wallet', 'Visa', 'BPI']);
      expect(again.plan.account('cash:b')!.archived, isTrue);
      expect(again.plan.netWorth.owed, 5);
    });
    test('categories and notes come back the same and stay fixed', () {
      final next = sample().copy(
        plan: sample().plan.spend(
          'n',
          Day.parse('2027-01-03'),
          'Snack',
          500,
          category: Category.food,
          note: 'With Ana',
        ),
      );
      final file = open()..save(next);
      expect(
        () => file.db.execute("UPDATE entries SET note = 'x'"),
        throwsA(isA<Exception>()),
      );
      file.close();
      final again = open().read()!;
      expect(again.sameAs(next), isTrue);
      final e = again.plan.journal['n']!;
      expect((e.category, e.note), (Category.food, 'With Ana'));
    });
    test('changed, skipped and stopped dates come back the same', () {
      final day = Day.parse('2027-01-05');
      Plan add(Plan p, String id) => p.addSchedule(
        Schedule(
          id: id,
          name: id,
          flow: Flow.bill,
          amount: 600000,
          first: day,
          repeat: Repeat.monthly([5]),
        ),
      );
      final next = sample().copy(
        plan: add(add(sample().plan, 'x'), 'y')
            .changeDate('x@2027-02-05', amount: 550000, day: Day(2027, 2, 9))
            .skip('x@2027-01-05')
            .stopAt('y@2027-02-05'),
      );
      open()
        ..save(next)
        ..close();
      final again = open().read()!;
      expect(again.sameAs(next), isTrue);
      expect(again.plan.occurrence('x@2027-01-05'), isNull);
      final feb = again.plan.occurrence('x@2027-02-05')!;
      expect((feb.amount, feb.day), (550000, Day(2027, 2, 9)));
      expect(again.plan.occurrence('y@2027-02-05'), isNull);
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
        "INSERT INTO entries (seq, id, day, title, settles, reverses) VALUES (99, 'q', '2027-01-02', 'q', NULL, NULL)",
      );
      f.db.execute("INSERT INTO lines VALUES ('q', 0, 'cash', 5)");
      expect(f.read, problem);
    });
  });

  group('moving the first version', () {
    test('every record and total is kept', () {
      final r = fromFirstVersion(firstVersion);
      expect(r.plan.cash, 905000);
      expect(availableUntilPayday(r.plan, today).amount, 585000);
      expect(r.plan.left(r.plan.occurrence('v1-0@2027-01-05')!), 0);
      expect(r.plan.left(r.plan.occurrence('v1-1@2027-01-10')!), 220000);
      expect(r.plan.occurrence('v1-2@2027-01-11'), isNull);
      expect(r.plan.schedules.map((s) => s.name), contains('Old bill'));
      expect([for (final g in r.goals) g.removed], [false, true]);
      expect(r.original, firstVersion);
      expect(r.plan.journal.entries.length, 8);
    });
    test('the plan from the owner\'s phone test', () {
      final r = fromFirstVersion(
        firstPlan(
          opening: 0,
          buffer: 0,
          items: [
            item('income', 'Test', 1400000, '2026-12-28'),
            item('bill', 'Rent', 600000, '2026-12-31'),
            item('bill', 'Monitor', 220000, '2027-01-05'),
            item('bill', 'Essentials', 300000, '2027-01-07'),
          ],
        ),
      );
      expect(availableUntilPayday(r.plan, Day(2026, 12, 28)).amount, 280000);
    });
    test(
      'moves once, confirms, and clears the old copy on a later start',
      () async {
        final raw = firstVersion;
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
      secrets.values[RecordBook.firstVersionName] = firstVersion;
      secrets.values[RecordBook.keyName] = key;
      open().close(); // An empty file is all that was left behind.
      final book = RecordBook(file, secrets);
      expect((await book.load())!.plan.cash, 905000);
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
      final f = open(), r = fromFirstVersion(firstVersion);
      f.save(r);
      expect(() => f.save(Records(r.name, r.plan, goals: r.goals)), problem);
      expect(f.read()!.original, r.original);
    });
    test('newer records win over an old copy', () async {
      secrets.values[RecordBook.firstVersionName] = firstVersion;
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
    test('a save reported as failed was really not saved', () async {
      final book = RecordBook(file, secrets);
      await book.load();
      secrets.full = true;
      await expectLater(book.save(sample()), throwsA(isA<StateError>()));
      expect(await book.load(), isNull);
      secrets.full = false;
      await book.save(sample());
      expect((await book.load())!.sameAs(sample()), isTrue);
      book.close();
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
      secrets.values[RecordBook.firstVersionName] = firstVersion;
      final book = RecordBook(file, secrets);
      await book.load();
      await book.erase();
      expect(secrets.values, isEmpty);
      expect(folder.listSync(), isEmpty);
      expect(await book.load(), isNull);
      book.close();
    });
  });

  group('found in review', () {
    test('a saved plan without its settings is damaged, not new', () async {
      for (final r in [
        Records('Test', Plan(opening: 1500000, buffer: 100000)),
        sample(),
      ]) {
        var book = RecordBook(file, secrets);
        await book.load();
        await book.save(r);
        book.close();
        final raw = RecordFile.open(file, secrets.values[RecordBook.keyName]!);
        raw.db.execute('DELETE FROM settings');
        raw.close();
        final before = file.readAsBytesSync();
        book = RecordBook(file, secrets);
        await expectLater(book.load(), problem);
        await expectLater(book.save(sample()), problem);
        book.close();
        expect(file.readAsBytesSync(), before);
        await book.erase();
      }
    });
    test('a first save that failed still leaves a new install', () async {
      var book = RecordBook(file, secrets);
      await book.load();
      secrets.full = true;
      await expectLater(book.save(sample()), throwsA(isA<StateError>()));
      secrets.full = false;
      book.close();
      book = RecordBook(file, secrets);
      expect(await book.load(), isNull);
      book.close();
    });
    for (final stop in [
      RecordBook.firstVersionName,
      RecordBook.readyName,
      RecordBook.keyName,
    ]) {
      test('a delete that stops at $stop finishes later', () async {
        final book = RecordBook(file, secrets);
        await book.load();
        await book.save(sample());
        secrets.keep = stop;
        await expectLater(book.erase(), throwsA(isA<StateError>()));
        // Nothing can bring the old plan back.
        await expectLater(book.save(sample()), problem);
        await expectLater(book.load(), problem);
        secrets.keep = null;
        final next = RecordBook(file, secrets);
        expect(await next.load(), isNull);
        expect(secrets.values.keys, [RecordBook.keyName]);
        await next.save(sample());
        expect((await next.load())!.sameAs(sample()), isTrue);
        next.close();
      });
    }
  });

  testWidgets('the real app opens an old plan, saves and reopens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final now = format.today();
    secrets.values[RecordBook.firstVersionName] = firstPlan(
      opening: 0,
      buffer: 0,
      payday: '${now + 18}',
      items: [
        item('income', 'Test', 1400000, '$now'),
        item('bill', 'Rent', 600000, '${now + 3}'),
        item('bill', 'Monitor', 220000, '${now + 8}'),
        item('bill', 'Essentials', 300000, '${now + 10}'),
      ],
    );
    // Real files need real time.
    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    Future<RecordBook> start() async {
      final book = RecordBook(file, secrets);
      await tester.pumpWidget(Budgetmates(key: UniqueKey(), store: book));
      await settle();
      return book;
    }

    var book = await start();
    expect(safeToSpend('₱2,800'), findsOneWidget);
    await tester.tap(find.text('Expense'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Lunch');
    await tester.enterText(find.byType(TextField).last, '350');
    await tester.tap(find.text('Save expense'));
    await settle();
    expect(safeToSpend('₱2,450'), findsOneWidget);
    book.close();

    book = await start();
    expect(safeToSpend('₱2,450'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.swap_horiz));
    await tester.pumpAndSettle();
    expect(find.text('Lunch'), findsOneWidget);
    book.close();
    expect(secrets.values.containsKey(RecordBook.firstVersionName), isFalse);
  });

  test('regular pay, part payments and corrections survive a reopen', () async {
    final day = Day.parse('2027-02-28');
    final plan = Plan(opening: 100000, buffer: 0, nextPayday: day)
        .addSchedule(
          Schedule(
            id: 'pay',
            name: 'Salary',
            flow: Flow.income,
            amount: 50000,
            first: day,
            repeat: Repeat.monthlyFrom(day, other: 15, lastDay: true),
          ),
        )
        .addSchedule(
          Schedule(
            id: 'rent',
            name: 'Rent',
            flow: Flow.bill,
            amount: 30000,
            first: day,
            repeat: Repeat.monthlyFrom(day),
            times: 6,
          ),
        );
    var book = RecordBook(file, secrets);
    await book.load();
    await book.save(Records('Test', plan));
    final later = Records(
      'Test',
      plan
          .settle('a', 'rent@2027-02-28', day, 10000)
          .correctCash('b', day, 80000)
          .endSchedule('pay', Day.parse('2027-03-31')),
    );
    await book.save(later);
    book.close();
    book = RecordBook(file, secrets);
    final read = (await book.load())!;
    book.close();
    expect(read.sameAs(later), isTrue);
    expect(read.plan.cash, 80000);
    expect(nextDue(read.plan, day).first.amount, -20000);
    expect(
      [
        for (final o in read.plan.schedules.first.through(day.addMonths(3)))
          '${o.day}',
      ],
      ['2027-02-28', '2027-03-15', '2027-03-31'],
    );
  });
}
