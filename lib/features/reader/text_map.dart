import 'dart:math';
import 'dart:ui';

import 'package:flutter/foundation.dart' show compute;
import 'package:pdfrx/pdfrx.dart';

import '../annotation/mark.dart';

class Glyph {
  const Glyph(this.value, this.box);
  final String value;
  final Rect box;
}

class Passage {
  const Passage(this.text, this.sentence, this.boxes);
  final String text;
  final String sentence;
  final List<Rect> boxes;
}

class HighlightResolution {
  const HighlightResolution({
    required this.boxes,
    required this.quote,
    this.replaced = const [],
    this.note = '',
  });
  final List<Rect> boxes;
  final String quote;
  final List<Mark> replaced;
  final String note;
}

class _Word {
  _Word(this.letters) : box = _bounds(letters);
  final List<Glyph> letters;
  final Rect box;
  String get text => letters.map((g) => g.value).join();
}

Rect _bounds(Iterable<Glyph> chars) =>
    chars.map((g) => g.box).reduce((a, b) => a.expandToInclude(b));
final _cjk = RegExp(r'[\u3400-\u9fff\u3040-\u30ff]');
final _end = RegExp(r'[.!?。！？]["”’)]?$');
final _hyphen = RegExp(r'[-‐\u00ad]$');

class _Line {
  _Line(List<Glyph> chars, this.scale)
    : box = _bounds(chars.where((g) => g.value.trim().isNotEmpty)) {
    final printed = chars.where((g) => g.value.trim().isNotEmpty).toList();
    final bottoms = printed.map((g) => g.box.bottom).toList()..sort();
    baseline = bottoms[bottoms.length ~/ 2];
    rawAscent = max(0.0, baseline - box.top);
    rawDescent = max(0.0, box.bottom - baseline);
    bandTop = box.top - scale * .09;
    bandBottom = box.bottom + scale * .09;

    final hasExplicitSpaces = chars.any((g) => g.value.trim().isEmpty);
    final wordBreak = (hasExplicitSpaces ? .54 : .34) * scale;
    var group = <Glyph>[];
    for (final glyph in chars) {
      final space = glyph.value.trim().isEmpty;
      if (group.isNotEmpty &&
          (space ||
              glyph.box.left - group.last.box.right > wordBreak ||
              _cjk.hasMatch(glyph.value) ||
              _cjk.hasMatch(group.last.value))) {
        words.add(_Word(group));
        group = [];
      }
      if (!space) group.add(glyph);
    }
    if (group.isNotEmpty) words.add(_Word(group));
  }

  final double scale;
  final Rect box;
  final words = <_Word>[];
  late final double baseline;
  late final double rawAscent;
  late final double rawDescent;
  late double bandTop;
  late double bandBottom;

  double get bandCenterY => (bandTop + bandBottom) / 2;
  double get bandHeight => bandBottom - bandTop;

  Rect bandFor(double left, double right) =>
      Rect.fromLTRB(left, bandTop, right, bandBottom);

  int nearest(double x) {
    var index = 0;
    var best = double.infinity;
    for (final (i, word) in words.indexed) {
      final d = _dx(word.box, x);
      if (d < best) {
        index = i;
        best = d;
      }
    }
    return index;
  }

  (int, int)? hitWords(double minX, double maxX) {
    if (words.isEmpty) return null;
    if (maxX - minX < 2.2) {
      final idx = nearest((minX + maxX) / 2);
      return (idx, idx);
    }
    int? first, last;
    for (final (i, w) in words.indexed) {
      final overlap = min(w.box.right, maxX) - max(w.box.left, minX);
      final threshold = min(2.2, w.box.width * .18);
      if (overlap >= threshold) {
        first ??= i;
        last = i;
      }
    }
    if (first != null && last != null) return (first, last);
    // Stroke landed inside an inter-word space without touching letters.
    return null;
  }

