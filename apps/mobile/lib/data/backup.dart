import 'dart:io';
import 'dart:isolate';

import 'edits.dart';
import 'photos.dart';
import 'records.dart';

/// The two files on this phone and the key that opens both.
typedef Places = ({String records, String photos, String key});

/// Writes everything into one file that only [password] opens, then reads it
/// back to be sure. Runs beside the app, because it can take a while.
Future<void> writeBackup(Places from, String out, String password) =>
    Isolate.run(() {
      final file = File(out);
      _remove(file);
      try {
        _using(RecordFile.open(File(from.records), from.key), (here) {
          _using(PhotoFile.open(File(from.photos), from.key), (photos) {
            final records = here.read();
            if (records == null) throw const RecordsProblem('Nothing to save');
            _using(RecordFile.open(file, password, backup: true), (backup) {
              backup.save(records, note: false);
              here.copyEdits(backup);
              photos.copyTo(PhotoFile.inside(backup.db));
            });
            _using(RecordFile.open(file, password, backup: true), (backup) {
              if (!backup.read()!.sameAs(records) ||
                  !backup.sameEdits(here) ||
                  !photos.sameAs(PhotoFile.inside(backup.db))) {
                throw const RecordsProblem('The backup could not be confirmed');
              }
            });
          });
        });
      } catch (_) {
        _remove(file);
        rethrow;
      }
    });

/// Opens a backup and writes it to new files, ready to replace the old ones.
/// Nothing in use is touched.
Future<BackupInfo> stageBackup(
  String backup,
  String password,
  Preferences keep,
  Places to,
) => Isolate.run(() {
  final from = File(backup);
  if (!from.existsSync() || from.lengthSync() == 0 || password.isEmpty) {
    throw const RecordsProblem('Wrong password, or not a Budgetmates backup');
  }
  final records = File(to.records), photos = File(to.photos);
  final RecordFile source;
  try {
    source = RecordFile.open(from, password, backup: true);
  } on NewerRecords {
    rethrow;
  } on RecordsProblem {
    throw const RecordsProblem('Wrong password, or not a Budgetmates backup');
  }
  try {
    records.parent.createSync(recursive: true);
    _remove(records);
    _remove(photos);
    return _using(source, (source) {
      final read = source.read();
      if (read == null) throw const RecordsProblem('This backup is empty');
      final next = read.copy(prefs: keep),
          pictures = PhotoFile.inside(source.db);
      _using(RecordFile.open(records, to.key), (f) {
        f.save(next, note: false);
        source.copyEdits(f);
      });
      final count = _using(PhotoFile.open(photos, to.key), pictures.copyTo);
      final same =
          _using(
            RecordFile.open(records, to.key),
            (f) => f.read()!.sameAs(next) && f.sameEdits(source),
          ) &&
          _using(PhotoFile.open(photos, to.key), pictures.sameAs);
      if (!same) {
        throw const RecordsProblem('The backup could not be confirmed');
      }
      _using(
        RecordFile.open(records, to.key),
        (f) => f.addEdits([
          Edit(
            DateTime.now().millisecondsSinceEpoch,
            'Backup restored',
            next.name,
            'Photos',
            null,
            '$count',
          ),
        ]),
      );
      return (records: next, photos: count);
    });
  } catch (_) {
    _remove(records);
    _remove(photos);
    rethrow;
  }
});

/// Closes the file whatever happens.
T _using<F extends Object, T>(F file, T Function(F) work) {
  try {
    return work(file);
  } finally {
    switch (file) {
      case final RecordFile f:
        f.close();
      case final PhotoFile f:
        f.close();
    }
  }
}

void _remove(File f) {
  for (final path in [f.path, '${f.path}-journal']) {
    final file = File(path);
    if (file.existsSync()) file.deleteSync();
  }
}
