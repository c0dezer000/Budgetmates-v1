import 'dart:io';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import '../vault.dart';
import 'first_version.dart';
import 'records.dart';

/// Small secrets in the phone's protected storage.
abstract interface class Secrets {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

final class DeviceSecrets implements Secrets {
  final FlutterSecureStorage storage = DeviceStore().storage;
  @override
  Future<String?> read(String key) => storage.read(key: key);
  @override
  Future<void> write(String key, String value) =>
      storage.write(key: key, value: value);
  @override
  Future<void> delete(String key) => storage.delete(key: key);
}

/// Opens the encrypted records, and moves the first version's plan in once.
final class RecordBook {
  static const keyName = 'budgetmates.records.key';
  static const readyName = 'budgetmates.records.ready';
  static const firstVersionName = DeviceStore.key;

  final File file;
  final Secrets secrets;
  RecordFile? _open;
  RecordBook(this.file, this.secrets);

  static Future<RecordBook> onDevice() async {
    final folder = await getApplicationSupportDirectory();
    return RecordBook(File('${folder.path}/records.db'), DeviceSecrets());
  }

  /// Null on a new install. Throws instead of guessing when something is wrong.
  Future<Records?> load() async {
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

  Future<void> save(Records next) async {
    (await _opened()).save(next);
    await secrets.write(readyName, '1');
  }

  /// Permanently deletes every record on this phone.
  Future<void> erase() async {
    // The old plan goes first, so it can never come back.
    await secrets.delete(firstVersionName);
    await secrets.delete(readyName);
    close();
    for (final path in [file.path, '${file.path}-journal']) {
      final f = File(path);
      if (await f.exists()) await f.delete();
    }
    await secrets.delete(keyName);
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
