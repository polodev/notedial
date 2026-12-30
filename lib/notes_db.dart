import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import 'models.dart';

/// Notes, favorites and spam marks. Kept on the phone only.
class NotesDb {
  NotesDb._(this._db);
  final Database _db;

  /// [factory] and [path] are only passed by tests.
  static Future<NotesDb> open({DatabaseFactory? factory, String? path}) async {
    final f = factory ?? databaseFactory;
    final db = await f.openDatabase(
      path ?? join(await f.getDatabasesPath(), 'notes.db'),
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE notes ('
            'id INTEGER PRIMARY KEY AUTOINCREMENT, '
            'number TEXT NOT NULL, '
            'body TEXT NOT NULL, '
            'time INTEGER NOT NULL, '
            'call_time INTEGER)',
          );
          await db.execute(
            'CREATE TABLE flags ('
            'number TEXT PRIMARY KEY, '
            'favorite INTEGER, '
            'spam INTEGER NOT NULL)',
          );
        },
      ),
    );
    return NotesDb._(db);
  }

  /// Newest first.
  Future<List<Note>> all() async => [
    for (final r in await _db.query('notes', orderBy: 'time DESC, id DESC'))
      Note(
        id: r['id'] as int,
        number: r['number'] as String,
        body: r['body'] as String,
        time: DateTime.fromMillisecondsSinceEpoch(r['time'] as int),
        callTime: switch (r['call_time']) {
          final int ms => DateTime.fromMillisecondsSinceEpoch(ms),
          _ => null,
        },
      ),
  ];

  static Map<String, Object?> _row(Note note) => {
    'number': note.number,
    'body': note.body,
    'time': note.time.millisecondsSinceEpoch,
    'call_time': note.callTime?.millisecondsSinceEpoch,
  };

  /// Adds all of them, or none if something goes wrong.
  Future<void> addAll(List<Note> notes) => _db.transaction((t) async {
    for (final n in notes) {
      await t.insert('notes', _row(n));
    }
  });

  Future<void> save(Note note) async {
    final row = _row(note);
    if (note.id == null) {
      await _db.insert('notes', row);
    } else {
      await _db.update('notes', row, where: 'id = ?', whereArgs: [note.id]);
    }
  }

  Future<List<NumberFlags>> flags() async => [
    for (final r in await _db.query('flags'))
      NumberFlags(
        number: r['number'] as String,
        favorite: switch (r['favorite']) {
          final int f => f == 1,
          _ => null,
        },
        spam: r['spam'] == 1,
      ),
  ];

  Future<void> saveFlags(NumberFlags f) => _db.insert('flags', {
    'number': f.number,
    'favorite': switch (f.favorite) {
      true => 1,
      false => 0,
      null => null,
    },
    'spam': f.spam ? 1 : 0,
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> close() => _db.close();

  Future<void> delete(int id) => _db.delete('notes', where: 'id = ?', whereArgs: [id]);
}
