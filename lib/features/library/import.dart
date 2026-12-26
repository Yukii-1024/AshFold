import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../storage/library_db.dart';
import '../reader/page_space.dart';

Future<String> _digest(String path) async =>
    (await sha256.bind(File(path).openRead()).single).toString();

/// Validate exactly the bytes we will keep. A failed insert can leave an
/// unreferenced copy, never a row pointing at a partially written document.
Future<({Paper paper, bool duplicate})> importPdf(
  LibraryDb db,
  XFile source,
) async {
  final tmp = await db.root.createTemp('import-');
  try {
    final staging = File('${tmp.path}/source.pdf');
    await source.openRead().cast<List<int>>().pipe(staging.openWrite());
    final id = await compute(_digest, staging.path);
    final papers = await db.recent();
    final existing = papers.where((p) => p.id == id).firstOrNull;
    final file = db.file(id);
    if (existing != null && await file.exists()) {
      return (paper: existing, duplicate: true);
    }
    final doc = await PdfDocument.openFile(
      staging.path,
      useProgressiveLoading: true,
    );
    int pages;
    try {
      pages = doc.pages.length;
      if (pages == 0) throw const FormatException('Empty PDF');
    } finally {
      await doc.dispose();
    }
    if (!await file.exists()) {
      await staging.rename(file.path);
    } else if (await compute(_digest, file.path) != id) {
      throw const FileSystemException('Conflicting library copy');
    }
    if (existing != null) return (paper: existing, duplicate: false);
    final base = source.name
        .replaceFirst(RegExp(r'\.pdf$', caseSensitive: false), '')
        .trim();
    final name = base.isEmpty ? 'PDF' : base;
    var title = name;
    for (var i = 1; papers.any((p) => p.title == title); i++) {
      title = '${name}_$i';
    }
    await db.insertPaper(id, title, pages);
    return (
      paper: Paper(id, title, pages, const Bookmark(1, .5, 0, 1)),
      duplicate: false,
    );
  } finally {
    await tmp.delete(recursive: true);
  }
}
