import 'dart:ui';
import 'dart:math' as math;

enum Tool {
  read,
  ink,
  focus,
  question,
  free,
  translate,
  erase;

  bool get snaps => this == focus || this == question;
  bool get usesText => snaps || this == translate;
  bool get draws => snaps || this == free || this == ink;
}

class Mark {
  Mark({
    required this.id,
    required this.page,
    required this.tool,
    required this.color,
    required this.width,
    this.points = const [],
    this.boxes = const [],
    this.quote = '',
    this.note = '',
  });
  final int id, page, color;
  final Tool tool;
  final double width;
  final List<Offset> points;
  final List<Rect> boxes;
  final String quote, note;

  Mark comment(String value) => Mark(
    id: id,
    page: page,
    tool: tool,
    color: color,
    width: width,
    points: points,
    boxes: boxes,
    quote: quote,
    note: value,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'page': page,
    'tool': tool.name,
    'color': color,
    'width': width,
    'points': [
      for (final p in points) [p.dx, p.dy],
    ],
    'boxes': [
      for (final r in boxes) [r.left, r.top, r.right, r.bottom],
    ],
    'quote': quote,
    'note': note,
  };
  factory Mark.read(Map<String, dynamic> m) => Mark(
    id: m['id'],
    page: m['page'],
    tool: Tool.values.byName(m['tool']),
    color: m['color'],
    width: m['width'].toDouble(),
    points: [
      for (final p in m['points']) Offset(p[0].toDouble(), p[1].toDouble()),
    ],
    boxes: [
      for (final r in m['boxes'])
        Rect.fromLTRB(
          r[0].toDouble(),
          r[1].toDouble(),
          r[2].toDouble(),
          r[3].toDouble(),
        ),
    ],
    quote: m['quote'],
    note: m['note'],
  );

  bool hit(Offset p, double radius) {
    if (boxes.any((r) => r.inflate(radius).contains(p))) return true;
    final limit = radius + width / 2;
    for (var i = 0; i < points.length; i++) {
      final a = points[math.max(0, i - 1)], d = points[i] - a;
      final rel = p - a;
      final t = d.distanceSquared == 0
          ? 0.0
          : ((rel.dx * d.dx + rel.dy * d.dy) / d.distanceSquared).clamp(
              0.0,
              1.0,
            );
      if ((rel - d * t).distanceSquared <= limit * limit) return true;
    }
    return false;
  }
}

class Edit {
  const Edit({this.removed = const [], this.added = const []});
  final List<Mark> removed, added;
  Edit get reverse => Edit(removed: added, added: removed);
}
