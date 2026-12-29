import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import 'backup.dart';
import 'edits.dart';
import 'first_version.dart';
import 'photos.dart';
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
  static const restoringName = 'budgetmates.records.restoring';
  static const firstVersionName = 'budgetmates.personal.v1';

  final File file;
  final Secrets secrets;
  RecordFile? _open;
  PhotoFile? _photos;
  bool _erasing = false, _restoring = false;

  /// The key of the checked backup's new files.
  String? _staged;
  RecordBook(this.file, this.secrets, {Directory? temp, this.cache})
    : temp = temp ?? Directory('${file.path}.temp');

  /// Holds backups on their way in or out.
  final Directory temp;

  /// The app's own cache, where the camera and gallery leave copies that are not
  /// protected. Null where it could be shared with other programs.
  final Directory? cache;
  late final photoFile = File('${file.path}.photos');
  File _new(File f) => File('${f.path}.new');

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
    try {
      if (_restoring || await secrets.read(restoringName) != null) {
        await _finishRestore();
      }
    } catch (_) {
      throw const RecordsProblem('Restoring did not finish');
    }
    await _dropStaged();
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
    if (_restoring) throw const RecordsProblem('Restoring did not finish');
    final book = await _opened();
    // Marked first, so an error here always means that nothing was saved.
    await secrets.write(readyName, '1');
    book.save(next);
  }

  @override
  Future<List<Edit>> edits(int count) async => (await _opened()).edits(count);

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
    await _dropStaged();
    await clearTemp();
    await _remove(photoFile);
    await _remove(file);
    await secrets.delete(restoringName);
    _restoring = false;
    await secrets.delete(keyName);
    await secrets.delete(erasingName);
    _erasing = false;
  }

  Future<void> _remove(File old) async {
    for (final path in [old.path, '${old.path}-journal']) {
      final f = File(path);
      if (await f.exists()) await f.delete();
    }
  }

  void close() {
    _open?.close();
    _open = null;
    _photos?.close();
    _photos = null;
  }

  Future<PhotoFile> _pictures() async {
    if (_erasing) throw const RecordsProblem('Deleting did not finish');
    if (_restoring) throw const RecordsProblem('Restoring did not finish');
    await _opened();
    final key = await secrets.read(keyName);
    return _photos ??= PhotoFile.open(photoFile, key!);
  }

  @override
  Future<List<String>> photos(Set<String> entries) async =>
      (await _pictures()).of(entries);
  @override
  Future<Uint8List?> photo(String id) async => (await _pictures()).read(id);
  @override
  Future<void> addPhoto(String id, String entry, Uint8List image) async =>
      (await _pictures()).add(id, entry, image);
  @override
  Future<void> removePhoto(String id) async => (await _pictures()).remove(id);
  @override
  Future<void> keepPhotos(Set<String> entries) async {
    if (await photoFile.exists()) (await _pictures()).keep(entries);
  }

  @override
  Future<List<String>> drafts(Set<String> entries) async =>
      await photoFile.exists() ? (await _pictures()).others(entries) : [];

  @override
  Future<File> backup(String password) async {
    await _pictures();
    final key = await secrets.read(keyName);
    await temp.create(recursive: true);
    final out = File('${temp.path}/save.backup');
    await writeBackup(
      (records: file.path, photos: photoFile.path, key: key!),
      out.path,
      password,
    );
    return out;
  }

  @override
  Future<BackupInfo> stage(File from, String password, Preferences keep) async {
    // Two at once would write to the same files.
    if (_staging) {
      throw const RecordsProblem('Another backup is still being opened');
    }
    _staging = true;
    try {
      return await _stage(from, password, keep);
    } finally {
      _staging = false;
    }
  }

  bool _staging = false;

  Future<BackupInfo> _stage(
    File from,
    String password,
    Preferences keep,
  ) async {
    await _dropStaged();
    // The old key is kept when there is one, so an unfinished restore never
    // locks the records that are still in use.
    final key = await secrets.read(keyName) ?? _newKey();
    final info = await stageBackup(from.path, password, keep, (
      records: _new(file).path,
      photos: _new(photoFile).path,
      key: key,
    ));
    _staged = key;
    return info;
  }

  @override
  Future<void> useStaged() async {
    final key = _staged;
    if (key == null) throw const RecordsProblem('No backup was checked');
    close();
    if (await secrets.read(keyName) != key) {
      await secrets.write(keyName, key);
      if (await secrets.read(keyName) != key) {
        throw const RecordsProblem('The key could not be saved');
      }
    }
    await secrets.write(restoringName, '1');
    _restoring = true;
    await _finishRestore();
  }

  /// Both new files are complete, so this can stop and start again anywhere.
  Future<void> _finishRestore() async {
    close();
    for (final f in [file, photoFile]) {
      final next = _new(f);
      if (!await next.exists()) continue;
      // An old journal would be replayed into the new file.
      final journal = File('${f.path}-journal');
      if (await journal.exists()) await journal.delete();
      await next.rename(f.path);
    }
    await secrets.delete(firstVersionName);
    await secrets.write(readyName, '1');
    await secrets.delete(restoringName);
    _restoring = false;
    _staged = null;
  }

  Future<void> _dropStaged() async {
    _staged = null;
    await _remove(_new(file));
    await _remove(_new(photoFile));
  }

  @override
  Future<void> clearTemp() async {
    if (await temp.exists()) await temp.delete(recursive: true);
    if (cache case final folder?) await emptyCache(folder);
  }

  static String _newKey() {
    final random = Random.secure();
    return [
      for (var i = 0; i < 32; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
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
      key = _newKey();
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
    final cache = await getTemporaryDirectory();
    return _book ??= RecordBook(
      File('${folder.path}/records.db'),
      DeviceSecrets(),
      temp: Directory('${cache.path}/budgetmates'),
      cache: Platform.isAndroid || Platform.isIOS ? cache : null,
    );
  }

  @override
  Future<Records?> load() async => (await _ready()).load();
  @override
  Future<void> save(Records next) async => (await _ready()).save(next);
  @override
  Future<void> erase() async => (await _ready()).erase();
  @override
  Future<List<Edit>> edits(int count) async => (await _ready()).edits(count);
  @override
  Future<List<String>> photos(Set<String> entries) async =>
      (await _ready()).photos(entries);
  @override
  Future<Uint8List?> photo(String id) async => (await _ready()).photo(id);
  @override
  Future<void> addPhoto(String id, String entry, Uint8List image) async =>
      (await _ready()).addPhoto(id, entry, image);
  @override
  Future<void> removePhoto(String id) async => (await _ready()).removePhoto(id);
  @override
  Future<void> keepPhotos(Set<String> entries) async =>
      (await _ready()).keepPhotos(entries);
  @override
  Future<List<String>> drafts(Set<String> entries) async =>
      (await _ready()).drafts(entries);
  @override
  Future<File> backup(String password) async =>
      (await _ready()).backup(password);
  @override
  Future<BackupInfo> stage(
    File from,
    String password,
    Preferences keep,
  ) async => (await _ready()).stage(from, password, keep);
  @override
  Future<void> useStaged() async => (await _ready()).useStaged();

  @override
  Future<void> clearTemp() async => (await _ready()).clearTemp();
}

/// Deletes everything in the app's own cache [folder]. A copy of a photo can
/// have any name or type, so nothing there is kept.
Future<void> emptyCache(Directory folder) async {
  if (!await folder.exists()) return;
  await for (final f in folder.list(followLinks: false)) {
    try {
      await f.delete(recursive: true);
    } on PathNotFoundException {
      // Already gone, for example when two clean-ups meet.
    }
  }
}
