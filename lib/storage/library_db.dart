import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

import '../features/annotation/mark.dart';
import '../features/reader/page_space.dart';

class Paper {
  const Paper(this.id, this.title, this.pages, this.position);
  final String id, title;
  final int pages;
  final Bookmark position;
}

class LibraryDb extends GeneratedDatabase {
  LibraryDb(this.root)
    : super(
        NativeDatabase.createInBackground(File('${root.path}/ashfold.sqlite')),
      );
  final Directory root;
  File file(String id) => File('${root.path}/$id.pdf');

  @override
  int get schemaVersion => 1;
  // All schema changes and queries use Drift's explicit SQL API.
  @override
  Iterable<TableInfo> get allTables => const [];
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (_) => transaction(() async {
      await customStatement('''CREATE TABLE paper(
        id TEXT PRIMARY KEY, title TEXT NOT NULL UNIQUE, pages INTEGER NOT NULL,
        imported INTEGER NOT NULL, opened INTEGER NOT NULL,
        position TEXT NOT NULL DEFAULT '[1,0.5,0,1]')''');
      await customStatement('''CREATE TABLE mark(
        paper TEXT REFERENCES paper(id) NOT NULL, id INTEGER NOT NULL,
        body TEXT NOT NULL, PRIMARY KEY(paper,id))''');
      await customStatement(
        'CREATE TABLE setting(key TEXT PRIMARY KEY,value TEXT NOT NULL)',
      );
    }),
    onUpgrade: (_, from, to) =>
        throw StateError('Unsupported schema $from → $to'),
    beforeOpen: (_) => customStatement('PRAGMA foreign_keys=ON'),
  );

  Future<List<Paper>> recent() async => [
    for (final r in await customSelect(
      'SELECT * FROM paper ORDER BY opened DESC',
    ).get())
      Paper(
        r.read('id'),
        r.read('title'),
        r.read('pages'),
        Bookmark.read(jsonDecode(r.read('position'))),
      ),
  ];

  Future<void> insertPaper(String id, String title, int pages) async {
    final time = DateTime.now().microsecondsSinceEpoch;
    await customStatement(
      'INSERT INTO paper(id,title,pages,imported,opened) VALUES(?,?,?,?,?)',
      [id, title, pages, time, time],
    );
  }

  Future<void> touch(String id) => customStatement(
    'UPDATE paper SET opened=? WHERE id=?',
    [DateTime.now().microsecondsSinceEpoch, id],
  );
  Future<void> renamePaper(String id, String title) =>
      customStatement('UPDATE paper SET title=? WHERE id=?', [title, id]);
  Future<void> savePosition(String id, Bookmark position) => customStatement(
    'UPDATE paper SET position=? WHERE id=?',
    [jsonEncode(position), id],
  );
  Future<List<Mark>> marks(String id) async => [
    for (final r in await customSelect(
      'SELECT body FROM mark WHERE paper=? ORDER BY id',
      variables: [Variable(id)],
    ).get())
      Mark.read(jsonDecode(r.read('body'))),
  ];

  Future<void> apply(String id, Edit edit) => transaction(() async {
    for (final m in edit.removed) {
      await customStatement('DELETE FROM mark WHERE paper=? AND id=?', [
        id,
        m.id,
      ]);
    }
    for (final m in edit.added) {
      await customStatement('INSERT INTO mark(paper,id,body) VALUES(?,?,?)', [
        id,
        m.id,
        jsonEncode(m),
      ]);
    }
  });

  Future<Map<String, dynamic>> settings() async => {
    for (final row in await customSelect('SELECT * FROM setting').get())
      row.read<String>('key'): jsonDecode(row.read('value')),
  };
  Future<void> set(String key, Object value) => customStatement(
    'INSERT INTO setting VALUES(?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value',
    [key, jsonEncode(value)],
  );
}
