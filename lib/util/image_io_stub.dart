import 'dart:typed_data';

class FileBackend {
  Future<void> init() async {}
  String pathFor(String name) => name;
  Future<bool> exists(String name) async => false;
  Future<Uint8List?> read(String name) async => null;
  Future<void> write(String name, Uint8List bytes) async {}
  Future<void> moveFrom(String srcPath, String name) async {}
  Future<void> delete(String name) async {}
  Future<List<String>> list() async => const [];
  Future<int> totalBytes() async => 0;
}
