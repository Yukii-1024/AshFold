import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';

const _androidFiles = MethodChannel('org.ashfold.ashfold/files');

/// Selects local PDF files and yields [XFile] handles along with an optional
/// cleanup callback for temporary SAF stream copies created on Android.
Future<({List<XFile> files, Future<void> Function() dispose})> pickPdfFiles([
  List<XFile>? initial,
]) async {
  if (initial != null) {
    return (files: initial, dispose: _noop);
  }
  if (Platform.isAndroid) {
    final paths =
        await _androidFiles.invokeListMethod<String>('pickPdfs') ?? const [];
    final files = paths.map(XFile.new).toList();
    return (
      files: files,
      dispose: () async {
        for (final file in files) {
          try {
            final dir = File(file.path).parent;
            if (await dir.exists()) await dir.delete(recursive: true);
          } catch (_) {}
        }
      },
    );
  }
  final files = await openFiles(
    acceptedTypeGroups: const [
      XTypeGroup(
        label: 'PDF',
        extensions: ['pdf'],
        mimeTypes: ['application/pdf'],
      ),
    ],
  );
  return (files: files, dispose: _noop);
}

Future<void> _noop() async {}
