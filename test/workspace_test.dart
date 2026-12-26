import 'dart:io';

import 'package:ashfold/app/workspace.dart';
import 'package:ashfold/features/library/import.dart';
import 'package:ashfold/features/reader/page_space.dart';
import 'package:ashfold/features/reader/pane.dart';
import 'package:ashfold/storage/library_db.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import 'fixtures/papers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late File pdfA, pdfB;

  setUpAll(() async {
    root = await Directory.systemTemp.createTemp('ashfold-ws-');
    Pdfrx.cacheDirectoryPath = root.path;
    await pdfrxFlutterInitialize();
    pdfA = await File('${root.path}/Alpha.pdf')
        .writeAsBytes(paper(pages: 6, title: 'Alpha paper'));
    pdfB = await File('${root.path}/Beta.pdf')
        .writeAsBytes(paper(pages: 10, title: 'Beta paper'));
  });

  tearDownAll(() => root.delete(recursive: true));

  testWidgets(
    'bookshelf cover grid, streamlined reader bar, pen style popover, unified drawer and split view',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      late LibraryDb db;
      late List<Paper> papers;
      late Map<String, dynamic> settings;
      await tester.runAsync(() async {
        final dir = await root.createTemp('library-');
        db = LibraryDb(dir);
        await importPdf(db, XFile(pdfA.path));
        final importedB = (await importPdf(db, XFile(pdfB.path))).paper;
        await db.savePosition(importedB.id, const Bookmark(4, .5, .25, 1.0));
        papers = await db.recent();
        settings = await db.settings();
      });

      Future<void> settleIo() async {
        for (var i = 0; i < 8; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await tester.pump(const Duration(milliseconds: 40));
        }
      }

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          supportedLocales: const [Locale('en'), Locale('zh')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Workspace(
            db: db,
            settings: settings,
            papers: papers,
            files: const [],
            setLanguage: (_) {},
          ),
        ),
      );
      await settleIo();

      // Bookshelf menu contains About (no Quick tools or top-level Licenses).
      await tester.tap(find.byTooltip('更多'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('关于'), findsOneWidget);
      expect(find.text('快捷工具'), findsNothing);
      expect(find.text('开源许可'), findsNothing);
      await tester.tap(find.text('关于'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('查看开源许可'), findsOneWidget);
      await tester.tap(find.text('关闭'));
      await tester.pump(const Duration(milliseconds: 250));

      // Open Alpha from bookshelf grid, verify streamlined reader bar.
      expect(find.text('Alpha'), findsWidgets);
      expect(find.text('4 / 10'), findsOneWidget);
      await tester.tap(find.text('Alpha').first);
      await settleIo();
      expect(find.byType(ReaderPane), findsOneWidget);
      expect(find.byTooltip('导入 PDF'), findsNothing);
      expect(find.byTooltip('适应宽度'), findsNothing);
      expect(find.byTooltip('颜色和样式'), findsNothing);

      // Tap highlighter once to select, tap again while selected to open style popover.
      await tester.tap(find.byTooltip('智能荧光笔').first);
      await tester.pump();
      await tester.tap(find.byTooltip('智能荧光笔 (再点调色)').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('浓度'), findsOneWidget);
      // Dismiss popover by tapping outside.
      await tester.tapAt(const Offset(10, 10));
      await tester.pump(const Duration(milliseconds: 200));

      // Open unified Outline & Notes drawer and switch segments in-place.
      await tester.tap(find.byTooltip('目录与批注'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('目录'), findsOneWidget);
      expect(find.text('批注'), findsOneWidget);
      await tester.tap(find.text('批注'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('暂无批注'), findsOneWidget);
      await tester.tap(find.byTooltip('收起面板'));
      await tester.pump(const Duration(milliseconds: 200));

      // Return to bookshelf and open Beta, then enter split view.
      await tester.tap(find.byTooltip('返回书架'));
      await settleIo();
      await tester.tap(find.text('Beta').first);
      await settleIo();
      expect(find.byType(ReaderPane), findsOneWidget);

      await tester.tap(find.text('Alpha'), buttons: kSecondaryMouseButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('分屏阅读'));
      await settleIo();
      expect(find.byType(ReaderPane), findsNWidgets(2));

      final divider = find.byIcon(Icons.drag_indicator);
      expect(divider, findsOneWidget);
      await tester.drag(divider, const Offset(120, 0));
      await tester.pump();
      await tester.tap(divider, buttons: kSecondaryMouseButton);
      await settleIo();
      expect(find.byType(ReaderPane), findsOneWidget);

      final closeButtons = find.byTooltip('关闭标签');
      expect(closeButtons, findsNWidgets(2));
      await tester.tap(closeButtons.last);
      await settleIo();
      await tester.tap(find.byTooltip('返回书架'));
      await settleIo();
      expect(find.text('4 / 10'), findsOneWidget);

      // Long-press a bookshelf card to rename it (and verify open tab updates too).
      await tester.longPress(find.text('Alpha').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('重命名论文'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'Beta');
      await tester.tap(find.text('保存'));
      await tester.pump();
      expect(find.text('已存在同名论文'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'eBPF Verification');
      await tester.tap(find.text('保存'));
      await settleIo();
      expect(find.text('eBPF Verification'), findsWidgets);
      final persisted = await tester.runAsync(() => db.recent());
      expect(persisted!.map((p) => p.title), contains('eBPF Verification'));

      await tester.pumpWidget(const SizedBox.shrink());
      await settleIo();
      await tester.runAsync(() => db.close());
    },
  );
}
