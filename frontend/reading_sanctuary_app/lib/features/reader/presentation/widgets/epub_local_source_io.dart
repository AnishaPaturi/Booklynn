import 'dart:io';

import 'package:flutter_epub_viewer/flutter_epub_viewer.dart';

EpubSource? openLocalEpub(String? path) {
  if (path == null || path.isEmpty) return null;
  final file = File(path);
  return file.existsSync() ? EpubSource.fromFile(file) : null;
}
