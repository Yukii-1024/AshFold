import 'dart:convert';
import 'dart:typed_data';

/// Self-contained, ASCII-only PDF fixtures. No copyrighted paper data.
Uint8List paper({int pages = 6, String title = 'Reading geometry'}) {
  final objects = <String>[
    '<< /Type /Catalog /Pages 2 0 R /Outlines 4 0 R >>',
    '<< /Type /Pages /Count $pages /Kids [${List.generate(pages, (i) => "${7 + i * 2} 0 R").join(" ")}] >>',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
    '<< /Type /Outlines /First 5 0 R /Last 5 0 R /Count 1 >>',
    '<< /Title (Methods) /Parent 4 0 R /Dest [9 0 R /Fit] >>',
    '<< /Type /Annot /Subtype /Link /Rect [50 615 205 645] /Border [0 0 0] /Dest [9 0 R /Fit] >>',
  ];
  for (var i = 0; i < pages; i++) {
    final content = StringBuffer();
    void text(int x, int y, int size, String s) =>
        content.writeln('BT /F1 $size Tf $x $y Td ($s) Tj ET');
    if (i != 3) {
      text(50, 740, 23, '$title  /  ${i + 1}');
      text(50, 704, 11, 'A. Example     Technical validation     Ashfold');
    }
    switch (i) {
      case 0:
        text(
          50,
          665,
          14,
          'First sentence. Optical signals reveal structure. Next sentence.',
        );
        text(50, 625, 16, 'Go to Methods');
        for (var j = 0; j < 18; j++) {
          text(
            50,
            565 - j * 22,
            13,
            'Observations are recorded at regular intervals across the entire sample.',
          );
        }
      case 1:
        // Interleave columns and draw rows out of order.
        text(315, 660, 14, 'Other column must stay out.');
        text(50, 638, 14, 'national research methods.');
        text(50, 660, 14, 'Compare these inter-');
        text(315, 638, 14, 'Parallel observations.');
        for (var j = 0; j < 20; j++) {
          text(315, 580 - j * 20, 12, 'This column reports measurements.');
          text(50, 580 - j * 20, 12, 'Selected values vary with the signal.');
        }
      case 2:
      case 3:
        for (var j = 0; j < 450; j++) {
          content.writeln(
            '0.${j % 9} 0.42 0.56 rg ${50 + j % 50 * 10} ${60 + j ~/ 50 * 66} 7 ${5 + j * 19 % 55} re f',
          );
        }
      case 4:
        // Landscape media box.
        text(52, 350, 21, 'Different page sizes');
      case 5:
        content.writeln(
          'BT /F1 14 Tf 0 1 -1 0 100 120 Tm (Rotated sample) Tj ET',
        );
      default:
        text(50, 665, 14, 'Long document. Independent reading positions.');
    }
    objects.add(
      '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${i == 4 ? "900 550" : "600 800"}] '
      '${i == 5 ? "/Rotate 90" : ""} ${i == 0 ? "/Annots [6 0 R]" : ""} '
      '/Resources << /Font << /F1 3 0 R >> >> /Contents ${8 + 2 * i} 0 R >>',
    );
    objects.add('<< /Length ${content.length} >>\nstream\n${content}endstream');
  }
  final buffer = StringBuffer('%PDF-1.4\n');
  final refs = StringBuffer(
    'xref\n0 ${objects.length + 1}\n0000000000 65535 f \n',
  );
  for (final (i, obj) in objects.indexed) {
    refs.writeln('${buffer.length.toString().padLeft(10, "0")} 00000 n ');
    buffer.writeln('${i + 1} 0 obj\n$obj\nendobj');
  }
  final offset = buffer.length;
  buffer.write(
    '${refs}trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\nstartxref\n$offset\n%%EOF\n',
  );
  return Uint8List.fromList(ascii.encode(buffer.toString()));
}
