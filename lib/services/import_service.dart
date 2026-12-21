import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../models/diary_entry.dart';
import 'diary_repository.dart';
import 'image_store.dart';
import '../util/zip_io.dart';

/// Imports a migration pack (zip) created from 「日常 - MY日記帳」 exports, or a
/// backup zip exported by this app.
///
/// Zip layout:
///   entries.json   { "entries": [ {id, dt, title, body, images:[...] }, ... ] }
///   images/*.jpg
class ImportService {
  /// Android/iOS: stream the zip from its path so a 200MB pack does not need to
  /// fit in memory.
  static Future<ImportResult> importZipFromPath(
    String path,
    DiaryRepository repo, {
    void Function(String msg, double progress)? onProgress,
  }) async {
    onProgress?.call('zipを読み込み中…', 0.02);
    var written = 0;
    final jsonBytes = await streamImportZip(path, (name, tmpPath) async {
      if (await ImageStore.instance.exists(name)) return;
      await ImageStore.instance.moveFrom(tmpPath, name);
      written++;
    }, onProgress);
    if (jsonBytes == null) throw Exception('zip内に entries.json が見つかりません');
    onProgress?.call('日記を保存中…', 0.95);
    final json = jsonDecode(utf8.decode(jsonBytes)) as Map<String, dynamic>;
    final entries = (json['entries'] as List).cast<Map<String, dynamic>>().map(DiaryEntry.fromJson).toList();
    final changed = await repo.putAll(entries);
    onProgress?.call('完了', 1);
    return ImportResult(entries: entries.length, changed: changed, images: written);
  }

  static Future<ImportResult> importZip(
    Uint8List zipBytes,
    DiaryRepository repo, {
    void Function(String msg, double progress)? onProgress,
  }) async {
    onProgress?.call('zipを展開中…', 0);
    final archive = ZipDecoder().decodeBytes(zipBytes, verify: false);

    ArchiveFile? entriesFile;
    final imageFiles = <ArchiveFile>[];
    for (final f in archive.files) {
      if (!f.isFile) continue;
      final name = f.name;
      if (name.endsWith('entries.json')) {
        entriesFile = f;
      } else if (name.contains('images/') &&
          (name.endsWith('.jpg') || name.endsWith('.jpeg') || name.endsWith('.png') || name.endsWith('.webp'))) {
        imageFiles.add(f);
      }
    }
    if (entriesFile == null) {
      throw Exception('zip内に entries.json が見つかりません');
    }
    final json = jsonDecode(utf8.decode(entriesFile.content as List<int>)) as Map<String, dynamic>;
    final rawEntries = (json['entries'] as List).cast<Map<String, dynamic>>();
    final entries = rawEntries.map(DiaryEntry.fromJson).toList();

    var i = 0;
    var written = 0;
    for (final f in imageFiles) {
      i++;
      if (i % 20 == 0) onProgress?.call('写真を保存中 $i/${imageFiles.length}', 0.1 + 0.8 * i / imageFiles.length);
      final name = f.name.split('/').last;
      if (await ImageStore.instance.exists(name)) continue;
      await ImageStore.instance.write(name, Uint8List.fromList(f.content as List<int>));
      written++;
    }
    onProgress?.call('日記を保存中…', 0.95);
    final changed = await repo.putAll(entries);
    onProgress?.call('完了', 1);
    return ImportResult(entries: entries.length, changed: changed, images: written);
  }

  /// Native: stream a zip to [outPath] without holding images in memory.
  static Future<void> exportZipToFile(String outPath, DiaryRepository repo, {void Function(String)? onProgress}) async {
    final data = {
      'app': 'hibi_diary',
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'entries': repo.entries.map((e) => e.toJson()).toList(),
    };
    final names = <String>{};
    for (final e in repo.entries) {
      names.addAll(e.images);
    }
    await streamExportZip(outPath, utf8.encode(const JsonEncoder.withIndent(' ').convert(data)),
        names.map(ImageStore.instance.pathFor), onProgress);
  }

  /// Build a zip (entries.json + images) for a full local export / sharing.
  static Future<Uint8List> exportZip(DiaryRepository repo, {void Function(String)? onProgress}) async {
    final archive = Archive();
    final data = {
      'app': 'hibi_diary',
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'entries': repo.entries.map((e) => e.toJson()).toList(),
    };
    final jsonBytes = utf8.encode(const JsonEncoder.withIndent(' ').convert(data));
    archive.addFile(ArchiveFile('entries.json', jsonBytes.length, jsonBytes));
    final names = <String>{};
    for (final e in repo.entries) {
      names.addAll(e.images);
    }
    var i = 0;
    for (final n in names) {
      i++;
      if (i % 25 == 0) onProgress?.call('写真を追加中 $i/${names.length}');
      final b = await ImageStore.instance.read(n);
      if (b == null) continue;
      archive.addFile(ArchiveFile.noCompress('images/$n', b.length, b));
    }
    onProgress?.call('圧縮中…');
    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  /// Plain-text export in the same format as 「日常」's text export.
  static String exportText(DiaryRepository repo) {
    const wd = ['月', '火', '水', '木', '金', '土', '日'];
    final sb = StringBuffer();
    for (final e in repo.entries) {
      final d = e.dateTime;
      sb.writeln('${d.year}年${d.month}月${d.day}日(${wd[d.weekday - 1]}) ${d.hour} : ${d.minute.toString().padLeft(2, '0')}');
      sb.writeln(e.title);
      sb.writeln(e.bodyWithoutImages);
      sb.writeln();
      sb.writeln();
    }
    return sb.toString();
  }
}

class ImportResult {
  final int entries;
  final int changed;
  final int images;
  ImportResult({required this.entries, required this.changed, required this.images});
}
