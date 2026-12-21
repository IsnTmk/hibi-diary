import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/diary_entry.dart';
import '../services/diary_repository.dart';
import '../services/drive_service.dart';
import '../theme.dart';
import '../widgets/entry_image.dart';
import 'editor_screen.dart';
import 'entry_screen.dart';
import 'photos_tab.dart';
import 'search_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 3, vsync: this);
  String? _tagFilter;

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  void _openEditor([DiaryEntry? e]) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => EditorScreen(entry: e)));
  }

  @override
  Widget build(BuildContext context) {
    final drive = context.watch<DriveService>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('日々の記録帳'),
        actions: [
          if (drive.syncing)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (drive.lastError != null || (drive.dirty && drive.signedIn))
            IconButton(
              tooltip: drive.lastError ?? '未バックアップの変更があります',
              icon: Icon(Icons.cloud_off_outlined, color: drive.lastError != null ? Colors.redAccent : Colors.orange),
              onPressed: () => drive.backup(context.read<DiaryRepository>()),
            ),
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SearchScreen())),
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
          ),
        ],
        bottom: TabBar(
          controller: _tab,
          tabs: const [Tab(text: '最近'), Tab(text: 'タグ'), Tab(text: '写真')],
        ),
      ),
      body: TabBarView(
        controller: _tab,
        children: [
          _RecentTab(
            tagFilter: _tagFilter,
            onClearTag: () => setState(() => _tagFilter = null),
          ),
          _TagsTab(onTagSelected: (t) {
            setState(() => _tagFilter = t);
            _tab.animateTo(0);
          }),
          const PhotosTab(),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openEditor(),
        child: const Icon(Icons.edit, size: 26),
      ),
    );
  }
}

class _RecentTab extends StatelessWidget {
  final String? tagFilter;
  final VoidCallback onClearTag;
  const _RecentTab({required this.tagFilter, required this.onClearTag});

  String _sectionFor(DateTime d, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    final diff = today.difference(day).inDays;
    if (diff <= 0) return '今日';
    if (diff == 1) return '昨日';
    if (diff < 7) return '今週';
    if (day.year == now.year && day.month == now.month) return '今月';
    if (day.year == now.year) return '${day.month}月';
    return '${day.year}年${day.month}月';
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<DiaryRepository>();
    var entries = repo.entries;
    if (tagFilter != null) entries = entries.where((e) => e.tags.contains(tagFilter)).toList();

    if (entries.isEmpty) {
      return _EmptyState(tagFilter: tagFilter, onClearTag: onClearTag);
    }
    final now = DateTime.now();
    final items = <Widget>[];
    String? lastSection;
    if (tagFilter != null) {
      items.add(Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 0),
        child: Row(children: [
          Chip(
            label: Text('#$tagFilter', style: const TextStyle(color: Colors.white)),
            backgroundColor: AppTheme.tagColor,
            deleteIconColor: Colors.white,
            onDeleted: onClearTag,
            side: BorderSide.none,
          ),
          const SizedBox(width: 8),
          Text('${entries.length}件', style: const TextStyle(color: Colors.grey)),
        ]),
      ));
    }
    for (final e in entries) {
      final s = _sectionFor(e.dateTime, now);
      if (s != lastSection) {
        items.add(_SectionHeader(s));
        lastSection = s;
      }
      items.add(EntryTile(entry: e));
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 90),
      itemCount: items.length,
      itemBuilder: (_, i) => items[i],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String text;
  const _SectionHeader(this.text);
  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFFFAFAFA),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
      child: Text(text, style: const TextStyle(fontSize: 12, color: Color(0xFF888888), fontWeight: FontWeight.w600)),
    );
  }
}

class EntryTile extends StatelessWidget {
  final DiaryEntry entry;
  final bool showFullDate;
  const EntryTile({super.key, required this.entry, this.showFullDate = false});

  static const _wd = ['月', '火', '水', '木', '金', '土', '日'];

