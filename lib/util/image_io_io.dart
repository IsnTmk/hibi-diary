import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

class FileBackend {
  late Directory _dir;

  Future<void> init() async {
    final docs = await getApplicationDocumentsDirectory();
    _dir = Directory('${docs.path}/images');
    if (!await _dir.exists()) await _dir.create(recursive: true);
  }

  String pathFor(String name) => '${_dir.path}/$name';

  Future<bool> exists(String name) => File(pathFor(name)).exists();

  Future<Uint8List?> read(String name) async {
    final f = File(pathFor(name));
    if (!await f.exists()) return null;
    return f.readAsBytes();
  }

  Future<void> write(String name, Uint8List bytes) =>
      File(pathFor(name)).writeAsBytes(bytes, flush: true);

  Future<void> delete(String name) async {
    final f = File(pathFor(name));
    if (await f.exists()) await f.delete();
  }

  Future<List<String>> list() async =>
      _dir.listSync().whereType<File>().map((f) => f.uri.pathSegments.last).toList();

  Future<int> totalBytes() async {
    var total = 0;
    for (final f in _dir.listSync().whereType<File>()) {
      total += await f.length();
    }
    return total;
  }
}
