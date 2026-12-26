import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';

void main(List<String> args) {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'PDFium binaries',
    ], await rootBundle.loadString('assets/pdfium-notices.txt'));
  });
  runApp(
    ProviderScope(child: AshfoldApp(files: Platform.isLinux ? args : const [])),
  );
}
