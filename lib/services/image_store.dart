
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../util/image_io.dart';

/// Stores image bytes by file name.
/// Android: files under appDocuments/images/.  Web: Hive lazy box (IndexedDB).
class ImageStore {
  static final ImageStore instance = ImageStore._();
  ImageStore._();

  final FileBackend _files = FileBackend();
  LazyBox<Uint8List>? _box;
  final Map<String, Uint8List> _memCache = {};

  Future<void> init() async {
    if (kIsWeb) {
      _box = await Hive.openLazyBox<Uint8List>('images');
    } else {
      await _files.init();
    }
  }

  /// Native only: absolute path of a stored image.
  String pathFor(String name) => _files.pathFor(name);

  Future<bool> exists(String name) async {
    if (kIsWeb) return _box!.containsKey(name);
    return _files.exists(name);
  }

  Future<Uint8List?> read(String name) async {
    final cached = _memCache[name];
    if (cached != null) return cached;
    final data = kIsWeb ? await _box!.get(name) : await _files.read(name);
    if (data != null) {
      if (_memCache.length > 80) _memCache.remove(_memCache.keys.first);
      _memCache[name] = data;
    }
    return data;
  }

  Future<void> write(String name, Uint8List bytes) async {
    if (kIsWeb) {
      await _box!.put(name, bytes);
    } else {
      await _files.write(name, bytes);
    }
    _memCache.remove(name);
  }

  /// Native only: move a file on disk into the store.
  Future<void> moveFrom(String srcPath, String name) async {
    _memCache.remove(name);
    await _files.moveFrom(srcPath, name);
  }

  Future<void> delete(String name) async {
    _memCache.remove(name);
    if (kIsWeb) {
      await _box!.delete(name);
    } else {
      await _files.delete(name);
    }
  }

  Future<List<String>> list() async {
    if (kIsWeb) return _box!.keys.map((e) => e.toString()).toList();
    return _files.list();
  }
}