  bool continues(_Line other) {
    final h = max(scale, other.scale);
    final overlap =
        min(box.right, other.box.right) - max(box.left, other.box.left);
    return other.baseline - baseline > h * .55 &&
        other.bandTop - bandBottom < h * 1.45 &&
        (overlap > min(box.width, other.box.width) * .28 ||
            (box.left - other.box.left).abs() < h * 2.6) &&
        (box.left - other.box.left).abs() < h * 3.8 &&
        min(scale, other.scale) > h * .68;
  }
}

double _dx(Rect r, double x) => max(0, max(r.left - x, x - r.right));

/// Reconstruct visual rows independently of the order of PDF drawing commands,
/// normalizing tight glyph boxes into uniform baseline-aligned highlight bands.
class TextMap {
  TextMap.fromGlyphs(Iterable<Glyph> glyphs) {
    final sorted =
        glyphs
            .where(
              (g) =>
                  g.box.isFinite &&
                  !g.box.isEmpty &&
                  g.value != '\u0000' &&
                  g.value != '\uFFFD',
            )
            .toList()
          ..sort((a, b) {
            final dy = a.box.center.dy.compareTo(b.box.center.dy);
            return dy != 0 ? dy : b.box.height.compareTo(a.box.height);
          });

    final rows = <List<Glyph>>[];
    final spans = <Rect>[];
    final tallest = <double>[];
    for (final glyph in sorted) {
      final r = glyph.box;
      int? found;
      for (var i = rows.length - 1; i >= 0; i--) {
        final a = spans[i];
        final refH = max(tallest[i], r.height);
        if (r.top - a.bottom > refH * 1.8) break;
        final overlap = min(a.bottom, r.bottom) - max(a.top, r.top);
        final closeCenter = (r.center.dy - a.center.dy).abs() <= refH * .58;
        if (overlap >= min(a.height, r.height) * .22 || closeCenter) {
          found = i;
          break;
        }
      }
      if (found == null) {
        rows.add([glyph]);
        spans.add(r);
        tallest.add(r.height);
      } else {
        rows[found].add(glyph);
        if (r.height > tallest[found]) tallest[found] = r.height;
        if (r.height >= tallest[found] * .52 &&
            max(spans[found].bottom, r.bottom) - min(spans[found].top, r.top) <=
                tallest[found] * 1.48) {
          spans[found] = spans[found].expandToInclude(r);
        }
      }
    }

    // Estimate each row's cap/ascender scale (85th percentile of glyph heights)
    // so lowercase x-height (~0.45em) never masquerades as line height.
    final rawScales = <double>[];
    final validRows = <List<Glyph>>[];
    for (final row in rows) {
      row.sort((a, b) => a.box.left.compareTo(b.box.left));
      final heights =
          row
              .where((g) => g.value.trim().isNotEmpty)
              .map((g) => g.box.height)
              .toList()
            ..sort();
      if (heights.isEmpty) continue;
      validRows.add(row);
      rawScales.add(heights[(heights.length * 85) ~/ 100]);
    }
    if (validRows.isEmpty) return;

    final sortedScales = [...rawScales]..sort();
    final bodyScale = sortedScales[sortedScales.length ~/ 2];

    for (var idx = 0; idx < validRows.length; idx++) {
      final row = validRows[idx];
      var h = rawScales[idx];
      if (h >= bodyScale * .52 && h < bodyScale) {
        h = bodyScale;
      }
      final printed = row.where((g) => g.value.trim().isNotEmpty).toList();
      final spaces = <double>[];
      for (var i = 1; i < printed.length; i++) {
        final gap = printed[i].box.left - printed[i - 1].box.right;
        if (gap > h * .35) spaces.add(gap);
      }
      final widest = spaces.length > 1 ? spaces.reduce(max) : double.infinity;
      var run = <Glyph>[];
      Glyph? space;
      for (final g in row) {
        if (g.value.trim().isEmpty) {
          space = g;
          continue;
        }
        if (run.isNotEmpty) {
          final gap = g.box.left - run.last.box.right;
          // Split across genuine multi-column gutters while keeping stretched
          // inter-word spaces of justified single-column paragraphs intact.
          final columnBreak =
              gap > 2.15 * h ||
              (gap > 1.35 * h && gap == widest && spaces.length <= 4);
          if (columnBreak) {
            _lines.add(_Line(run, h));
            run = [];
          } else if (space != null) {
            run.add(space);
          }
        }
        space = null;
        run.add(g);
      }
      if (run.isNotEmpty) _lines.add(_Line(run, h));
    }
    _lines.sort((a, b) => a.baseline.compareTo(b.baseline));
    _normalizeBands();
  }

