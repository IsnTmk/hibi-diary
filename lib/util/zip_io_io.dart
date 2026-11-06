import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:path_provider/path_provider.dart';

/// Streams a zip from disk: each image entry is decompressed straight to a temp
/// file (never the whole zip in memory). Returns the entries.json bytes.
Future<Uint8List?> streamImportZip(
  String zipPath,
  Future<void> Function(String name, String tmpPath) onImage,
  void Function(String msg, double progress)? onProgress,
) async {
  final input = InputFileStream(zipPath);
  final tmpDir = Directory('${(await getTemporaryDirectory()).path}/zip_import');
  if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
  await tmpDir.create(recursive: true);
  Uint8List? entriesJson;
  try {
    final archive = ZipDecoder().decodeStream(input, verify: false);
    final files = archive.where((f) => f.isFile).toList();
    var i = 0;
    for (final f in files) {
      i++;
      final name = f.name.split('/').last;
      if (f.name.endsWith('entries.json')) {
        entriesJson = f.readBytes();
        f.clear();
        continue;
      }
      final lower = name.toLowerCase();
      if (!(lower.endsWith('.jpg') || lower.endsWith('.jpeg') || lower.endsWith('.png') || lower.endsWith('.webp'))) {
        continue;
      }
      final tmpPath = '${tmpDir.path}/$name';
      final out = OutputFileStream(tmpPath);
      f.writeContent(out);
      await out.close();
      f.clear();
      await onImage(name, tmpPath);
      if (i % 10 == 0) {
        onProgress?.call('写真を保存中 $i/${files.length}', 0.05 + 0.85 * i / files.length);
        // let the UI breathe
        await Future<void>.delayed(Duration.zero);
      }
    }
  } finally {
    await input.close();
    if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
  }
  return entriesJson;
}

/// Streams a zip to [outPath]: entries.json + each image file read one at a time.
Future<void> streamExportZip(
  String outPath,
  List<int> entriesJson,
  Iterable<String> imagePaths,
  void Function(String msg)? onProgress,
) async {
  final enc = ZipFileEncoder();
  enc.create(outPath);
  enc.addArchiveFile(ArchiveFile.bytes('entries.json', entriesJson));
  var i = 0;
  final total = imagePaths.length;
  for (final p in imagePaths) {
    i++;
    final f = File(p);
    if (!await f.exists()) continue;
    await enc.addFile(f, 'images/${p.split('/').last}', ZipFileEncoder.store);
    if (i % 25 == 0) {
      onProgress?.call('写真を追加中 $i/$total');
      await Future<void>.delayed(Duration.zero);
    }
  }
  await enc.close();
}
