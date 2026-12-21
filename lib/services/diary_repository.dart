import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';

import '../models/diary_entry.dart';
import 'image_store.dart';

class DiaryRepository extends ChangeNotifier {
  static const boxName = 'entries';
  late Box<String> _box;
  final List<DiaryEntry> _entries = [];
  final _uuid = const Uuid();

  List<DiaryEntry> get entries => List.unmodifiable(_entries);
  int get count => _entries.length;

  Future<void> init() async {
    _box = await Hive.openBox<String>(boxName);
    _entries
      ..clear()
      ..addAll(_box.values.map(DiaryEntry.decode));
    _sort();
  }

  void _sort() {
    _entries.sort((a, b) => b.dateTime.compareTo(a.dateTime));
  }

  String newId() => _uuid.v4();

  DiaryEntry? byId(String id) {
    for (final e in _entries) {
      if (e.id == id) return e;
    }
    return null;
  }

  Future<void> save(DiaryEntry e, {bool notify = true}) async {
    e.updatedAt = DateTime.now();
    await _box.put(e.id, e.encode());
    final idx = _entries.indexWhere((x) => x.id == e.id);
    if (idx >= 0) {
      _entries[idx] = e;
    } else {
      _entries.add(e);
    }
    _sort();
    if (notify) notifyListeners();
  }

  Future<void> delete(DiaryEntry e) async {
    await _box.delete(e.id);
    _entries.removeWhere((x) => x.id == e.id);
    for (final img in e.images) {
      // only delete image if no other entry references it
      if (!_entries.any((x) => x.images.contains(img))) {
        await ImageStore.instance.delete(img);
      }
    }
    notifyListeners();
  }

  /// Bulk put (used by import / restore). Merges by id; newer updatedAt wins.
  Future<int> putAll(Iterable<DiaryEntry> items, {bool replaceAll = false}) async {
    if (replaceAll) {
      await _box.clear();
      _entries.clear();
    }
    var changed = 0;
    final map = {for (final e in _entries) e.id: e};
    final batch = <String, String>{};
    for (final e in items) {
      final cur = map[e.id];
      if (cur == null || e.updatedAt.isAfter(cur.updatedAt)) {
        map[e.id] = e;
        batch[e.id] = e.encode();
        changed++;
      }
    }
    if (batch.isNotEmpty) await _box.putAll(batch);
    _entries
      ..clear()
      ..addAll(map.values);
    _sort();
    notifyListeners();
    return changed;
  }

  Future<void> clearAll() async {
    await _box.clear();
    _entries.clear();
    notifyListeners();
  }

  /// Tags ordered by most recent use (entry dateTime), with usage counts.
  List<({String tag, int count, DateTime lastUsed})> recentTags() {
    final last = <String, DateTime>{};
    final count = <String, int>{};
    for (final e in _entries) {
      for (final t in e.tags) {
        count[t] = (count[t] ?? 0) + 1;
        final cur = last[t];
        if (cur == null || e.dateTime.isAfter(cur)) last[t] = e.dateTime;
      }
    }
    final list = last.keys.map((t) => (tag: t, count: count[t]!, lastUsed: last[t]!)).toList();
    list.sort((a, b) => b.lastUsed.compareTo(a.lastUsed));
    return list;
  }

  Map<String, int> tagCounts() {
    final m = <String, int>{};
    for (final e in _entries) {
      for (final t in e.tags) {
        m[t] = (m[t] ?? 0) + 1;
      }
    }
    return m;
  }

  List<DiaryEntry> search(String query, {String? tag, bool favoritesOnly = false}) {
    final q = query.trim().toLowerCase();
    return _entries.where((e) {
      if (favoritesOnly && !e.favorite) return false;
      if (tag != null && !e.tags.contains(tag)) return false;
      if (q.isEmpty) return true;
      return e.title.toLowerCase().contains(q) || e.bodyWithoutImages.toLowerCase().contains(q);
    }).toList();
  }
}