  void _normalizeBands() {
    for (final line in _lines) {
      final peers = _lines
          .where((p) => (p.scale - line.scale).abs() <= line.scale * .22)
          .toList();
      final ascents = peers.map((p) => p.rawAscent).toList()..sort();
      final descents =
          peers
              .map((p) => p.rawDescent)
              .where((d) => d > line.scale * .10)
              .toList()
            ..sort();
      final stdAscent = max(line.scale * .92, ascents[ascents.length ~/ 2]);
      final stdDescent = descents.isNotEmpty
          ? max(stdAscent * .24, descents[descents.length ~/ 2])
          : stdAscent * .24;
      final ascent = max(stdAscent, min(line.rawAscent, stdAscent * 1.12));
      final descent = max(stdDescent, min(line.rawDescent, stdDescent * 1.18));
      final pad = stdAscent * .08;
      line.bandTop = line.baseline - ascent - pad;
      line.bandBottom = line.baseline + descent + pad;
    }
  }

  final _lines = <_Line>[];
  bool get isEmpty => _lines.isEmpty;

  static Future<TextMap> load(PdfPage page) async {
    final raw = await page.loadText();
    if (raw == null) return TextMap.fromGlyphs([]);
    final chars = <Glyph>[];
    var index = 0;
    for (final rune in raw.fullText.runes) {
      if (index >= raw.charRects.length) break;
      var r = raw.charRects[index].toRect(page: page);
      final wide = rune > 0xffff && raw.charRects.length == raw.fullText.length;
      if (wide && index + 1 < raw.charRects.length) {
        final pair = raw.charRects[index + 1].toRect(page: page);
        if (pair.isFinite && !pair.isEmpty) r = r.expandToInclude(pair);
      }
      // PDFium may report a discretionary line-end hyphen as STX.
      if (rune == 2 || rune >= 32) {
        chars.add(Glyph(rune == 2 ? '‐' : String.fromCharCode(rune), r));
      }
      index += wide ? 2 : 1;
    }
    // Send only Dart values. PdfPage itself owns native resources.
    if (chars.length > 1000) return compute(TextMap.fromGlyphs, chars);
    return TextMap.fromGlyphs(chars);
  }

  _Line? _hit(Offset p, Iterable<_Line> candidates) {
    _Line? result;
    var best = double.infinity;
    for (final l in candidates) {
      final h = max(l.scale, l.bandHeight * .78);
      final y = (p.dy - l.bandCenterY).abs() / h;
      final x = _dx(l.box, p.dx) / h;
      if (y > .88 || x > .90 || y + x >= best) continue;
      result = l;
      best = y + x;
    }
    return result;
  }

  Glyph? character(Offset p) {
    final line = _hit(p, _lines);
    if (line == null) return null;
    return line.words[line.nearest(p.dx)].letters.reduce(
      (a, b) => _dx(a.box, p.dx) <= _dx(b.box, p.dx) ? a : b,
    );
  }

  String? word(Offset p) => select([p])?.text;

  List<_Line> _column(_Line anchor) {
    final result = [anchor];
    final index = _lines.indexOf(anchor);
    for (final dir in [-1, 1]) {
      var prev = anchor;
      for (var i = index + dir; i >= 0 && i < _lines.length; i += dir) {
        final next = _lines[i];
        if ((next.baseline - prev.baseline).abs() > prev.scale * 3.4) {
          break;
        }
        if (!(dir < 0 ? next.continues(prev) : prev.continues(next))) continue;
        if (dir < 0) {
          result.insert(0, next);
        } else {
          result.add(next);
        }
        prev = next;
      }
    }
    return result;
  }

