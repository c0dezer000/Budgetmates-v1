import 'dart:io';
import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';

import 'records.dart';

/// Receipt photos, encrypted in a file of their own so that many photos never
/// slow down or endanger the money records.
final class PhotoFile {
  final Database _db;
  PhotoFile._(this._db);

  factory PhotoFile.open(File file, String key) {
    try {
      final db = openEncrypted(file, key);
      try {
        return PhotoFile.inside(db);
      } catch (_) {
        db.close();
        rethrow;
      }
    } on SqliteException {
      throw const RecordsProblem('The photos could not be opened');
    }
  }

  /// Uses an open database, such as a backup.
  factory PhotoFile.inside(Database db) {
    db.execute('''
      CREATE TABLE IF NOT EXISTS photos (
        id TEXT PRIMARY KEY,
        entry TEXT NOT NULL,
        image BLOB NOT NULL
      ) STRICT''');
    return PhotoFile._(db);
  }

  List<String> of(Set<String> entries) => [
    if (entries.isNotEmpty)
      for (final r in _db.select(
        'SELECT id FROM photos WHERE entry IN '
        '(${entries.map((_) => '?').join(', ')}) ORDER BY rowid',
        entries.toList(),
      ))
        r['id'] as String,
  ];

  Uint8List? read(String id) =>
      _db.select('SELECT image FROM photos WHERE id = ?', [
            id,
          ]).firstOrNull?['image']
          as Uint8List?;

  /// Adding the same photo again changes nothing.
  void add(String id, String entry, Uint8List image) {
    try {
      _db.execute(
        'INSERT INTO photos VALUES (?, ?, ?) ON CONFLICT (id) DO NOTHING',
        [id, entry, image],
      );
    } on SqliteException catch (e) {
      throw RecordsProblem(
        e.resultCode == SqlError.SQLITE_FULL
            ? 'Your phone is full'
            : 'The photo could not be saved',
      );
    }
  }

  void remove(String id) =>
      _db.execute('DELETE FROM photos WHERE id = ?', [id]);

  /// Deletes the photos of every entry that is not in [entries].
  void keep(Set<String> entries) {
    for (final entry in others(entries)) {
      _db.execute('DELETE FROM photos WHERE entry = ?', [entry]);
    }
  }

  /// The entries with photos that are not in [entries], oldest first.
  List<String> others(Set<String> entries) => [
    for (final r in _db.select(
      'SELECT entry FROM photos GROUP BY entry ORDER BY min(rowid)',
    ))
      if (!entries.contains(r['entry'])) r['entry'] as String,
  ];

  /// Copies every photo, one at a time, and returns how many.
  int copyTo(PhotoFile other) {
    final ids = _ids();
    other._db.execute('BEGIN IMMEDIATE');
    for (final id in ids) {
      final r = _db.select('SELECT * FROM photos WHERE id = ?', [id]).single;
      other._db.execute('INSERT INTO photos VALUES (?, ?, ?)', r.values);
    }
    other._db.execute('COMMIT');
    return ids.length;
  }

  /// Compares every photo, one at a time.
  bool sameAs(PhotoFile other) {
    final ids = _ids();
    if ('$ids' != '${other._ids()}') return false;
    for (final id in ids) {
      final a = read(id)!, b = other.read(id)!;
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (a[i] != b[i]) return false;
      }
    }
    return true;
  }

  List<String> _ids() => [
    for (final r in _db.select('SELECT id FROM photos ORDER BY rowid'))
      r['id'] as String,
  ];

  void close() => _db.close();
}
