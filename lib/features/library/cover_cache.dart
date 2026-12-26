import 'dart:io';
import 'dart:ui' as ui;

import 'package:pdfrx/pdfrx.dart';

import '../../storage/library_db.dart';

/// Lazily renders and caches first-page PNG thumbnails on disk so the
/// bookshelf grid shows real paper covers without reopening PDFs on launch.
class CoverCache {
  CoverCache(this.db);
  final LibraryDb db;

  final _ready = <String, File?>{};
  final _pending = <String, Future<File?>>{};
  Future<void> _serial = Future.value();

  File _coverFile(String id) => File('${db.root.path}/covers/$id.png');

  File? peek(String id) => _ready[id];

  Future<File?> get(String id) {
    if (_ready.containsKey(id)) return Future.value(_ready[id]);
    return _pending.putIfAbsent(id, () {
      final future = _serial.then((_) => _loadOrRender(id));
      _serial = future.then((_) {}, onError: (_) {});
      return future.whenComplete(() => _pending.remove(id));
    });
  }

  Future<File?> _loadOrRender(String id) async {
    final target = _coverFile(id);
    if (await target.exists()) {
      _ready[id] = target;
      return target;
    }
    final pdfFile = db.file(id);
    if (!await pdfFile.exists()) return null;

    PdfDocument? doc;
    ui.Image? image;
    try {
      doc = await PdfDocument.openFile(
        pdfFile.path,
        useProgressiveLoading: true,
      );
      if (doc.pages.isEmpty) return null;
      final page = await doc.pages.first.ensureLoaded();
      const targetWidth = 360.0;
      final targetHeight = targetWidth * (page.height / page.width);
      image = await page.renderForDisplay(
        fullWidth: targetWidth,
        fullHeight: targetHeight,
        backgroundColor: 0xffffffff,
      );
      if (image == null) return null;
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) return null;
      await target.parent.create(recursive: true);
      final tmp = File('${target.path}.tmp');
      await tmp.writeAsBytes(data.buffer.asUint8List(), flush: true);
      await tmp.rename(target.path);
      _ready[id] = target;
      return target;
    } catch (_) {
      return null;
    } finally {
      image?.dispose();
      await doc?.dispose();
    }
  }
}
