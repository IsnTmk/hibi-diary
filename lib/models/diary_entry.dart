import 'dart:convert';

class DiaryEntry {
  final String id;
  DateTime dateTime;
  String title;
  String body;
  List<String> images; // file names stored in the image store
  bool favorite;
  DateTime createdAt;
  DateTime updatedAt;
  String source; // 'app' | 'nichijo_import'

  DiaryEntry({
    required this.id,
    required this.dateTime,
    required this.title,
    required this.body,
    List<String>? images,
    this.favorite = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    this.source = 'app',
  })  : images = images ?? [],
        createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  static final RegExp tagRegExp = RegExp(r'#([^\s#　]+)');

  List<String> get tags {
    final set = <String>{};
    for (final m in tagRegExp.allMatches('$title\n$body')) {
      set.add(m.group(1)!);
    }
    return set.toList();
  }

  String get displayTitle {
    if (title.trim().isNotEmpty) return title.trim();
    final firstLine = body
        .split('\n')
        .map((l) => l.trim())
        .firstWhere((l) => l.isNotEmpty && !l.startsWith('#'), orElse: () => '');
    return firstLine.isEmpty ? '(無題)' : firstLine;
  }

  String get plainBody => body;

  Map<String, dynamic> toJson() => {
        'id': id,
        'dt': dateTime.toIso8601String(),
        'title': title,
        'body': body,
        'images': images,
        'favorite': favorite,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'source': source,
      };

  factory DiaryEntry.fromJson(Map<String, dynamic> j) {
    DateTime parse(dynamic v, DateTime fallback) {
      if (v is String) {
        return DateTime.tryParse(v) ?? fallback;
      }
      return fallback;
    }

    final dt = parse(j['dt'], DateTime.now());
    return DiaryEntry(
      id: (j['id'] ?? '').toString(),
      dateTime: dt,
      title: (j['title'] ?? '').toString(),
      body: (j['body'] ?? '').toString(),
      images: (j['images'] as List?)?.map((e) => e.toString()).toList() ?? [],
      favorite: j['favorite'] == true,
      createdAt: parse(j['createdAt'], dt),
      updatedAt: parse(j['updatedAt'], dt),
      source: (j['source'] ?? 'app').toString(),
    );
  }

  String encode() => jsonEncode(toJson());

  factory DiaryEntry.decode(String s) =>
      DiaryEntry.fromJson(jsonDecode(s) as Map<String, dynamic>);

  DiaryEntry copy() => DiaryEntry.fromJson(toJson());
}
