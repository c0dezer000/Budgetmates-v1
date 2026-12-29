import 'dart:io';
import 'dart:typed_data';

import 'package:budgetmates/data/record_book.dart';
import 'package:budgetmates/data/records.dart';
import 'package:budgetmates/main.dart';
import 'package:budgetmates/style.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';
import 'records_test.dart' show FakeSecrets, sample, today;

const password = "Kape't pandesal 7";
final problem = throwsA(isA<RecordsProblem>());
final picture = Uint8List.fromList([for (var i = 0; i < 90000; i++) i % 251]);

void files() {
  late Directory folder;
  late FakeSecrets secrets;
  late RecordBook book;
  setUp(() async {
    folder = Directory.systemTemp.createTempSync('budgetmates_backup');
    secrets = FakeSecrets();
    book = RecordBook(File('${folder.path}/records.db'), secrets);
    await book.save(sample());
    await book.addPhoto('p1', 'a', picture);
    await book.addPhoto('p2', 'b', Uint8List.fromList([1, 2, 3]));
  });
  tearDown(() {
    book.close();
    folder.deleteSync(recursive: true);
  });

  /// Another phone, with nothing on it.
  (RecordBook, FakeSecrets) phone(String name) {
    final s = FakeSecrets();
    final b = RecordBook(File('${folder.path}/$name/records.db'), s);
    addTearDown(b.close);
    return (b, s);
  }

  test('a backup opens on another phone with everything in it', () async {
    final file = await book.backup(password);
    final (other, _) = phone('other');
    expect(await other.load(), isNull);
    const keep = Preferences();
    final info = await other.stage(file, password, keep);
    expect(info.photos, 2);
    expect(info.records.sameAs(sample()), isTrue);
    // Checking a backup changes nothing yet.
    expect(await other.load(), isNull);
    await other.stage(file, password, keep);
    await other.useStaged();
    expect((await other.load())!.sameAs(sample()), isTrue);
    expect(await other.photos({'a', 'b'}), ['p1', 'p2']);
    expect(await other.photo('p1'), picture);
    // It also stays after the app closes.
    other.close();
    expect((await other.load())!.sameAs(sample()), isTrue);
  });

  test('nothing in a backup can be read without the password', () async {
    final file = await book.backup(password);
    final text = String.fromCharCodes(file.readAsBytesSync());
    for (final s in ['SQLite', 'Lunch', 'Zebra', 'Test', 'CREATE']) {
      expect(text.contains(s), isFalse, reason: s);
    }
    final (other, secrets) = phone('other');
    for (final wrong in ['', 'kape', '$password ', "' OR 1=1 --"]) {
      await expectLater(
        other.stage(file, wrong, const Preferences()),
        problem,
        reason: wrong,
      );
    }
    expect(await other.load(), isNull);
    expect(secrets.values.containsKey(RecordBook.readyName), isFalse);
  });

  test('a damaged or foreign file is refused and changes nothing', () async {
    final file = await book.backup(password);
    final good = file.readAsBytesSync();
    final bad = File('${folder.path}/bad');
    for (final bytes in [
      Uint8List.fromList([...good]..[good.length ~/ 2] ^= 1),
      Uint8List.sublistView(good, 0, good.length ~/ 2),
      Uint8List.fromList('hello'.codeUnits),
      Uint8List(0),
    ]) {
      bad.writeAsBytesSync(bytes);
      await expectLater(
        book.stage(bad, password, const Preferences()),
        problem,
      );
      await expectLater(book.useStaged(), problem);
    }
    expect((await book.load())!.sameAs(sample()), isTrue);
    expect(await book.photo('p1'), picture);
  });

  test('a backup from a newer app says so', () async {
    final file = await book.backup(password);
    final raw = RecordFile.open(file, password, backup: true);
    raw.db.userVersion = 99;
    raw.close();
    await expectLater(
      book.stage(file, password, const Preferences()),
      throwsA(
        isA<RecordsProblem>().having(
          (e) => e.message,
          'message',
          contains('newer app'),
        ),
      ),
    );
  });

  test('only photos of saved entries are kept', () async {
    await book.addPhoto('p1', 'a', picture);
    await book.addPhoto('p2', 'draft', picture);
    expect(await book.drafts({'b'}), ['a']);
    expect(await book.drafts({'a', 'b'}), isEmpty);
    await book.keepPhotos({'a', 'b'});
    expect(await book.photos({'a', 'draft'}), ['p1']);
  });

  test('a restore replaces the plan and keeps this phone’s choices', () async {
    final file = await book.backup(password);
    final now = sample().plan.spend('z', today, 'After', 100);
    await book.save(sample().copy(plan: now));
    await book.addPhoto('p3', 'z', picture);
    const keep = Preferences(remind: {3}, lock: true);
    await book.stage(file, password, keep);
    await book.useStaged();
    final r = (await book.load())!;
    expect(r.plan.journal['z'], isNull);
    expect(r.prefs.lock, isTrue);
    expect(r.prefs.remind, {3});
    expect(await book.photos({'a', 'b', 'z'}), ['p1', 'p2']);
    expect(folder.listSync().where((f) => f.path.endsWith('.new')), isEmpty);
  });

  test('a restore that stops halfway finishes on the next start', () async {
    final file = await book.backup(password);
    await book.save(
      sample().copy(plan: sample().plan.spend('z', today, 'After', 100)),
    );
    await book.stage(file, password, const Preferences());
    secrets.keep = RecordBook.firstVersionName;
    await expectLater(book.useStaged(), throwsA(anything));
    // Nothing may be saved in between.
    await expectLater(book.save(sample()), problem);
    book.close();
    secrets.keep = null;
    book = RecordBook(File('${folder.path}/records.db'), secrets);
    expect((await book.load())!.sameAs(sample()), isTrue);
    expect(await book.photo('p1'), picture);
    expect(secrets.values.containsKey(RecordBook.restoringName), isFalse);
  });

  test('the history of changes comes along, and names the restore', () async {
    final before = await book.edits(1000);
    final file = await book.backup(password);
    expect(await book.edits(1000), hasLength(before.length));
    await book.save(sample().copy(name: 'Later'));
    await book.stage(file, password, const Preferences());
    await book.useStaged();
    final after = await book.edits(1000);
    expect(after.first.action, 'Backup restored');
    expect(after.skip(1).map((e) => '${e.row}'), before.map((e) => '${e.row}'));
  });

  test('a stop between the two files still brings the photos', () async {
    final file = await book.backup(password);
    await book.stage(file, password, const Preferences());
    book.close();
    // Something in the way makes the second file fail to move.
    final photos = '${folder.path}/records.db.photos';
    File(photos).deleteSync();
    File('$photos/x').createSync(recursive: true);
    await expectLater(book.useStaged(), throwsA(anything));
    Directory(photos).deleteSync(recursive: true);
    book = RecordBook(File('${folder.path}/records.db'), secrets);
    expect((await book.load())!.sameAs(sample()), isTrue);
    expect(await book.photo('p1'), picture);
  });

  test('a stop before the restore began keeps the old plan', () async {
    final file = await book.backup(password);
    final now = sample().copy(
      plan: sample().plan.spend('z', today, 'After', 100),
    );
    await book.save(now);
    await book.stage(file, password, const Preferences());
    book.close();
    book = RecordBook(File('${folder.path}/records.db'), secrets);
    expect((await book.load())!.sameAs(now), isTrue);
    expect(folder.listSync().where((f) => f.path.endsWith('.new')), isEmpty);
  });

  test('a backup brings back records that cannot be opened', () async {
    final file = await book.backup(password);
    book.close();
    for (final harm in [
      () => File('${folder.path}/records.db').writeAsStringSync('broken'),
      () => secrets.values.remove(RecordBook.keyName),
      () => File('${folder.path}/records.db').deleteSync(),
    ]) {
      harm();
      book = RecordBook(File('${folder.path}/records.db'), secrets);
      await expectLater(book.load(), problem);
      await book.stage(file, password, const Preferences());
      await book.useStaged();
      expect((await book.load())!.sameAs(sample()), isTrue);
      expect(await book.photo('p1'), picture);
      book.close();
    }
  });

  test('a second restore waits for the first', () async {
    final file = await book.backup(password);
    final first = book.stage(file, password, const Preferences());
    await expectLater(book.stage(file, password, const Preferences()), problem);
    await first;
    await book.useStaged();
    expect((await book.load())!.sameAs(sample()), isTrue);
    await book.stage(file, password, const Preferences());
  });

  test('delete removes photos and unfinished files too', () async {
    final file = await book.backup(password);
    await book.stage(file, password, const Preferences());
    await book.erase();
    expect(secrets.values, isEmpty);
    expect(folder.listSync(recursive: true).whereType<File>(), isEmpty);
    expect(await book.load(), isNull);
    expect(await book.photos({'a'}), isEmpty);
  });

  test('no copy of a photo stays in the cache, whatever its type', () async {
    final cache = Directory('${folder.path}/cache');
    book.close();
    book = RecordBook(File('${folder.path}/records.db'), secrets, cache: cache);
    for (final clear in [book.clearTemp, book.erase]) {
      Directory('${cache.path}/x').createSync(recursive: true);
      for (final n in ['a.jpg', 'x/b.avif', 'x/no type', 'c.HEIC']) {
        File('${cache.path}/$n').writeAsStringSync('x');
      }
      await clear();
      expect(cache.listSync(), isEmpty);
    }
    expect(folder.listSync(recursive: true).whereType<File>(), isEmpty);
  });

  test('only the app\'s own cache is emptied', () async {
    final other = File('${folder.path}/other.jpg')..writeAsStringSync('x');
    await emptyCache(Directory('${folder.path}/none'));
    await book.clearTemp();
    expect(other.existsSync(), isTrue);
    expect((await book.load())!.sameAs(sample()), isTrue);
  });

  test('photos are encrypted, saved once and removed alone', () async {
    final raw = String.fromCharCodes(
      File('${folder.path}/records.db.photos').readAsBytesSync(),
    );
    expect(raw.contains(String.fromCharCodes(picture.sublist(0, 60))), isFalse);
    expect(raw.contains('SQLite'), isFalse);
    await book.addPhoto('p1', 'a', Uint8List.fromList([9]));
    expect(await book.photo('p1'), picture);
    await book.removePhoto('p1');
    expect(await book.photo('p1'), isNull);
    expect(await book.photos({'a', 'b'}), ['p2']);
    expect((await book.load())!.sameAs(sample()), isTrue);
  });
}

