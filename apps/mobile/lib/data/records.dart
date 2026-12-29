import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:sqlite3/sqlite3.dart';

import 'edits.dart';

/// A savings target. What is set aside for it is in an account of its own.
/// The order of the goals is the order to fund them in.
final class Goal {
  final String id;
  final String name;
  final int target;
  final Day day;
  final bool removed;
  const Goal(this.id, this.name, this.target, this.day, {this.removed = false});
  Goal remove() => Goal(id, name, target, day, removed: true);
}

/// Light, dark, or the same as the phone.
enum Look {
  system('Same as phone'),
  light('Light'),
  dark('Dark');

  final String label;
  const Look(this.label);
}

/// Choices about reminders and privacy.
final class Preferences {
  /// How many days before a bill to remind. Empty means off.
  final Set<int> remind;

  /// Minutes after midnight in Manila.
  final int remindAt;
  final bool lock;

  /// When a backup was last saved from this phone.
  final Day? backedUp;
  final Look look;

  /// Whether Home shows what is left to set up.
  final bool checklist;
  const Preferences({
    this.remind = const {},
    this.remindAt = 540,
    this.lock = false,
    this.backedUp,
    this.look = Look.system,
    this.checklist = true,
  });
  Preferences copy({
    Set<int>? remind,
    int? remindAt,
    bool? lock,
    Day? backedUp,
    Look? look,
    bool? checklist,
  }) => Preferences(
    remind: remind ?? this.remind,
    remindAt: remindAt ?? this.remindAt,
    lock: lock ?? this.lock,
    backedUp: backedUp ?? this.backedUp,
    look: look ?? this.look,
    checklist: checklist ?? this.checklist,
  );
}

/// What the person chose for an alert. It shows again on [until].
typedef Marked = ({bool read, Day? until});

/// Everything one person has saved.
final class Records {
  final String name;
  final Plan plan;
  final List<Goal> goals;
  final Preferences prefs;

  /// Choices about alerts, by the ID of the alert.
  final Map<String, Marked> inbox;

  /// The untouched text of the first app version's plan, if it was moved.
  final String? original;
  const Records(
    this.name,
    this.plan, {
    this.goals = const [],
    this.prefs = const Preferences(),
    this.inbox = const {},
    this.original,
  });

  /// Changes one part and keeps the rest.
  Records copy({
    String? name,
    Plan? plan,
    List<Goal>? goals,
    Preferences? prefs,
    Map<String, Marked>? inbox,
  }) => Records(
    name ?? this.name,
    plan ?? this.plan,
    goals: goals ?? this.goals,
    prefs: prefs ?? this.prefs,
    inbox: inbox ?? this.inbox,
    original: original,
  );

  /// The rows to store. Two records are the same when their rows are.
  Map<String, List<List<Object?>>> get rows => {
    'settings': [
      [
        1,
        name,
        plan.opening,
        plan.buffer,
        plan.nextPayday?.toString(),
        original,
        ([...prefs.remind]..sort()).join(','),
        prefs.remindAt,
        prefs.lock ? 1 : 0,
        prefs.backedUp?.toString(),
        prefs.look.name,
        prefs.checklist ? 1 : 0,
      ],
    ],
    'schedules': [
      for (final s in plan.schedules)
        [
          s.id,
          s.name,
          s.flow.name,
          s.amount,
          '${s.first}',
          s.repeat.everyDays,
          s.repeat.monthDays.join(','),
          s.times,
          s.until?.toString(),
          s.finalAmount,
          s.reliable ? 1 : 0,
          s.stop,
          _changes(s),
          s.pays,
          s.gross,
          s.repeat.everyMonths,
        ],
    ],
    'inbox': [
      for (final id in inbox.keys.toList()..sort())
        if (inbox[id] case (:final read, :final until))
          [id, read ? 1 : 0, until?.toString()],
    ],
    'accounts': [
      for (final a in plan.accounts)
        [a.id, a.name, a.kind.name, a.digits, a.archived ? 1 : 0],
    ],
    'entries': [
      for (final (i, e) in plan.journal.entries.indexed)
        [
          i,
          e.id,
          '${e.day}',
          e.title,
          e.settles,
          e.reverses,
          e.category?.name,
          e.note,
          e.refunds,
        ],
    ],
    'lines': [
      for (final e in plan.journal.entries)
        for (final (i, l) in e.lines.indexed) [e.id, i, l.account, l.amount],
    ],
    'goals': [
      for (final (i, g) in goals.indexed)
        [g.id, g.name, g.target, '${g.day}', g.removed ? 1 : 0, i],
    ],
  };

