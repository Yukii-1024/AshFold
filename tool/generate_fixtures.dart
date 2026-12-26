import 'dart:io';

import '../test/fixtures/papers.dart';

void main() {
  Directory('build/fixtures').createSync(recursive: true);
  File('build/fixtures/geometry.pdf').writeAsBytesSync(paper());
  File('build/fixtures/long.pdf')
      .writeAsBytesSync(paper(pages: 180, title: 'Field notes'));
}