  static List<Offset> _densify(List<Offset> trace) {
    if (trace.length < 2) return trace;
    final samples = <Offset>[trace.first];
    for (var i = 1; i < trace.length; i++) {
      final a = trace[i - 1], b = trace[i];
      final dist = (b - a).distance;
      final steps = min(240, max(1, (dist / 3.0).ceil()));
      for (var s = 1; s <= steps; s++) {
        samples.add(Offset.lerp(a, b, s / steps)!);
      }
    }
    return samples;
  }

  Passage? select(List<Offset> trace) {
    if (trace.isEmpty) return null;
    final samples = _densify(trace);
    _Line? first;
    var origin = samples.first;
    for (final p in samples) {
      first = _hit(p, _lines);
      if (first != null) {
        origin = p;
        break;
      }
    }
    if (first == null) return null;
    final column = _column(first);

    // Record horizontal stroke coverage on each touched line in the column.
    final minXs = <int, double>{};
    final maxXs = <int, double>{};
    final firstIdx = column.indexOf(first);
    var lastIdx = firstIdx;
    var exitX = origin.dx;

    for (final p in samples) {
      final singleLineOvershoot =
          (p.dy - first.bandCenterY).abs() < first.bandHeight * .65;
      final row = _hit(p, column) ?? (singleLineOvershoot ? first : null);
      if (row == null) continue;
      final idx = column.indexOf(row);
      minXs[idx] = min(minXs[idx] ?? p.dx, p.dx);
      maxXs[idx] = max(maxXs[idx] ?? p.dx, p.dx);
      lastIdx = idx;
      exitX = p.dx;
    }

    var a = firstIdx, b = lastIdx;
    int start, finish;
    if (a == b) {
      final line = column[a];
      final sMin = minXs[a] ?? origin.dx;
      final sMax = maxXs[a] ?? exitX;
      final hit = line.hitWords(sMin, sMax);
      if (hit != null) {
        (start, finish) = hit;
      } else {
        final idx = line.nearest((sMin + sMax) / 2);
        start = idx;
        finish = idx;
      }
    } else {
      var entryX = origin.dx;
      var endX = exitX;
      if (a > b) {
        (a, b) = (b, a);
        (entryX, endX) = (endX, entryX);
      }
      final topLine = column[a];
      final bottomLine = column[b];
      final topHit = minXs.containsKey(a)
          ? topLine.hitWords(minXs[a]!, maxXs[a]!)
          : null;
      final bottomHit = minXs.containsKey(b)
          ? bottomLine.hitWords(minXs[b]!, maxXs[b]!)
          : null;
      // Support both zig-zag line scrubbing and diagonal range strokes.
      start = topHit?.$1 ?? topLine.nearest(entryX);
      finish = bottomHit?.$2 ?? bottomLine.nearest(endX);
    }

    if (start == 0 &&
        a > 0 &&
        _hyphen.hasMatch(column[a - 1].words.last.text)) {
      a--;
      start = column[a].words.length - 1;
    }
    if (finish == column[b].words.length - 1 &&
        b + 1 < column.length &&
        _hyphen.hasMatch(column[b].words.last.text)) {
      b++;
      finish = 0;
    }

    final boxes = <Rect>[];
    for (var i = a; i <= b; i++) {
      final line = column[i];
      final left = line.words[i == a ? start : 0].box.left;
      final right =
          line.words[i == b ? finish : line.words.length - 1].box.right;
      boxes.add(line.bandFor(left, right));
    }

    final words = column.expand((l) => l.words).toList();
    final lo = words.indexOf(column[a].words[start]);
    final hi = words.indexOf(column[b].words[finish]);
    var from = lo, to = hi;
    while (from > 0 && !_end.hasMatch(words[from - 1].text)) {
      from--;
    }
    while (to + 1 < words.length && !_end.hasMatch(words[to].text)) {
      to++;
    }

    final target = _cleanQuote(_joinWords(column, words, lo, hi));
    if (target.isEmpty) return null;
    return Passage(target, _joinWords(column, words, from, to), boxes);
  }