  bool sameAs(Records other) => '$rows' == '${other.rows}';
}

/// The changed dates of a schedule as text, always in the same order.
String _changes(Schedule s) => jsonEncode({
  for (final key in s.changes.keys.toList()..sort())
    if (s.changes[key] case (:final amount, :final day, :final skipped))
      key: [amount, day?.toString(), skipped],
});

Map<String, Change> _readChanges(String text) =>
    (jsonDecode(text) as Map<String, dynamic>).map((key, value) {
      final [amount as int?, day as String?, skipped as bool] =
          value as List<dynamic>;
      return MapEntry(key, (amount: amount, day: _day(day), skipped: skipped));
    });

Day? _day(Object? v) => v == null ? null : Day.parse(v as String);

/// Where the app keeps its records. Tests use one that stays in memory.
abstract interface class RecordStore {
  /// Null on a new install.
  Future<Records?> load();
  Future<void> save(Records next);
  Future<void> erase();

  /// The latest changes to the plan, the newest first.
  Future<List<Edit>> edits(int count);

  /// The photos of these entries, oldest first.
  Future<List<String>> photos(Set<String> entries);
  Future<Uint8List?> photo(String id);
  Future<void> addPhoto(String id, String entry, Uint8List image);
  Future<void> removePhoto(String id);

  /// Deletes the photos of every entry that is not in [entries].
  Future<void> keepPhotos(Set<String> entries);

  /// The entries with photos that are not in [entries], oldest first.
  Future<List<String>> drafts(Set<String> entries);

  /// Writes a temporary file that only [password] opens.
  Future<File> backup(String password);

  /// Checks a backup and gets it ready. Nothing in use changes yet.
  Future<BackupInfo> stage(File from, String password, Preferences keep);

  /// Replaces everything with the backup that was checked last.
  Future<void> useStaged();

  /// Deletes temporary files.
  Future<void> clearTemp();
}

/// What a backup holds.
typedef BackupInfo = ({Records records, int photos});

/// The saved records cannot be used. Nothing was changed.
class RecordsProblem implements Exception {
  final String message;
  const RecordsProblem(this.message);
  @override
  String toString() => message;
}

/// Saved by a later version of the app.
class NewerRecords extends RecordsProblem {
  const NewerRecords() : super('These records need a newer app version');
}

