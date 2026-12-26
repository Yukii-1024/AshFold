import 'dart:io';
import 'dart:ui' as ui;

import 'package:ashfold/features/annotation/mark.dart';
import 'package:ashfold/features/annotation/painting.dart';
import 'package:ashfold/features/annotation/tools.dart';
import 'package:ashfold/features/reader/page_space.dart';
import 'package:ashfold/features/reader/reading_tab.dart';
import 'package:ashfold/features/reader/text_map.dart';
import 'package:ashfold/features/translation/translator.dart';
import 'package:ashfold/storage/library_db.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('margin lead-in, reversed order, spacing, Unicode, paragraph and heading', () {
    final glyphs = <Glyph>[];
    void word(String text, double x, double y, {double h = 10}) {
      for (final (i, rune) in text.runes.indexed) {
        glyphs.add(Glyph(String.fromCharCode(rune), Rect.fromLTWH(x, y, 5, h)));
        x += i.isEven ? 7 : 5.5;
      }
    }

    word('Title', 20, 0, h: 18);
    word('Independent', 20, 86);
    word('change.', 65, 44);
    word('Δrate', 20, 44);
    word('Naïve', 20, 30);
    word('βeta', 64, 30);
    word('Other', 103, 30);
    final map = TextMap.fromGlyphs(glyphs.reversed);
    expect(map.character(const Offset(35, 34))?.value, 'ï');
    expect(map.word(const Offset(35, 34)), 'Naïve');
    final sample = map.select([
      const Offset(0, 36),
      const Offset(24, 34),
      const Offset(45, 36),
      const Offset(79, 37),
    ])!;
    expect(sample.text, 'Naïve βeta');
    expect(sample.sentence, 'Naïve βeta Δrate change.');
    // Fast 2-point flick starting in the left margin and ending in the gutter.
    expect(
      map.select([const Offset(0, 35), const Offset(96, 35)])?.text,
      'Naïve βeta',
    );
    // Multi-line stroke overshooting line 2 into the column gutter.
    expect(
      map.select([const Offset(70, 35), const Offset(98, 49)])?.text,
      'βeta Δrate change',
    );
    expect(
      map.select([const Offset(77, 36), const Offset(25, 34)])?.boxes,
      sample.boxes,
    );
    expect(
      map.select([const Offset(32, 32), const Offset(109, 34)])?.text,
      sample.text,
    );
    expect(map.select([const Offset(114, 33)])?.text, 'Other');
    expect(map.select([const Offset(42, 91)])?.sentence, 'Independent');
  });

  test('tight LaTeX glyph boxes keep uniform height, separate adjacent words, and bridge-merge', () {
    const ascenders = {'t', 'b', 'l', 'd', 'k', 'f', 'T'};
    const descenders = {'p', 'y'};
    final glyphs = <Glyph>[];
    var x = 52.0;
    const words = [
      'tem',
      'to',
      'enable',
      'user',
      'space',
      'to',
      'extend',
      'kernel',
      'functionality.',
      'To',
    ];
    final wordCenters = <String, double>{};
    for (final (wi, w) in words.indexed) {
      final startX = x;
      for (var ci = 0; ci < w.length; ci++) {
        final ch = w[ci];
        final top = ch == '.' ? 98.9 : (ascenders.contains(ch) ? 93.4 : 95.9);
        final bottom = descenders.contains(ch) ? 102.1 : 100.0;
        final width = ch == '.' ? 1.2 : 4.2;
        glyphs.add(Glyph(ch, Rect.fromLTRB(x, top, x + width, bottom)));
        x += width + (w == 'extend' && ch == 't' ? 1.45 : 0.35);
      }
      wordCenters[w] = (startX + x) / 2;
      if (wi + 1 < words.length) {
        glyphs.add(Glyph(' ', Rect.fromLTRB(x, 95.9, x + 6.2, 100.0)));
        x += 6.2;
      }
    }

    final map = TextMap.fromGlyphs(glyphs);

    // 1. Full-line sweep produces ONE intact band and never splits "extend".
    final full = map.select([const Offset(50, 97.5), Offset(x + 4, 98.5)])!;
    expect(full.boxes, hasLength(1));
    expect(
      full.text,
      'tem to enable user space to extend kernel functionality. To',
    );

    // 2. Highlighting adjacent words "user" and "space" separately keeps
    //    them distinct (no auto-join) while sharing identical band height.
    final userX = wordCenters['user']!;
    final spaceX = wordCenters['space']!;
    final extendX = wordCenters['extend']!;

    final resUser = map.resolveHighlight(
      [Offset(userX - 4, 98), Offset(userX + 4, 98)],
      const [],
      page: 1,
      tool: Tool.focus,
      color: 0x5cffc533,
    )!;
    expect(resUser.quote, 'user');
    final markUser = Mark(
      id: 1,
      page: 1,
      tool: Tool.focus,
      color: 0x5cffc533,
      width: 11.5,
      boxes: resUser.boxes,
      quote: resUser.quote,
    );

    final resSpace = map.resolveHighlight(
      [Offset(spaceX - 4, 98), Offset(spaceX + 4, 98)],
      [markUser],
      page: 1,
      tool: Tool.focus,
      color: 0x5cffc533,
    )!;
    expect(resSpace.quote, 'space');
    expect(resSpace.replaced, isEmpty);
    expect(resUser.boxes.single.right, lessThan(resSpace.boxes.single.left));
    expect(resUser.boxes.single.top, closeTo(resSpace.boxes.single.top, 1e-6));
    expect(
      resUser.boxes.single.bottom,
      closeTo(resSpace.boxes.single.bottom, 1e-6),
    );

    final markSpace = Mark(
      id: 2,
      page: 1,
      tool: Tool.focus,
      color: 0x5cffc533,
      width: 11.5,
      boxes: resSpace.boxes,
      quote: resSpace.quote,
    );

    // 3. Drawing a tiny bridge in the whitespace gap merges "user" + "space".
    final gapMid =
        (markUser.boxes.single.right + markSpace.boxes.single.left) / 2;
    final bridged = map.resolveHighlight(
      [Offset(gapMid - 1, 98), Offset(gapMid + 1, 98)],
      [markUser, markSpace],
      page: 1,
      tool: Tool.focus,
      color: 0x5cffc533,
    )!;
    expect(bridged.replaced, hasLength(2));
    expect(bridged.boxes, hasLength(1));
    expect(bridged.quote, 'user space');

    final markUserSpace = Mark(
      id: 3,
      page: 1,
      tool: Tool.focus,
      color: 0x5cffc533,
      width: 11.5,
      boxes: bridged.boxes,
      quote: bridged.quote,
    );

    // 4. Highlight "extend" separately, then bridge across "to" to join all.
    final resExtend = map.resolveHighlight(
      [Offset(extendX - 5, 98), Offset(extendX + 5, 98)],
      [markUserSpace],
      page: 1,
      tool: Tool.focus,
      color: 0x5cffc533,
    )!;
    expect(resExtend.quote, 'extend');
    expect(resExtend.replaced, isEmpty);
    final markExtend = Mark(
      id: 4,
      page: 1,
      tool: Tool.focus,
      color: 0x5cffc533,
      width: 11.5,
      boxes: resExtend.boxes,
      quote: resExtend.quote,
    );

    final joinedPhrase = map.resolveHighlight(
      [
        Offset(markUserSpace.boxes.single.right - 2, 98),
        Offset(markExtend.boxes.single.left + 2, 98),
      ],
      [markUserSpace, markExtend],
      page: 1,
      tool: Tool.focus,
      color: 0x5cffc533,
    )!;
    expect(joinedPhrase.replaced, hasLength(2));
    expect(joinedPhrase.boxes, hasLength(1));
    expect(joinedPhrase.quote, 'user space to extend');
  });

  Mark band(int id, double x) => Mark(
    id: id,
    page: 1,
    tool: Tool.focus,
    color: 0x66eeaa33,
    width: 1,
    boxes: [Rect.fromLTWH(x, 2, 30, 10)],
    quote: 'data',
  );
  test('overlapping highlights and a live preview do not darken', () async {
    final recorder = ui.PictureRecorder();
    final draft = ValueNotifier<Mark?>(band(3, 20));
    addTearDown(draft.dispose);
    final layer = InkLayer(
      1,
      const Size(60, 20),
      [band(1, 2), band(2, 15)],
      draft,
      {},
      draft,
    );
    layer.paint(Canvas(recorder), const Size(120, 40));
    final picture = recorder.endRecording();
    final image = await picture.toImage(120, 40);
    final bytes = (await image.toByteData())!;
    image.dispose();
    picture.dispose();
    int alpha(int x, int y) => bytes.getUint8((y * 120 + x) * 4 + 3);
    expect(alpha(10, 10), inInclusiveRange(101, 103));
    expect(alpha(50, 10), alpha(10, 10));
    expect(alpha(90, 10), alpha(10, 10));
    expect(alpha(105, 10), 0);
  });

  test(
    'duplicate edits, undo, redo, erase and preference serialization on disk',
    () async {
      final root = await Directory.systemTemp.createTemp('ashfold-edit-');
      final db = LibraryDb(root);
      const paper = Paper('id', 'Paper', 3, Bookmark(1, .5, 0, 1));
      await db.insertPaper(paper.id, paper.title, paper.pages);
      final tab = ReadingTab(
        db,
        paper,
        [],
        () => fail('unexpected write failure'),
      );
      addTearDown(() async {
        tab.dispose();
        await db.close();
        await root.delete(recursive: true);
      });
      final a = band(1, 2);
      await Future.wait([
        tab.edit(Edit(added: [a])),
        tab.edit(Edit(added: [band(2, 2)])),
      ]);
      expect((await db.marks(paper.id)).single.id, 1);
      final updated = a.comment('saved');
      await tab.edit(Edit(removed: [a], added: [updated]));
      await tab.edit(Edit(removed: [updated]));
      expect(await db.marks(paper.id), isEmpty);
      await tab.undo();
      expect((await db.marks(paper.id)).single.note, 'saved');
      await tab.undo();
      expect(tab.marks.single.note, '');
      await tab.redo();
      expect(tab.marks.single.note, 'saved');
      await tab.edit(Edit(added: [band(3, 14)]));
      expect(tab.canRedo, isFalse);
      final tools = Tools({})
        ..pins = [Tool.erase, Tool.focus]
        ..left = true
        ..opacity = .4;
      await db.set('tools', tools);
      final saved = Tools((await db.settings())['tools']);
      expect(saved.toJson(), tools.toJson());
      final intWidths = Tools({'inkWidth': 2, 'freeWidth': 16, 'opacity': 1});
      expect(intWidths.ink, 2.0);
      expect(intWidths.free, 16.0);
      expect(await Translator.load(db), isNull);
    },
  );
}
