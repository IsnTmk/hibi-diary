import 'dart:typed_data';

/// Web: not supported (callers fall back to in-memory import).
Future<Uint8List?> streamImportZip(
  String zipPath,
  Future<void> Function(String name, String tmpPath) onImage,
  void Function(String msg, double progress)? onProgress,
) async =>
    null;

Future<void> streamExportZip(
  String outPath,
  List<int> entriesJson,
  Iterable<String> imagePaths,
  void Function(String msg)? onProgress,
) async =>
    throw UnsupportedError('not available on web');