/// Opens or creates an encrypted database. Throws a [SqliteException] when the
/// key is wrong.
///
/// A backup is opened with a password, so it uses a slower method that makes
/// guessing expensive.
Database openEncrypted(File file, String key, {bool backup = false}) {
  final db = sqlite3.open(file.path);
  try {
    // Plain SQLite would ignore the key and store readable text.
    if (db.select('PRAGMA cipher').isEmpty) {
      throw const RecordsProblem('Encryption is not available');
    }
    if (backup) {
      db.execute("PRAGMA cipher = 'sqlcipher'");
      db.execute('PRAGMA kdf_iter = 256000');
    }
    db.execute("PRAGMA key = '${key.replaceAll("'", "''")}'");
    // Reading is what proves the key.
    db.select('SELECT count(*) FROM sqlite_schema');
    db.execute('PRAGMA foreign_keys = ON');
    db.execute('PRAGMA synchronous = EXTRA');
    return db;
  } catch (_) {
    db.close();
    rethrow;
  }
}

/// Each step upgrades the database by one version. Never edit a released step.
const _versions = [
  '''
  CREATE TABLE settings (
    id INTEGER PRIMARY KEY CHECK (id = 1),
    name TEXT NOT NULL,
    opening INTEGER CHECK (opening >= 0),
    buffer INTEGER CHECK (buffer >= 0),
    next_payday TEXT,
    original TEXT
  ) STRICT;
  CREATE TABLE schedules (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    flow TEXT NOT NULL,
    amount INTEGER NOT NULL CHECK (amount > 0),
    first TEXT NOT NULL,
    every_days INTEGER,
    month_days TEXT NOT NULL,
    times INTEGER CHECK (times > 0),
    until TEXT,
    final_amount INTEGER CHECK (final_amount > 0),
    reliable INTEGER NOT NULL CHECK (reliable IN (0, 1))
  ) STRICT;
  CREATE TABLE entries (
    seq INTEGER PRIMARY KEY,
    id TEXT NOT NULL UNIQUE,
    day TEXT NOT NULL,
    title TEXT NOT NULL,
    settles TEXT,
    reverses TEXT UNIQUE REFERENCES entries (id)
  ) STRICT;
  CREATE TABLE lines (
    entry TEXT NOT NULL REFERENCES entries (id),
    n INTEGER NOT NULL,
    account TEXT NOT NULL,
    amount INTEGER NOT NULL CHECK (amount <> 0),
    PRIMARY KEY (entry, n)
  ) STRICT;
  CREATE TABLE goals (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    target INTEGER NOT NULL CHECK (target > 0),
    day TEXT NOT NULL,
    removed INTEGER NOT NULL CHECK (removed IN (0, 1))
  ) STRICT;
  CREATE TRIGGER entries_stay BEFORE UPDATE ON entries
    BEGIN SELECT RAISE(ABORT, 'History cannot be changed'); END;
  CREATE TRIGGER entries_kept BEFORE DELETE ON entries
    BEGIN SELECT RAISE(ABORT, 'History cannot be changed'); END;
  CREATE TRIGGER lines_stay BEFORE UPDATE ON lines
    BEGIN SELECT RAISE(ABORT, 'History cannot be changed'); END;
  CREATE TRIGGER lines_kept BEFORE DELETE ON lines
    BEGIN SELECT RAISE(ABORT, 'History cannot be changed'); END;
  ''',
  '''
  ALTER TABLE settings ADD COLUMN remind TEXT NOT NULL DEFAULT '';
  ALTER TABLE settings ADD COLUMN remind_at INTEGER NOT NULL DEFAULT 540
    CHECK (remind_at BETWEEN 0 AND 1439);
  ALTER TABLE settings ADD COLUMN app_lock INTEGER NOT NULL DEFAULT 0
    CHECK (app_lock IN (0, 1));
  ''',
  '''
  ALTER TABLE schedules ADD COLUMN stop TEXT;
  ALTER TABLE schedules ADD COLUMN changes TEXT NOT NULL DEFAULT '{}';
  ''',
  '''
  ALTER TABLE entries ADD COLUMN category TEXT;
  ALTER TABLE entries ADD COLUMN note TEXT;
  ''',
  '''
  CREATE TABLE accounts (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    kind TEXT NOT NULL,
    digits TEXT,
    archived INTEGER NOT NULL CHECK (archived IN (0, 1))
  ) STRICT;
  ALTER TABLE schedules ADD COLUMN pays TEXT;
  ''',
  '''
  ALTER TABLE entries ADD COLUMN refunds TEXT REFERENCES entries (id);
  ALTER TABLE schedules ADD COLUMN gross INTEGER CHECK (gross > 0);
  ALTER TABLE settings ADD COLUMN backed_up TEXT;
  CREATE TABLE inbox (
    id TEXT PRIMARY KEY,
    read INTEGER NOT NULL CHECK (read IN (0, 1)),
    until TEXT
  ) STRICT;
  ''',
  '''
  ALTER TABLE settings ADD COLUMN look TEXT NOT NULL DEFAULT 'system';
  ALTER TABLE settings ADD COLUMN checklist INTEGER NOT NULL DEFAULT 1
    CHECK (checklist IN (0, 1));
  CREATE TABLE edits (
    seq INTEGER PRIMARY KEY,
    at INTEGER NOT NULL,
    action TEXT NOT NULL,
    subject TEXT NOT NULL,
    field TEXT NOT NULL,
    before TEXT,
    after TEXT,
    money INTEGER NOT NULL CHECK (money IN (0, 1))
  ) STRICT;
  CREATE TRIGGER edits_stay BEFORE UPDATE ON edits
    BEGIN SELECT RAISE(ABORT, 'History cannot be changed'); END;
  CREATE TRIGGER edits_kept BEFORE DELETE ON edits
    BEGIN SELECT RAISE(ABORT, 'History cannot be changed'); END;
  ''',
  '''
  ALTER TABLE schedules ADD COLUMN every_months INTEGER NOT NULL DEFAULT 1
    CHECK (every_months > 0);
  ''',
  '''
  ALTER TABLE goals ADD COLUMN place INTEGER NOT NULL DEFAULT 0;
  ''',
];

/// The encrypted file. Every save happens completely or not at all.
final class RecordFile {
  final Database db;
  RecordFile._(this.db);

  static final _key = RegExp(r'^[0-9a-f]{64}$');

  /// Opens or creates the file. Throws when it is damaged, newer than this app
  /// or locked with another key, and leaves the file as it was.
  ///
  /// A [backup] takes the person's password as its key.
  factory RecordFile.open(File file, String key, {bool backup = false}) {
    if (!backup && !_key.hasMatch(key)) {
      throw const RecordsProblem('The key is damaged');
    }
    final Database db;
    try {
      db = openEncrypted(file, key, backup: backup);
    } on SqliteException {
      throw const RecordsProblem('The records could not be opened');
    }
    try {
      final check = db.select('PRAGMA quick_check');
      if (check.length != 1 || check.single.values.single != 'ok') {
        throw const RecordsProblem('The records are damaged');
      }
      _upgrade(db);
      final opened = RecordFile._(db);
      opened._mark();
      return opened;
    } on SqliteException {
      db.close();
      throw const RecordsProblem('The records could not be opened');
    } catch (_) {
      db.close();
      rethrow;
    }
  }

  static void _upgrade(Database db) {
    final now = db.userVersion;
    if (now > _versions.length) {
      throw const NewerRecords();
    }
    for (var v = now; v < _versions.length; v++) {
      _whole(db, () {
        db.execute(_versions[v]);
        db.userVersion = v + 1;
      });
    }
  }

  static void _whole(Database db, void Function() work) {
    db.execute('BEGIN IMMEDIATE');
    try {
      work();
      db.execute('COMMIT');
    } catch (_) {
      // Some errors already ended the transaction.
      if (!db.autocommit) db.execute('ROLLBACK');
      rethrow;
    }
  }

  List<List<Object?>> _all(String table, String order) => [
    for (final r in db.select('SELECT * FROM $table ORDER BY $order')) r.values,
  ];

  /// Marks a file that holds a plan. It is saved together with the plan.
  static const _holdsPlan = 0x424d5031;

  /// Versions before 0.4.0 did not mark their files. Without the mark, a plan
  /// that later loses its settings would look like a new install.
  void _mark() {
    if (db.select('SELECT 1 FROM settings').isNotEmpty &&
        db.select('PRAGMA application_id').single.values.single == 0) {
      db.execute('PRAGMA application_id = $_holdsPlan');
    }
  }

  /// A plan was saved here, but its settings are gone.
  bool get _lostSettings =>
      db.select('SELECT 1 FROM settings').isEmpty &&
      (db.select('PRAGMA application_id').single.values.single != 0 ||
          [
            'schedules',
            'entries',
            'goals',
          ].any((t) => db.select('SELECT 1 FROM $t LIMIT 1').isNotEmpty));

  /// Null when nothing was saved yet.
  Records? read() {
    if (_lostSettings) throw const RecordsProblem('The records are damaged');
    final settings = _all('settings', 'id');
    if (settings.isEmpty) return null;
    try {
      final s = settings.single;
      final lines = <String, List<Line>>{};
      for (final r in _all('lines', 'entry, n')) {
        (lines[r[0]! as String] ??= []).add((
          account: r[2]! as String,
          amount: r[3]! as int,
        ));
      }
      return Records(
        s[1]! as String,
        Plan(
          opening: s[2] as int?,
          buffer: s[3] as int?,
          nextPayday: _day(s[4]),
          schedules: [
            for (final r in _all('schedules', 'rowid'))
              Schedule(
                id: r[0]! as String,
                name: r[1]! as String,
                flow: Flow.values.byName(r[2]! as String),
                amount: r[3]! as int,
                first: Day.parse(r[4]! as String),
                repeat: Repeat.saved(r[5] as int?, [
                  for (final d in (r[6]! as String).split(','))
                    if (d.isNotEmpty) int.parse(d),
                ], r[15]! as int),
                times: r[7] as int?,
                until: _day(r[8]),
                finalAmount: r[9] as int?,
                reliable: r[10] == 1,
                stop: r[11] as String?,
                changes: _readChanges(r[12]! as String),
                pays: r[13] as String?,
                gross: r[14] as int?,
              ),
          ],
          accounts: [
            for (final r in _all('accounts', 'rowid'))
              Account(
                r[0]! as String,
                r[1]! as String,
                AccountKind.values.byName(r[2]! as String),
                digits: r[3] as String?,
                archived: r[4] == 1,
              ),
          ],
          journal: Journal([
            for (final r in _all('entries', 'seq'))
              Entry(
                id: r[1]! as String,
                day: Day.parse(r[2]! as String),
                title: r[3]! as String,
                lines: lines[r[1]] ?? const [],
                settles: r[4] as String?,
                reverses: r[5] as String?,
                category: r[6] == null
                    ? null
                    : Category.values.byName(r[6]! as String),
                note: r[7] as String?,
                refunds: r[8] as String?,
              ),
          ]),
        ),
        goals: [
          for (final r in _all('goals', 'place, rowid'))
            Goal(
              r[0]! as String,
              r[1]! as String,
              r[2]! as int,
              Day.parse(r[3]! as String),
              removed: r[4] == 1,
            ),
        ],
        original: s[5] as String?,
        prefs: Preferences(
          remind: {
            for (final d in (s[6]! as String).split(','))
              if (d.isNotEmpty) int.parse(d),
          },
          remindAt: s[7]! as int,
          lock: s[8] == 1,
          backedUp: _day(s[9]),
          look: Look.values.byName(s[10]! as String),
          checklist: s[11] == 1,
        ),
        inbox: {
          for (final r in _all('inbox', 'id'))
            r[0]! as String: (read: r[1] == 1, until: _day(r[2])),
        },
      );
    } on Object catch (_) {
      // Never show totals from records that do not make sense.
      throw const RecordsProblem('The records are damaged');
    }
  }

  /// Saves [next] completely, or changes nothing.
  ///
  /// Also writes down what changed, unless [note] is false.
  void save(Records next, {bool note = true}) => _whole(db, () {
    if (_lostSettings) throw const RecordsProblem('The records are damaged');
    if (note) {
      final now = DateTime.now().millisecondsSinceEpoch;
      addEdits(editsBetween(read(), next, now));
    }
    db.execute('PRAGMA application_id = $_holdsPlan');
    final rows = next.rows;
    final original = db
        .select('SELECT original FROM settings')
        .firstOrNull?['original'];
    if (original != null && original != next.original) {
      throw const RecordsProblem('This would drop the first plan');
    }
    final saved = _all('entries', 'seq'), entries = rows['entries']!;
    if (entries.length < saved.length ||
        '$saved' != '${entries.sublist(0, saved.length)}') {
      throw const RecordsProblem('This would change saved history');
    }
    for (final table in ['schedules', 'goals', 'accounts']) {
      final ids = {for (final r in rows[table]!) r.first};
      if (_all(table, 'rowid').any((r) => !ids.contains(r.first))) {
        throw RecordsProblem('This would drop saved $table');
      }
    }
    _put('settings', rows['settings']!, 'id');
    _put('schedules', rows['schedules']!, 'id');
    _put('goals', rows['goals']!, 'id');
    _put('accounts', rows['accounts']!, 'id');
    db.execute('DELETE FROM inbox');
    _put('inbox', rows['inbox']!);
    final added = {for (final e in entries.skip(saved.length)) e[1]};
    _put('entries', entries.skip(saved.length));
    _put('lines', rows['lines']!.where((l) => added.contains(l.first)));
  });

  void addEdits(List<Edit> edits) => _put('edits', [
    for (final e in edits) [null, ...e.row],
  ]);

  /// The latest [count] changes, the newest first. All of them without it.
  List<Edit> edits([int count = -1]) => [
    for (final r in db.select(
      'SELECT * FROM (SELECT * FROM edits ORDER BY seq DESC LIMIT ?) ORDER BY at DESC, seq',
      [count],
    ))
      Edit(
        r['at'] as int,
        r['action'] as String,
        r['subject'] as String,
        r['field'] as String,
        r['before'] as String?,
        r['after'] as String?,
        money: r['money'] == 1,
      ),
  ];

  /// Whether both files hold the same history of changes.
  bool sameEdits(RecordFile other) =>
      '${_all('edits', 'seq')}' == '${other._all('edits', 'seq')}';

  /// Copies the history of changes into an empty one.
  void copyEdits(RecordFile to) =>
      _whole(to.db, () => to._put('edits', _all('edits', 'seq')));

  void _put(String table, Iterable<List<Object?>> rows, [String? key]) {
    if (rows.isEmpty) return;
    final columns = [
      for (final r in db.select('PRAGMA table_info($table)'))
        r['name'] as String,
    ];
    final update = key == null
        ? ''
        : ' ON CONFLICT ($key) DO UPDATE SET '
              '${columns.where((c) => c != key).map((c) => '$c = excluded.$c').join(', ')}';
    final insert = db.prepare(
      'INSERT INTO $table VALUES (${columns.map((_) => '?').join(', ')})$update',
    );
    try {
      rows.forEach(insert.execute);
    } finally {
      insert.close();
    }
  }

  void close() => db.close();
}
