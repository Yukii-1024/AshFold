import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../common/l10n.dart';
import '../annotation/input.dart';
import '../annotation/mark.dart';
import '../annotation/painting.dart';
import '../annotation/tools.dart';
import '../translation/popup.dart';
import 'page_space.dart';
import 'reading_tab.dart';
import 'text_map.dart';
import 'toolbar.dart';

class ReaderPane extends StatefulWidget {
  const ReaderPane(this.tab, this.tools, this.budget, {super.key});
  final ReadingTab tab;
  final Tools tools;
  final PdfImageCacheBudget budget;

  @override
  State<ReaderPane> createState() => _ReaderPaneState();
}

class _ReaderPaneState extends State<ReaderPane> {
  final viewer = PdfViewerController();
  final draft = ValueNotifier<Mark?>(null);
  final erased = <Mark>{};
  final maps = <int, Future<TextMap>>{};
  late final changes = Listenable.merge([widget.tab, draft]);
  PdfPage? page;
  Tool tool = Tool.read;
  var trace = <Offset>[];
  TextMap? text;
  Passage? popup;
  int generation = 0;
  late int color;
  late double width;

  @override
  void didUpdateWidget(ReaderPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (popup != null && widget.tools.tool != Tool.translate) clear();
  }

  @override
  void dispose() {
    generation++;
    widget.tab.detach(viewer);
    draft.dispose();
    super.dispose();
  }

  Future<TextMap> mapFor(PdfPage page) {
    final key = page.pageNumber;
    if (maps.length >= 4 && !maps.containsKey(key)) {
      maps.remove(maps.keys.first);
    }
    return maps.putIfAbsent(key, () async {
      try {
        return await TextMap.load(await page.ensureLoaded());
      } catch (_) {
        maps.remove(key);
        rethrow;
      }
    });
  }

  PageSpace space(PdfPage p) =>
      PageSpace(p.size, viewer.layout.pageLayouts[p.pageNumber - 1]);

  void clear() {
    generation++;
    page = null;
    text = null;
    erased.clear();
    draft.value = null;
    if (popup != null) setState(() => popup = null);
  }

  void begin(Tool t, Offset at) {
    clear();
    if (!widget.tab.ready) return;
    viewer.stopInteractiveViewerAnimation();
    final hit = viewer.getPdfPageHitTestResult(
      at,
      useDocumentLayoutCoordinates: false,
    );
    if (hit == null) return;
    if (!hit.page.isLoaded) {
      context.message(
        context.tr('页面加载中，请稍后重试', 'Page loading. Try again shortly.'),
      );
      return;
    }
    page = hit.page;
    tool = t;
    trace = [];
    color = t == Tool.translate ? 0x553684ca : widget.tools.color;
    // Smart highlighters & translation pen draw a silky ribbon while moving,
    // then snap cleanly to uniform text bands upon pen lift.
    width = t.usesText ? 11.5 : widget.tools.width;
    if (tool.usesText) {
      final id = generation;
      mapFor(hit.page).then(
        (value) {
          if (mounted && generation == id) text = value;
        },
        onError: (Object e) {
          if (mounted && generation == id) textError();
        },
      );
    }
    move(at);
  }

  void move(Offset at) {
    final p = page;
    if (p == null || !viewer.isReady) return;
    final local = space(p).fromView(viewer.localToDocument(at));
    final pt = Offset(
      local.dx.clamp(0.0, p.width),
      local.dy.clamp(0.0, p.height),
    );
    if (trace.isNotEmpty && (trace.last - pt).distance < .25) return;
    if (tool == Tool.erase) {
      final radius =
          (8 * p.width / (viewer.currentZoom * space(p).viewport.width)).clamp(
            1.0,
            12.0,
          );
      final prev = trace.lastOrNull ?? pt;
      final steps = math.max(1, ((pt - prev).distance / radius).ceil());
      for (var i = 1; i <= steps; i++) {
        final sample = Offset.lerp(prev, pt, i / steps)!;
        for (final mark in widget.tab.marks) {
          if (mark.page == p.pageNumber &&
              !erased.contains(mark) &&
              mark.hit(sample, radius)) {
            erased.add(mark);
          }
        }
      }
    }
    trace.add(pt);
    previewStroke();
  }

  void previewStroke() {
    if (trace.isEmpty || page == null || tool == Tool.erase) {
      if (tool == Tool.erase) draft.value = null;
      return;
    }
    // Render live freehand curve while the stylus is moving for maximum fluidity.
    draft.value = Mark(
      id: DateTime.now().microsecondsSinceEpoch,
      page: page!.pageNumber,
      tool: tool,
      color: color,
      width: width,
      points: List<Offset>.of(trace),
    );
  }

  void textError() {
    clear();
    context.message(
      context.tr('无法读取文本层，请改用自由荧光笔', 'Cannot read text. Try Free highlight.'),
    );
  }