  @override
  Widget build(BuildContext context) {
    final d = entry.dateTime;
    final dayColor = d.weekday == DateTime.saturday
        ? AppTheme.saturday
        : d.weekday == DateTime.sunday
            ? AppTheme.sunday
            : const Color(0xFF333333);
    final time = '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    final preview = entry.bodyWithoutImages
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && !l.startsWith('#'))
        .join(' ');
    return InkWell(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => EntryScreen(entryId: entry.id))),
      child: Container(
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFF0F0F0)))),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 48,
              child: Column(
                children: [
                  Text('${d.day}', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w300, color: dayColor, height: 1.1)),
                  Text(_wd[d.weekday - 1], style: TextStyle(fontSize: 12, color: dayColor)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Text(
                      '${d.year}年${d.month}月${d.day}日',
                      style: const TextStyle(fontSize: 12, color: Color(0xFF888888)),
                    ),
                    const SizedBox(width: 6),
                    const Icon(Icons.schedule, size: 12, color: Color(0xFF888888)),
                    const SizedBox(width: 2),
                    Text(time, style: const TextStyle(fontSize: 12, color: Color(0xFF888888))),
                    if (entry.favorite) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.star_rounded, size: 14, color: Color(0xFFFFB300)),
                    ],
                  ]),
                  const SizedBox(height: 3),
                  Text(
                    entry.displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF222222)),
                  ),
                  if (preview.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(preview,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13, color: Color(0xFF777777), height: 1.4)),
                  ],
                  if (entry.tags.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(entry.tags.map((t) => '#$t').join(' '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: AppTheme.tagColor)),
                  ],
                ],
              ),
            ),
            if (entry.images.isNotEmpty) ...[
              const SizedBox(width: 10),
              Stack(children: [
                EntryImage(entry.images.first, width: 64, height: 64, borderRadius: BorderRadius.circular(8)),
                if (entry.images.length > 1)
                  Positioned(
                    right: 4,
                    bottom: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(8)),
                      child: Text('+${entry.images.length - 1}', style: const TextStyle(color: Colors.white, fontSize: 10)),
                    ),
                  ),
              ]),
            ],
          ],
        ),
      ),
    );
  }
}

class _TagsTab extends StatelessWidget {
  final void Function(String) onTagSelected;
  const _TagsTab({required this.onTagSelected});

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<DiaryRepository>();
    final counts = repo.tagCounts().entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    if (counts.isEmpty) {
      return const Center(child: Text('タグはまだありません\n本文に #タグ と書くとここに表示されます', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)));
    }
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 90),
      itemCount: counts.length,
      separatorBuilder: (_, __) => const Divider(),
      itemBuilder: (_, i) {
        final t = counts[i];
        return ListTile(
          leading: const Icon(Icons.tag, color: AppTheme.tagColor),
          title: Text(t.key, style: const TextStyle(fontWeight: FontWeight.w600)),
          trailing: Text('${t.value}', style: const TextStyle(color: Colors.grey)),
          onTap: () => onTagSelected(t.key),
        );
      },
    );
  }
}

class _EmptyState extends StatelessWidget {
  final String? tagFilter;
  final VoidCallback onClearTag;
  const _EmptyState({this.tagFilter, required this.onClearTag});

  @override
  Widget build(BuildContext context) {
    if (tagFilter != null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('#$tagFilter の日記はありません', style: const TextStyle(color: Colors.grey)),
          TextButton(onPressed: onClearTag, child: const Text('絞り込みを解除')),
        ]),
      );
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.menu_book_outlined, size: 64, color: Color(0xFFDDDDDD)),
          const SizedBox(height: 16),
          const Text('まだ日記がありません', style: TextStyle(fontSize: 16, color: Colors.grey)),
          const SizedBox(height: 8),
          const Text('右下のボタンから書き始めるか、\n設定からバックアップを復元・移行データを取り込めます',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: Colors.grey)),
          const SizedBox(height: 16),
          FilledButton.tonalIcon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
            icon: const Icon(Icons.cloud_download_outlined),
            label: const Text('復元 / 取り込み'),
          ),
        ]),
      ),
    );
  }
}
