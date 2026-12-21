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

  /// Inline image placeholder: `[img:filename.jpg]` on its own line in [body].
  static final RegExp imgRegExp = RegExp(r'\[img:([^\]\s]+)\]');

  static String imgTag(String name) => '[img:$name]';

  /// Body with all inline image placeholders removed (for previews, search, export).
  String get bodyWithoutImages =>
      body.replaceAll(imgRegExp, '').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();

  /// Image names referenced inline in body, in order.
  List<String> get inlineImages => imgRegExp.allMatches(body).map((m) => m.group(1)!).toList();

  /// Inline image names referenced in an arbitrary [text] (editor draft).
  Set<String> inlineImagesIn(String text) => imgRegExp.allMatches(text).map((m) => m.group(1)!).toSet();

  /// Images attached but not placed inline (shown after the text).
  List<String> get trailingImages {
    final inline = inlineImages.toSet();
    return images.where((n) => !inline.contains(n)).toList();
  }

  /// Split body into alternating text / image segments for rendering.
  /// Each item is either (text: String, image: null) or (text: null, image: name).
  List<({String? text, String? image})> get segments {
    final out = <({String? text, String? image})>[];
    var last = 0;
    for (final m in imgRegExp.allMatches(body)) {
      final t = body.substring(last, m.start);
      if (t.trim().isNotEmpty) out.add((text: t.trim(), image: null));
      if (images.contains(m.group(1))) out.add((text: null, image: m.group(1)));
      last = m.end;
    }
    final t = body.substring(last);
    if (t.trim().isNotEmpty) out.add((text: t.trim(), image: null));
    return out;
  }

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
        .firstWhere((l) => l.isNotEmpty && !l.startsWith('#') && !imgRegExp.hasMatch(l), orElse: () => '');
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
