import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../storage/library_db.dart';
import '../annotation/mark.dart';
import 'page_space.dart';

/// Durable reading state outlives the viewer and its page images.
class ReadingTab extends ChangeNotifier {
  ReadingTab(this.db, this.paper, this.marks, this.writeFailed)
    : position = paper.position;
  final LibraryDb db;
  Paper paper;
  final List<Mark> marks;
  final VoidCallback writeFailed;
  Bookmark position;
  final history = <Bookmark>[];
  List<PdfOutlineNode>? outline;
  bool outlineFailed = false;
  PdfViewerController? viewer;
  Timer? _timer;
  bool _closed = false;
  bool get ready => viewer?.isReady == true;

  void attach(PdfDocument doc, PdfViewerController c) async {
    viewer = c;
    _restore(position);
    c.addListener(pageChanged);
    notifyListeners();
    if (outline != null) return;
    try {
      final nodes = await doc.loadOutline();
      if (viewer != c || _closed) return;
      outline = nodes;
      outlineFailed = false;
    } catch (_) {
      if (viewer != c || _closed) return;
      outlineFailed = true;
    }
    notifyListeners();
  }

  void detach(PdfViewerController c) {
    if (viewer != c) return;
    c.removeListener(pageChanged);
    viewer = null;
    flush();
  }

  void pageChanged() {
    final c = viewer;
    if (c == null || !c.isReady || c.viewSize.isEmpty) return;
    final page = c.pageNumber ?? position.page;
    final before = position.page;
    position = Bookmark.capture(
      page,
      c.layout.pageLayouts[page - 1],
      c.centerPosition,
      c.currentZoom,
    );
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 280), flush);
    if (before != page) {
      scheduleMicrotask(() {
        if (!_closed) notifyListeners();
      });
    }
  }

  void flush() {
    if (_timer == null) return;
    _timer?.cancel();
    _timer = null;
    db.savePosition(paper.id, position).catchError((Object e) => writeFailed());
  }

  void _restore(Bookmark to) {
    final c = viewer!;
    final rect = c.layout.pageLayouts[to.page - 1];
    c.goTo(
      c.calcMatrixFor(to.center(rect), zoom: to.zoom),
      duration: Duration.zero,
    );
  }

  void jump({int? page, PdfDest? dest, Mark? mark}) {
    if (!ready) return;
    final c = viewer!;
    history.add(position);
    if (history.length > 100) history.removeAt(0);
    if (dest != null) {
      c.goToDest(dest);
    } else if (mark != null) {
      final target = mark.boxes.firstOrNull?.center ?? mark.points.firstOrNull;
      if (target != null) {
        final p = c.pages[mark.page - 1];
        final space = PageSpace(p.size, c.layout.pageLayouts[mark.page - 1]);
        c.goTo(c.calcMatrixFor(space.toView(target)));
      } else {
        c.goToPage(pageNumber: mark.page);
      }
    } else {
      c.goToPage(pageNumber: page!);
    }
    notifyListeners();
  }

  void back() {
    if (!ready || history.isEmpty) return;
    _restore(history.removeLast());
    notifyListeners();
  }

  void fit() {
    if (ready) viewer!.setZoom(viewer!.centerPosition, viewer!.coverScale);
  }

  void rename(String title) {
    paper = Paper(paper.id, title, paper.pages, position);
    if (!_closed) notifyListeners();
  }

  final _undo = <Edit>[], _redo = <Edit>[];
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  Future<void> _pending = Future.value();

  // Serialize fast strokes, erases and undo against the last committed edit.
  Future<void> edit(Edit change) => _enqueue(() => change);
  Future<void> undo() =>
      _enqueue(() => canUndo ? _undo.last.reverse : null, undoing: true);
  Future<void> redo() =>
      _enqueue(() => canRedo ? _redo.last : null, redoing: true);

  Future<void> _enqueue(
    Edit? Function() build, {
    bool undoing = false,
    bool redoing = false,
  }) {
    return _pending = _pending.then((_) async {
      final e = build();
      if (e == null || !marks.toSet().containsAll(e.removed)) return;
      if (e.removed.isEmpty && e.added.length == 1) {
        final a = e.added.single;
        if (a.tool.snaps &&
            marks.any(
              (m) =>
                  m.page == a.page &&
                  m.tool == a.tool &&
                  m.color == a.color &&
                  listEquals(m.boxes, a.boxes),
            )) {
          return;
        }
      }
      try {
        await db.apply(paper.id, e);
      } catch (_) {
        writeFailed();
        return;
      }
      marks.removeWhere(e.removed.contains);
      marks.addAll(e.added);
      marks.sort((a, b) => a.id.compareTo(b.id));
      if (undoing) {
        _redo.add(_undo.removeLast());
      } else {
        if (redoing) {
          _redo.removeLast();
        } else {
          _redo.clear();
        }
        _undo.add(e);
        if (_undo.length > 80) _undo.removeAt(0);
      }
      if (!_closed) notifyListeners();
    });
  }

  @override
  void dispose() {
    _closed = true;
    if (viewer != null) detach(viewer!);
    super.dispose();
  }
}