  /// Resolves a smart-highlighter stroke and merges any existing same-tool,
  /// same-color marks on the same line that the stroke directly touches or
  /// bridges across an inter-word gap.
  HighlightResolution? resolveHighlight(
    List<Offset> trace,
    Iterable<Mark> existing, {
    required int page,
    required Tool tool,
    required int color,
  }) {
    if (trace.isEmpty) return null;
    final samples = _densify(trace);
    final base = select(trace);

    // Check single-line bridge/touch merges against compatible existing marks.
    _Line? first;
    for (final p in samples) {
      first = _hit(p, _lines);
      if (first != null) break;
    }
    if (first == null) return null;

    final column = _column(first);
    final touchedLines = <_Line, (double, double)>{};
    for (final p in samples) {
      final singleLineOvershoot =
          (p.dy - first.bandCenterY).abs() < first.bandHeight * .65;
      final row = _hit(p, column) ?? (singleLineOvershoot ? first : null);
      if (row == null) continue;
      final prev = touchedLines[row];
      touchedLines[row] = prev == null
          ? (p.dx, p.dx)
          : (min(prev.$1, p.dx), max(prev.$2, p.dx));
    }

    final candidates = existing
        .where(
          (m) =>
              m.page == page &&
              m.tool == tool &&
              m.color == color &&
              m.boxes.isNotEmpty,
        )
        .toList();

    // Only keep adjacent words separate unless the user's stroke explicitly
    // touches an existing mark or draws a connector inside the whitespace gap
    // between two adjacent highlighted words on the same line.
    final replaced = <Mark>{};
    final extraBoxesByLine = <_Line, List<Rect>>{};

    for (final entry in touchedLines.entries) {
      final line = entry.key;
      final (sMin, sMax) = entry.value;
      final sameLineEntries = <({Mark mark, Rect rect})>[];
      for (final m in candidates) {
        for (final r in m.boxes) {
          if ((r.center.dy - line.bandCenterY).abs() < line.bandHeight * .45) {
            sameLineEntries.add((mark: m, rect: r));
          }
        }
      }
      if (sameLineEntries.isEmpty) continue;

      final connected = <({Mark mark, Rect rect})>{};
      for (final item in sameLineEntries) {
        final r = item.rect;
        if (sMax >= r.left - .5 && sMin <= r.right + .5) {
          connected.add(item);
        }
      }

      // Pure whitespace bridge between two immediately adjacent word highlights:
      // e.g. "user" and "space" are both highlighted and the user draws a tiny
      // connector in the blank space between them.
      if (connected.length < 2) {
        ({Mark mark, Rect rect})? leftNeighbor;
        ({Mark mark, Rect rect})? rightNeighbor;
        for (final item in sameLineEntries) {
          final r = item.rect;
          if (r.right <= sMax + 1.0 &&
              (leftNeighbor == null || r.right > leftNeighbor.rect.right)) {
            leftNeighbor = item;
          }
          if (r.left >= sMin - 1.0 &&
              (rightNeighbor == null || r.left < rightNeighbor.rect.left)) {
            rightNeighbor = item;
          }
        }
        if (leftNeighbor != null &&
            rightNeighbor != null &&
            leftNeighbor.rect.right < rightNeighbor.rect.left) {
          final gapLeft = leftNeighbor.rect.right;
          final gapRight = rightNeighbor.rect.left;
          final hasUnmarkedWordInGap = line.words.any(
            (w) => w.box.left >= gapLeft - .5 && w.box.right <= gapRight + .5,
          );
          final gapTol = line.scale * .85;
          if (!hasUnmarkedWordInGap &&
              sMin <= gapLeft + gapTol &&
              sMax >= gapRight - gapTol) {
            connected.add(leftNeighbor);
            connected.add(rightNeighbor);
          }
        }
      }

      if (connected.isNotEmpty) {
        for (final item in connected) {
          replaced.add(item.mark);
          extraBoxesByLine.putIfAbsent(line, () => []).add(item.rect);
        }
      }
    }

    if (replaced.isEmpty) {
      if (base == null) return null;
      return HighlightResolution(boxes: base.boxes, quote: base.text);
    }

    // Merge boxes line-by-line while preserving any untouched lines of multi-line marks.
    final preservedBoxes = <Rect>[];
    for (final m in replaced) {
      for (final r in m.boxes) {
        final matchedLine = touchedLines.keys
            .where(
              (l) => (r.center.dy - l.bandCenterY).abs() < l.bandHeight * .45,
            )
            .firstOrNull;
        if (matchedLine == null ||
            !(extraBoxesByLine[matchedLine]?.contains(r) ?? false)) {
          preservedBoxes.add(r);
        }
      }
    }

    final mergedLineBoxes = <Rect>[];
    final baseBoxes = base?.boxes ?? const <Rect>[];
    for (final line in column) {
      final pieces = <Rect>[
        for (final r in baseBoxes)
          if ((r.center.dy - line.bandCenterY).abs() < line.bandHeight * .45) r,
        ...?extraBoxesByLine[line],
      ];
      if (pieces.isEmpty) continue;
      // Only snap words covered by the union of connected pieces on this line.
      final unionLeft = pieces.map((r) => r.left).reduce(min);
      final unionRight = pieces.map((r) => r.right).reduce(max);
      final wordHit = line.hitWords(unionLeft, unionRight);
      final left = wordHit != null
          ? line.words[wordHit.$1].box.left
          : unionLeft;
      final right = wordHit != null
          ? line.words[wordHit.$2].box.right
          : unionRight;
      mergedLineBoxes.add(line.bandFor(left, right));
    }

    final allBoxes = [...preservedBoxes, ...mergedLineBoxes]
      ..sort((a, b) {
        final dy = a.top.compareTo(b.top);
        return dy != 0 ? dy : a.left.compareTo(b.left);
      });
    if (allBoxes.isEmpty) return null;

    final notes = replaced
        .map((m) => m.note.trim())
        .where((n) => n.isNotEmpty)
        .toSet()
        .join('\n');
    final quote = _quoteForBoxes(allBoxes);
    return HighlightResolution(
      boxes: allBoxes,
      quote: quote.isNotEmpty ? quote : (base?.text ?? ''),
      replaced: replaced.toList(),
      note: notes,
    );
  }