  Future<void> finish(Offset at) async {
    final p = page;
    if (p == null) return;
    move(at);
    final id = generation;
    if (tool.usesText && text == null) {
      try {
        final loaded = await mapFor(p);
        if (!mounted || id != generation) return;
        text = loaded;
      } catch (_) {
        if (mounted && id == generation) textError();
        return;
      }
    }

    if (tool == Tool.translate) {
      final range = text!.select(trace);
      if (range == null) {
        if (text!.isEmpty) {
          context.message(
            context.tr('本页没有可用文字', 'No selectable text layer on this page.'),
          );
        }
        clear();
        return;
      }
      draft.value = Mark(
        id: DateTime.now().microsecondsSinceEpoch,
        page: p.pageNumber,
        tool: tool,
        color: color,
        width: width,
        boxes: range.boxes,
        quote: range.text,
      );
      setState(() => popup = range);
      return;
    }

    if (tool.snaps) {
      final resolved = text!.resolveHighlight(
        trace,
        widget.tab.marks,
        page: p.pageNumber,
        tool: tool,
        color: color,
      );
      if (resolved == null) {
        if (text!.isEmpty) {
          context.message(
            context.tr(
              '本页没有可用文字，请改用自由荧光笔',
              'No text on this page. Use Free highlight.',
            ),
          );
        }
        clear();
        return;
      }
      final mark = Mark(
        id: DateTime.now().microsecondsSinceEpoch,
        page: p.pageNumber,
        tool: tool,
        color: color,
        width: width,
        boxes: resolved.boxes,
        quote: resolved.quote,
        note: resolved.note,
      );
      await widget.tab.edit(Edit(removed: resolved.replaced, added: [mark]));
      if (mounted && generation == id) clear();
      return;
    }

    final edit = tool == Tool.erase
        ? Edit(removed: erased.toList())
        : Edit(added: [draft.value!]);
    if (edit.added.isNotEmpty || edit.removed.isNotEmpty) {
      await widget.tab.edit(edit);
    }
    if (mounted && generation == id) clear();
  }

  Widget translation(Passage selection, PdfPage p) => ListenableBuilder(
    listenable: viewer,
    child: TranslationPopup(
      widget.tab.db,
      selection,
      clear,
      key: ObjectKey(selection),
    ),
    builder: (context, child) {
      if (!viewer.isReady) return const SizedBox.shrink();
      final box = space(p).toViewRect(selection.boxes.last);
      final anchor = viewer.documentToLocal(box.bottomCenter);
      final size = viewer.viewSize;
      final w = math.max(0.0, math.min(310.0, size.width - 16));
      final above = anchor.dy > size.height * .55;
      return Positioned(
        left: (anchor.dx - w / 2).clamp(0.0, math.max(0.0, size.width - w)),
        top: above ? null : math.max(8, anchor.dy + 8),
        bottom: above
            ? math.max(
                8,
                size.height - viewer.documentToLocal(box.topCenter).dy + 8,
              )
            : null,
        width: w,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: math.min(220, size.height * .44),
          ),
          child: child,
        ),
      );
    },
  );

  Widget pageBadge(ReadingTab tab) => Positioned(
    right: 14,
    bottom: 12,
    child: ListenableBuilder(
      listenable: tab,
      builder: (context, _) => Material(
        color: const Color(0xdefafbf9),
        shape: StadiumBorder(
          side: BorderSide(color: Theme.of(context).dividerColor),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: tab.ready ? () => showPageJumpDialog(context, tab) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
            child: Text(
              '${tab.position.page} / ${tab.paper.pages}',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: Color(0xff4a5450),
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final tab = widget.tab;
    return Stack(
      fit: StackFit.expand,
      children: [
        PdfViewer.file(
          tab.db.file(tab.paper.id).path,
          controller: viewer,
          initialPageNumber: tab.position.page,
          params: PdfViewerParams(
            layoutStrategy: const SequentialPagesLayout(
              fitMode: PdfFitMode.fill,
              margin: 6,
              spacing: 10,
            ),
            imageCacheBudget: widget.budget,
            verticalCacheExtent: .65,
            backgroundColor: const Color(0xffebedeb),
            pageDropShadow: null,
            onViewerReady: tab.attach,
            onPageChanged: (_) {
              if (tab.ready) tab.pageChanged();
            },
            linkHandlerParams: PdfLinkHandlerParams(
              onLinkTap: (link) {
                if (link.dest != null) tab.jump(dest: link.dest);
              },
              enableAutoLinkDetection: false,
              linkColor: Colors.transparent,
            ),
            textSelectionParams: PdfTextSelectionParams(
              enabled: widget.tools.tool == Tool.read,
            ),
            errorBannerBuilder: (context, error, stack, ref) => Center(
              child: Text(
                context.tr(
                  '无法打开论文，请检查文件或重新导入',
                  'Cannot open PDF. Check the file or reimport.',
                ),
              ),
            ),
            pageOverlaysBuilder: (context, rect, p) => [
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: InkLayer(
                        p.pageNumber,
                        p.size,
                        tab.marks,
                        draft,
                        erased,
                        changes,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        ToolInput(
          tool: widget.tools.tool,
          start: begin,
          move: move,
          end: finish,
          cancel: clear,
          touch: clear,
        ),
        pageBadge(tab),
        if (popup != null && page != null) translation(popup!, page!),
      ],
    );
  }
}
