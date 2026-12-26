import 'dart:io';

import 'package:ashfold/features/annotation/mark.dart';
import 'package:ashfold/features/library/import.dart';
import 'package:ashfold/features/reader/page_space.dart';
import 'package:ashfold/features/reader/text_map.dart';
import 'package:ashfold/storage/library_db.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:pdfrx/pdfrx.dart';

import 'fixtures/papers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late File pdf;
  setUpAll(() async {
    root = await Directory.systemTemp.createTemp('ashfold-');
    Pdfrx.cacheDirectoryPath = root.path;
    await pdfrxFlutterInitialize();
    pdf = await File('${root.path}/original.pdf').writeAsBytes(paper());
  });
  tearDownAll(() => root.delete(recursive: true));

  test('page points survive scroll, zoom, pane offset and resize', () {
    for (final scale in [.25, 1.0, 3.78]) {
      final space = PageSpace(
        const Size(600, 800),
        Rect.fromLTWH(303, -780, 600 * scale, 800 * scale),
      );
      const p = Offset(156, 400);
      expect((space.fromView(space.toView(p)) - p).distance, lessThan(1e-8));
    }
    final b = Bookmark.capture(
      4,
      const Rect.fromLTWH(10, 300, 400, 400),
      const Offset(110, 500),
      1.8,
    );
    expect(
      b.center(const Rect.fromLTWH(100, 50, 200, 300)),
      const Offset(150, 200),
    );
  });

  test(
    'PDFium returns real outlines, links, selectable words and sentences',
    () async {
      final doc = await PdfDocument.openFile(pdf.path);
      addTearDown(doc.dispose);
      expect((await doc.loadOutline()).single.dest?.pageNumber, 2);
      expect((await doc.pages.first.loadLinks()).single.dest?.pageNumber, 2);
      final map = await TextMap.load(doc.pages.first);
      const at = Offset(155, 130);
      expect(map.character(at)?.value, isNotEmpty);
      final result = map.select([at])!;
      expect(result.text, 'Optical');
      expect(result.sentence, 'Optical signals reveal structure.');
      expect(result.boxes.single.contains(at), isTrue);
      expect(
        map.select([at, const Offset(170, 132), const Offset(208, 129)])?.text,
        'Optical signals',
      );
      expect(map.select([const Offset(500, 685)]), isNull);
    },
  );
  test(
    'two columns, reversed order, wrapped hyphens and uniform bands',
    () async {
      final doc = await PdfDocument.openFile(pdf.path);
      addTearDown(doc.dispose);
      final map = await TextMap.load(doc.pages[1]);
      final cross = map.select([
        const Offset(115, 135),
        const Offset(132, 137),
        const Offset(148, 158),
      ])!;
      expect(cross.text, 'these international research');
      expect(cross.boxes, hasLength(2));
      expect(cross.sentence, 'Compare these international research methods.');
      final word = map.select([const Offset(165, 135)])!;
      expect(word.text, 'international');
      expect(word.boxes.first.top, cross.boxes.first.top);
      final across = map.select([
        const Offset(60, 135),
        const Offset(395, 135),
      ])!;
      expect(across.text, isNot(contains('Other')));
      expect(across.boxes.every((r) => r.right < 300), isTrue);
      expect(map.select([const Offset(326, 135)])?.text, 'Other');
    },
  );

  test('renders charts, handles textless pages, mixed sizes, rotation and long document', () async {
    final doc = await PdfDocument.openData(paper(pages: 180));
    addTearDown(doc.dispose);
    expect(doc.pages.length, 180);
    for (final i in [2, 3, 4, 5, 179]) {
      final image = await doc.pages[i].render(fullWidth: 300, fullHeight: 400);
      expect(image!.pixels.length, 300 * 400 * 4);
      image.dispose();
    }
    expect((await TextMap.load(doc.pages[3])).isEmpty, isTrue);
    expect(doc.pages[4].width, 900);
    final p = doc.pages[5];
    expect(p.width, 800);
    final r = const PdfRect(90, 180, 115, 110);
    expect(
      r
          .toRect(page: p, scaledPageSize: p.size * 2)
          .toPdfRect(page: p, scaledPageSize: p.size * 2),
      r,
    );
    expect(
      (await TextMap.load(p)).select([const Offset(137, 105)])?.text,
      'Rotated',
    );
  });
  test('managed original, deduplication, annotation transaction and position survive reopen', () async {
    final dir = await root.createTemp('db');
    var db = LibraryDb(dir);
    addTearDown(() => db.close());
    final result = await importPdf(db, XFile(pdf.path));
    final id = result.paper.id;
    expect(result.duplicate, isFalse);
    expect((await importPdf(db, XFile(pdf.path))).duplicate, isTrue);
    expect(db.file(id).path, isNot(pdf.path));
    expect(await db.file(id).readAsBytes(), paper());
    final stroke = Mark(
      id: 1,
      page: 3,
      tool: Tool.ink,
      color: 42,
      width: 2,
      points: [const Offset(0, 0), const Offset(40, 60)],
    );
    final highlight = Mark(
      id: 2,
      page: 1,
      tool: Tool.focus,
      color: 77,
      width: 4,
      boxes: [const Rect.fromLTWH(50, 30, 60, 10)],
      note: 'test',
      quote: 'Optical',
    );
    await db.apply(id, Edit(added: [stroke, highlight]));
    await expectLater(
      db.apply(id, Edit(removed: [stroke], added: [highlight])),
      throwsA(anything),
    );
    await db.savePosition(id, const Bookmark(3, .57, .123, 2.4));
    await db.set('pins', ['ink', 'focus']);
    await db.close();
    db = LibraryDb(dir);
    expect((await db.recent()).single.position.toJson(), [3, .57, .123, 2.4]);
    final restored = await db.marks(id);
    expect(restored.map((m) => m.toJson()), [
      stroke.toJson(),
      highlight.toJson(),
    ]);
    expect(restored.first.hit(const Offset(20, 30), 1), isTrue);
    expect((await db.settings())['pins'], ['ink', 'focus']);
    expect(await pdf.readAsBytes(), paper());
    final bad = await File('${root.path}/bad.pdf').writeAsString('invalid');
    await expectLater(
      importPdf(db, XFile(bad.path)),
      throwsA(isA<PdfException>()),
    );
    expect(await db.recent(), hasLength(1));
  });
}