  String _quoteForBoxes(List<Rect> boxes) {
    final segments = <(_Line, List<_Word>)>[];
    for (final r in boxes) {
      final line = _lines
          .where(
            (l) => (r.center.dy - l.bandCenterY).abs() < l.bandHeight * .48,
          )
          .firstOrNull;
      if (line == null) continue;
      final hit = line.words
          .where(
            (w) =>
                min(w.box.right, r.right) - max(w.box.left, r.left) >=
                min(2.0, w.box.width * .25),
          )
          .toList();
      if (hit.isNotEmpty) segments.add((line, hit));
    }
    if (segments.isEmpty) return '';
    var out = '';
    _Word? prevWord;
    _Line? prevLine;
    for (final (line, ws) in segments) {
      for (final w in ws) {
        if (out.isEmpty) {
          out = w.text;
        } else if (prevWord != null &&
            prevLine != null &&
            prevLine != line &&
            _hyphen.hasMatch(out) &&
            line.words.first == w) {
          out = out.substring(0, out.length - 1) + w.text;
        } else {
          final noSpace =
              _cjk.hasMatch(w.text) ||
              (prevWord != null && _cjk.hasMatch(prevWord.text));
          out += '${noSpace ? '' : ' '}${w.text}';
        }
        prevWord = w;
        prevLine = line;
      }
    }
    return _cleanQuote(out);
  }

  static String _joinWords(
    List<_Line> column,
    List<_Word> words,
    int from,
    int to,
  ) {
    var s = words[from].text;
    for (var k = from + 1; k <= to; k++) {
      final w = words[k].text;
      if (_hyphen.hasMatch(s) && column.any((l) => l.words.first == words[k])) {
        s = s.substring(0, s.length - 1) + w;
      } else {
        s +=
            (_cjk.hasMatch(w) || _cjk.hasMatch(words[k - 1].text) ? '' : ' ') +
            w;
      }
    }
    return s;
  }

  static String _cleanQuote(String raw) =>
      raw.replaceAll(RegExp(r'''^[“"‘(\[]+|[.,:;?!"”’)\]]+$'''), '');
}
