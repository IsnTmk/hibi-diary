import 'package:flutter_test/flutter_test.dart';
import 'package:hibi_diary/models/diary_entry.dart';

void main() {
  test('segments split text and inline images; trailing images separate', () {
    final e = DiaryEntry(
      id: 'x',
      dateTime: DateTime(2026, 1, 1),
      title: 't',
      body: '朝ごはん #日記\n[img:a.jpg]\nそのあと散歩\n[img:missing.jpg]\n[img:b.jpg]',
      images: ['a.jpg', 'b.jpg', 'c.jpg'],
    );
    final segs = e.segments;
    expect(segs.map((s) => s.text ?? '[${s.image}]').toList(), ['朝ごはん #日記', '[a.jpg]', 'そのあと散歩', '[b.jpg]']);
    expect(e.trailingImages, ['c.jpg']);
    expect(e.bodyWithoutImages, '朝ごはん #日記\n\nそのあと散歩');
    expect(e.tags, ['日記']);
    expect(e.displayTitle, 't');
  });
}
