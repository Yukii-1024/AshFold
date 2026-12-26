import 'dart:ui';

/// Top-left origin in points on the displayed PDF page, after /Rotate.
/// The viewport may be offset by scrolling, split panes, or a crop.
class PageSpace {
  const PageSpace(this.points, this.viewport);
  final Size points;
  final Rect viewport;

  Offset fromView(Offset p) => Offset(
    (p.dx - viewport.left) * points.width / viewport.width,
    (p.dy - viewport.top) * points.height / viewport.height,
  );

  Offset toView(Offset p) => Offset(
    viewport.left + p.dx * viewport.width / points.width,
    viewport.top + p.dy * viewport.height / points.height,
  );

  Rect toViewRect(Rect r) =>
      Rect.fromPoints(toView(r.topLeft), toView(r.bottomRight));
}

/// Page-relative center and zoom relative to fit width.
class Bookmark {
  const Bookmark(this.page, this.x, this.y, this.zoom);
  final int page;
  final double x, y, zoom;
  factory Bookmark.capture(int page, Rect layout, Offset center, double zoom) {
    final at = PageSpace(const Size(1, 1), layout).fromView(center);
    return Bookmark(page, at.dx, at.dy, zoom);
  }
  Offset center(Rect layout) =>
      PageSpace(const Size(1, 1), layout).toView(Offset(x, y));
  List<num> toJson() => [page, x, y, zoom];
  factory Bookmark.read(List raw) =>
      Bookmark(raw[0], raw[1].toDouble(), raw[2].toDouble(), raw[3].toDouble());
}
