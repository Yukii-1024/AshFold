import 'package:flutter/widgets.dart';

import 'mark.dart';

class InkLayer extends CustomPainter {
  InkLayer(
    this.page,
    this.points,
    this.marks,
    this.preview,
    this.erased,
    Listenable changes,
  ) : super(repaint: changes);

  final int page;
  final Size points;
  final List<Mark> marks;
  final ValueNotifier<Mark?> preview;
  final Set<Mark> erased;

  static Path _smoothStrokePath(List<Offset> pts) {
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    if (pts.length == 2) {
      path.lineTo(pts.last.dx, pts.last.dy);
      return path;
    }
    for (var i = 1; i < pts.length - 1; i++) {
      final p = pts[i];
      final next = pts[i + 1];
      path.quadraticBezierTo(
        p.dx,
        p.dy,
        (p.dx + next.dx) / 2,
        (p.dy + next.dy) / 2,
      );
    }
    path.lineTo(pts.last.dx, pts.last.dy);
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / points.width, size.height / points.height);
    // A non-zero winding fill composites overlapping rounded bands of one
    // highlighter color once, avoiding unsightly darkening on re-highlights.
    final bands = <int, Path>{};
    final strokes = <Mark>[];
    const radius = Radius.circular(1.8);
    void collect(Mark m) {
      if (m.page != page || erased.contains(m)) return;
      if (m.boxes.isNotEmpty) {
        final path = bands.putIfAbsent(m.color, Path.new);
        for (final r in m.boxes) {
          path.addRRect(RRect.fromRectAndRadius(r, radius));
        }
      } else if (m.points.isNotEmpty) {
        strokes.add(m);
      }
    }

    marks.forEach(collect);
    final draft = preview.value;
    if (draft != null) collect(draft);
    for (final entry in bands.entries) {
      canvas.drawPath(entry.value, Paint()..color = Color(entry.key));
    }
    for (final m in strokes) {
      final paint = Paint()
        ..color = Color(m.color)
        ..strokeWidth = m.width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      if (m.points.length == 1) {
        canvas.drawCircle(m.points.first, m.width / 2, paint);
      } else {
        canvas.drawPath(
          _smoothStrokePath(m.points),
          paint..style = PaintingStyle.stroke,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(InkLayer oldDelegate) => true;
}