extension on WidgetTester {
  Future<void> app(MemoryRecords store, FakePhone phone) async {
    view.physicalSize = const Size(390, 2000);
    view.devicePixelRatio = 1;
    addTearDown(view.reset);
    await pumpWidget(
      MaterialApp(
        theme: theme(Brightness.light),
        home: Payday(store: store, phone: phone),
      ),
    );
    await pumpAndSettle();
  }

  Future<void> go(String label) async {
    await ensureVisible(find.text(label).last);
    await pumpAndSettle();
    await tap(find.text(label).last);
    await pumpAndSettle();
  }

  Future<void> options() async {
    await tap(find.byTooltip('Plan settings'));
    await pumpAndSettle();
    await go('Backup and restore');
  }

  Future<void> fill(String label, String text) async {
    await enterText(find.widgetWithText(TextField, label), text);
    await pumpAndSettle();
  }
}

void screens() {
  Records other() => records(cash: 700000, bills: []);

  testWidgets('a backup needs a long password, typed twice', (t) async {
    final store = MemoryRecords(records()), phone = FakePhone();
    await t.app(store, phone);
    await t.options();
    store.cleared = false;
    await t.fill('New password', 'short');
    await t.fill('Type it again', 'short');
    await t.go('Save a backup');
    expect(find.textContaining('at least 10'), findsOneWidget);
    await t.fill('New password', password);
    await t.fill('Type it again', '$password!');
    await t.go('Save a backup');
    expect(find.textContaining('do not match'), findsOneWidget);
    expect(store.password, isNull);
    await t.fill('Type it again', password);
    await t.go('Save a backup');
    expect(store.password, password);
    expect(phone.savedAs, startsWith('budgetmates-'));
    expect(find.textContaining('Backup saved'), findsOneWidget);
    expect(store.cleared, isTrue);
  });

  testWidgets('a backup that was not saved says so', (t) async {
    final store = MemoryRecords(records());
    await t.app(store, FakePhone()..saves = false);
    await t.options();
    store.cleared = false;
    await t.fill('New password', password);
    await t.fill('Type it again', password);
    await t.go('Save a backup');
    expect(find.textContaining('No backup was saved'), findsOneWidget);
    expect(find.textContaining('Backup saved'), findsNothing);
    expect(store.cleared, isTrue);
  });

  testWidgets('a restore shows the backup and asks first', (t) async {
    final store = MemoryRecords(records())
      ..password = password
      ..inBackup = other();
    await t.app(store, FakePhone());
    await t.options();
    await t.go('Restore a backup');
    await t.go('Choose backup file');
    await t.fill('Backup password', 'wrong');
    await t.go('Check backup');
    expect(find.textContaining('Wrong password'), findsOneWidget);
    await t.fill('Backup password', password);
    await t.go('Check backup');
    expect(find.text('₱7,000'), findsOneWidget);
    await t.go('Use this backup');
    await t.go('Cancel');
    expect(store.value!.plan.cash, 1500000);
    await t.go('Use this backup');
    await t.go('Replace');
    expect(store.value!.plan.cash, 700000);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('Hello, Test'), findsOneWidget);
  });

  testWidgets('a new install can start from a backup', (t) async {
    final store = MemoryRecords()
      ..password = password
      ..inBackup = other();
    await t.app(store, FakePhone());
    await t.go('Restore a backup');
    await t.go('Choose backup file');
    await t.fill('Backup password', password);
    await t.go('Check backup');
    await t.go('Use this backup');
    expect(store.value!.plan.cash, 700000);
    expect(find.text('Hello, Test'), findsOneWidget);
  });

  testWidgets('choosing no file changes nothing', (t) async {
    final store = MemoryRecords();
    await t.app(store, FakePhone()..opens = null);
    await t.go('Restore a backup');
    await t.go('Choose backup file');
    expect(find.text('Check backup'), findsNothing);
    expect(store.value, isNull);
  });

  testWidgets('damaged records offer a restore', (t) async {
    final store = _Damaged()
      ..password = password
      ..inBackup = other();
    await t.app(store, FakePhone());
    await t.go('Restore a backup');
    await t.go('Choose backup file');
    await t.fill('Backup password', password);
    await t.go('Check backup');
    await t.go('Use this backup');
    await t.go('Replace');
    expect(find.text('Hello, Test'), findsOneWidget);
  });
}

class _Damaged extends MemoryRecords {
  @override
  Future<Records?> load() async =>
      value ?? (throw const RecordsProblem('The records are damaged'));
}

void main() {
  group('backup files', files);
  group('backup screens', screens);
}
