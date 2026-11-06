import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/diary_repository.dart';
import '../widgets/entry_image.dart';
import 'entry_screen.dart';
import 'photo_viewer.dart';

class PhotosTab extends StatelessWidget {
  const PhotosTab({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<DiaryRepository>();
    final items = <({String name, String entryId, DateTime dt})>[];
    for (final e in repo.entries) {
      for (final n in e.images) {
        items.add((name: n, entryId: e.id, dt: e.dateTime));
      }
    }
    if (items.isEmpty) {
      return const Center(child: Text('写真はまだありません', style: TextStyle(color: Colors.grey)));
    }
    // group by month
    final widgets = <Widget>[];
    String? lastMonth;
    var group = <({String name, String entryId, DateTime dt})>[];
    void flush() {
      if (group.isEmpty) return;
      final g = group;
      widgets.add(SliverPadding(
        padding: const EdgeInsets.fromLTRB(2, 0, 2, 2),
        sliver: SliverGrid(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 2, crossAxisSpacing: 2),
          delegate: SliverChildBuilderDelegate(
            (_, i) => GestureDetector(
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => PhotoViewer(
                  images: g.map((x) => x.name).toList(),
                  initialIndex: i,
                  onOpenEntry: (name) {
                    final it = g.firstWhere((x) => x.name == name);
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => EntryScreen(entryId: it.entryId)));
                  },
                ),
              )),
              child: EntryImage(g[i].name, fit: BoxFit.cover),
            ),
            childCount: g.length,
          ),
        ),
      ));
      group = [];
    }

    for (final it in items) {
      final m = '${it.dt.year}年${it.dt.month}月';
      if (m != lastMonth) {
        flush();
        widgets.add(SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            child: Text(m, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF666666))),
          ),
        ));
        lastMonth = m;
      }
      group.add(it);
    }
    flush();
    widgets.add(const SliverToBoxAdapter(child: SizedBox(height: 90)));
    return CustomScrollView(slivers: widgets);
  }
}
