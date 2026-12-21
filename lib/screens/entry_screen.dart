import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../services/diary_repository.dart';
import '../services/drive_service.dart';
import '../theme.dart';
import '../widgets/entry_image.dart';
import '../widgets/tag_text.dart';
import 'editor_screen.dart';
import 'photo_viewer.dart';
import 'search_screen.dart';

class EntryScreen extends StatelessWidget {
  final String entryId;
  const EntryScreen({super.key, required this.entryId});

  static const _wd = ['月', '火', '水', '木', '金', '土', '日'];

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<DiaryRepository>();
    final e = repo.byId(entryId);
    if (e == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: Text('この日記は削除されました')));
    }
    final d = e.dateTime;
    final dayColor = d.weekday == DateTime.saturday
        ? AppTheme.saturday
        : d.weekday == DateTime.sunday
            ? AppTheme.sunday
            : const Color(0xFF333333);
    final dateStr = '${d.year}年${d.month}月${d.day}日(${_wd[d.weekday - 1]})';
    final timeStr = '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

    void openTag(String tag) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => SearchScreen(initialTag: tag)));
    }

    return Scaffold(
      appBar: AppBar(
        title: Row(children: [
          Text(dateStr, style: TextStyle(color: dayColor, fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(width: 8),
          Text(timeStr, style: const TextStyle(fontSize: 13, color: Color(0xFF888888))),
        ]),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'delete') {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('削除しますか？'),
                    content: const Text('この日記を削除します。元に戻せません。'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('キャンセル')),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('削除', style: TextStyle(color: Colors.red)),
                      ),
                    ],
                  ),
                );
                if (ok == true && context.mounted) {
                  await repo.delete(e);
                  if (context.mounted) {
                    context.read<DriveService>().onEntrySaved(repo);
                    Navigator.of(context).pop();
                  }
                }
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'delete', child: ListTile(leading: Icon(Icons.delete_outline, color: Colors.red), title: Text('削除'))),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (e.title.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TagText(
                    e.title,
                    onTagTap: openTag,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFF222222), height: 1.4),
                  ),
                ),
              for (final seg in e.segments)
                if (seg.text != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TagText(seg.text!, onTagTap: openTag),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: GestureDetector(
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => PhotoViewer(images: e.images, initialIndex: e.images.indexOf(seg.image!)),
                      )),
                      child: EntryImage(seg.image!, fit: BoxFit.fitWidth, borderRadius: BorderRadius.circular(6)),
                    ),
                  ),
              if (e.trailingImages.isNotEmpty) ...[
                const SizedBox(height: 4),
                for (final n in e.trailingImages)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: GestureDetector(
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => PhotoViewer(images: e.images, initialIndex: e.images.indexOf(n)),
                      )),
                      child: EntryImage(n, fit: BoxFit.fitWidth, borderRadius: BorderRadius.circular(6)),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFEEEEEE)))),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              IconButton(
                tooltip: '編集',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => EditorScreen(entry: e))),
              ),
              IconButton(
                tooltip: 'お気に入り',
                icon: Icon(e.favorite ? Icons.star_rounded : Icons.star_outline_rounded,
                    color: e.favorite ? const Color(0xFFFFB300) : null),
                onPressed: () async {
                  e.favorite = !e.favorite;
                  await repo.save(e);
                  if (context.mounted) context.read<DriveService>().onEntrySaved(repo);
                },
              ),
              IconButton(
                tooltip: '共有',
                icon: const Icon(Icons.share_outlined),
                onPressed: () {
                  final text = '$dateStr $timeStr\n${e.title}\n${e.bodyWithoutImages}';
                  SharePlus.instance.share(ShareParams(text: text));
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
