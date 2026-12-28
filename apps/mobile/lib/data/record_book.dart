import 'dart:io';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import 'first_version.dart';
import 'records.dart';

/// Small secrets in the phone's protected storage.
abstract interface class Secrets {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

final class DeviceSecrets implements Secrets {
  static const storage = FlutterSecureStorage(
    // A reset would silently erase the key, and the records with it.
    aOptions: AndroidOptions(resetOnError: false),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );
  @override
  Future<String?> read(String key) => storage.read(key: key);
  @override
  Future<void> write(String key, String value) =>
      storage.write(key: key, value: value);
  @override
  Future<void> delete(String key) => storage.delete(key: key);
}

/// Opens the encrypted records, and moves the first version's plan in once.
final class RecordBook implements RecordStore {
  static const keyName = 'budgetmates.records.key';
  static const readyName = 'budgetmates.records.ready';
  static const erasingName = 'budgetmates.records.erasing';
  static const firstVersionName = 'budgetmates.personal.v1';

  final File file;
  final Secrets secrets;
  RecordFile? _open;
  bool _erasing = false;
  RecordBook(this.file, this.secrets);

  /// Throws instead of guessing when something is wrong.
  @override
  Future<Records?> load() async {
    if (_erasing || await secrets.read(erasingName) != null) {
      try {
        await _finishErase();
      } catch (_) {
        throw const RecordsProblem('Deleting did not finish');
      }
    }
    final book = await _opened();
    final saved = book.read();
    final old = await secrets.read(firstVersionName);
    if (saved != null) {
      await secrets.write(readyName, '1');
      // This is a later start, so the move is proven. The records still hold
      // the old text.
      if (old != null && old == saved.original) {
        await secrets.delete(firstVersionName);
      }
      return saved;
    }
    if (old == null) return null;
    final moved = fromFirstVersion(old);
    await save(moved);
    // Read it back from the file before trusting it.
    close();
    final again = (await _opened()).read();
    if (again == null || !again.sameAs(moved)) {
      throw const RecordsProblem('The moved plan could not be confirmed');
    }
    return again;
  }

  @override
  Future<void> save(Records next) async {
    if (_erasing) throw const RecordsProblem('Deleting did not finish');
    final book = await _opened();
    // Marked first, so an error here always means that nothing was saved.
    await secrets.write(readyName, '1');
    book.save(next);
  }

  /// Permanently deletes every record on this phone.
  ///
  /// If it stops halfway, nothing can be saved, and the next [load] finishes
  /// it.
  @override
  Future<void> erase() async {
    await secrets.write(erasingName, '1');
    _erasing = true;
    await _finishErase();
  }

  Future<void> _finishErase() async {
    close();
    // The old plan goes first, so it can never come back.
    await secrets.delete(firstVersionName);
    await secrets.delete(readyName);
    for (final path in [file.path, '${file.path}-journal']) {
      final f = File(path);
      if (await f.exists()) await f.delete();
    }
    await secrets.delete(keyName);
    await secrets.delete(erasingName);
    _erasing = false;
  }

  void close() {
    _open?.close();
    _open = null;
  }

  Future<RecordFile> _opened() async {
    final now = _open;
    if (now != null) return now;
    final exists = await file.exists() && await file.length() > 0;
    var key = await secrets.read(keyName);
    // A new key or file here would hide the person's records behind a blank app.
    if (exists && key == null) {
      throw const RecordsProblem('The key for these records is missing');
    }
    if (!exists && await secrets.read(readyName) != null) {
      throw const RecordsProblem('The records file is missing');
    }
    if (key == null) {
      final random = Random.secure();
      key = [
        for (var i = 0; i < 32; i++)
          random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ].join();
      await secrets.write(keyName, key);
      if (await secrets.read(keyName) != key) {
        throw const RecordsProblem('The key could not be saved');
      }
    }
    await file.parent.create(recursive: true);
    return _open = RecordFile.open(file, key);
  }
}

/// The records on this phone.
final class DeviceRecords implements RecordStore {
  RecordBook? _book;
  Future<RecordBook> _ready() async {
    final folder = await getApplicationSupportDirectory();
    return _book ??= RecordBook(
      File('${folder.path}/records.db'),
      DeviceSecrets(),
    );
  }

  @override
  Future<Records?> load() async => (await _ready()).load();
  @override
  Future<void> save(Records next) async => (await _ready()).save(next);
  @override
  Future<void> erase() async => (await _ready()).erase();
}
