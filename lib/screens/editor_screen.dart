import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../models/diary_entry.dart';
import '../services/diary_repository.dart';
import '../services/drive_service.dart';
import '../services/image_store.dart';
import '../theme.dart';
import '../widgets/entry_image.dart';

class EditorScreen extends StatefulWidget {
  final DiaryEntry? entry;
  const EditorScreen({super.key, this.entry});

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  late DiaryEntry _draft;
  late final TextEditingController _title;
  late final TextEditingController _body;
  final _bodyFocus = FocusNode();
  final _picker = ImagePicker();
  final List<String> _newImages = []; // newly added (already written to store)
  bool _saving = false;
  bool _dirty = false;

  static const _wd = ['月', '火', '水', '木', '金', '土', '日'];

  @override
  void initState() {
    super.initState();
    final repo = context.read<DiaryRepository>();
    _draft = widget.entry?.copy() ??
        DiaryEntry(id: repo.newId(), dateTime: DateTime.now(), title: '', body: '');
    _title = TextEditingController(text: _draft.title);
    _body = TextEditingController(text: _draft.body);
    _title.addListener(() => _dirty = true);
    _body.addListener(() {
      _dirty = true;
      if (_draft.images.isNotEmpty && mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _bodyFocus.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _draft.dateTime,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_draft.dateTime));
    setState(() {
      _draft.dateTime = DateTime(d.year, d.month, d.day, t?.hour ?? _draft.dateTime.hour, t?.minute ?? _draft.dateTime.minute);
      _dirty = true;
    });
  }

  Future<void> _addPhotos(ImageSource src) async {
    try {
      final files = src == ImageSource.gallery
          ? await _picker.pickMultiImage(imageQuality: 85, maxWidth: 1600)
          : [await _picker.pickImage(source: src, imageQuality: 85, maxWidth: 1600)].whereType<XFile>().toList();
      if (files.isEmpty) return;
      final names = <String>[];
      for (final f in files) {
        final Uint8List bytes = await f.readAsBytes();
        final ext = f.name.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
        final name = '${_draft.id.substring(0, 8)}_${DateTime.now().millisecondsSinceEpoch}_${_draft.images.length}.$ext';
        await ImageStore.instance.write(name, bytes);
        _draft.images.add(name);
        _newImages.add(name);
        names.add(name);
      }
      // place the photos inline at the cursor position
      _insertBlock(names.map(DiaryEntry.imgTag).join('\n'));
      setState(() => _dirty = true);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('写真を追加できませんでした: $e')));
    }
  }

  /// Insert [block] on its own line(s) at the cursor.
  void _insertBlock(String block) {
    final text = _body.text;
    final sel = _body.selection;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final before = text.substring(0, start);
    final after = text.substring(end);
    final prefix = before.isEmpty || before.endsWith('\n') ? '' : '\n';
    final suffix = after.startsWith('\n') ? '' : '\n';
    final ins = '$prefix$block$suffix';
    _body.text = before + ins + after;
    _body.selection = TextSelection.collapsed(offset: before.length + ins.length);
    _bodyFocus.requestFocus();
  }

  void _removeInline(String name) {
    final tag = DiaryEntry.imgTag(name);
    var t = _body.text;
    t = t.replaceAll('$tag\n', '').replaceAll('\n$tag', '').replaceAll(tag, '');
    _body.text = t;
    _body.selection = TextSelection.collapsed(offset: t.length);
  }

  Future<void> _thumbMenu(String n) async {
    final inline = _draft.inlineImagesIn(_body.text).contains(n);
    final v = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: EntryImage(n, height: 140, fit: BoxFit.contain),
          ),
          ListTile(
            leading: const Icon(Icons.vertical_align_center),
            title: Text(inline ? 'カーソル位置へ移動' : 'カーソル位置に挿入'),
            onTap: () => Navigator.pop(ctx, 'insert'),
          ),
          if (inline)
            ListTile(
              leading: const Icon(Icons.vertical_align_bottom),
              title: const Text('本文中から外す（末尾に表示）'),
              onTap: () => Navigator.pop(ctx, 'detach'),
            ),
          ListTile(
            leading: const Icon(Icons.delete_outline, color: Colors.red),
            title: const Text('この写真を削除', style: TextStyle(color: Colors.red)),
            onTap: () => Navigator.pop(ctx, 'delete'),
          ),
        ]),
      ),
    );
    if (!mounted || v == null) return;
    setState(() {
      if (v == 'insert') {
        final sel = _body.selection;
        final cursor = sel.isValid ? sel.start : _body.text.length;
        // remove old placeholder first, keeping the cursor as stable as possible
        final tag = DiaryEntry.imgTag(n);
        final before = _body.text.substring(0, cursor);
        final removedBefore = tag.allMatches(before).length * (tag.length + 1);
        _removeInline(n);
        final newCursor = (cursor - removedBefore).clamp(0, _body.text.length);
        _body.selection = TextSelection.collapsed(offset: newCursor);
        _insertBlock(tag);
      } else if (v == 'detach') {
        _removeInline(n);
      } else if (v == 'delete') {
        _removeInline(n);
        _draft.images.remove(n);
      }
      _dirty = true;
    });
  }

  void _insertText(String insert) {
    final text = _body.text;
    final sel = _body.selection;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    var prefix = '';
    if (start > 0 && text[start - 1] != '\n' && text[start - 1] != ' ' && text[start - 1] != '　') prefix = ' ';
    var suffix = '';
    if (end >= text.length || (text[end] != '\n' && text[end] != ' ')) suffix = ' ';
    final ins = '$prefix$insert$suffix';
    _body.text = text.replaceRange(start, end, ins);
    _body.selection = TextSelection.collapsed(offset: start + ins.length);
    _bodyFocus.requestFocus();
  }

  Future<void> _insertTag() async {
    final repo = context.read<DiaryRepository>();
    // tags already in the draft go last so new ones are easy to reach
    final inDraft = DiaryEntry.tagRegExp.allMatches('${_title.text}\n${_body.text}').map((m) => m.group(1)!).toSet();
    final tags = repo.recentTags();
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (ctx) => _TagPickerSheet(tags: tags, inDraft: inDraft),
    );
    if (!mounted) return;
    if (picked == null) return;
    _insertText(picked.isEmpty ? '#' : '#$picked');
    if (picked.isEmpty) {
      // move cursor right after '#', before the trailing space
      final off = _body.selection.baseOffset;
      if (off > 0 && _body.text[off - 1] == ' ') {
        _body.selection = TextSelection.collapsed(offset: off - 1);
      }
    }
    setState(() => _dirty = true);
  }

  Future<void> _save() async {
    if (_saving) return;
    _draft.title = _title.text.trim();
    // drop placeholders for images that are not attached anymore
    var body = _body.text;
    for (final n in _draft.inlineImagesIn(body)) {
      if (!_draft.images.contains(n)) {
        final tag = DiaryEntry.imgTag(n);
        body = body.replaceAll('$tag\n', '').replaceAll(tag, '');
      }
    }
    _draft.body = body.trimRight();
    if (_draft.title.isEmpty && _draft.body.trim().isEmpty && _draft.images.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _saving = true);
    final repo = context.read<DiaryRepository>();
    final drive = context.read<DriveService>();
    // remove images that were removed from an existing entry
    if (widget.entry != null) {
      for (final old in widget.entry!.images) {
        if (!_draft.images.contains(old) && !repo.entries.any((x) => x.id != _draft.id && x.images.contains(old))) {
          await ImageStore.instance.delete(old);
        }
      }
    }
    await repo.save(_draft);
    drive.onEntrySaved(repo);
    if (mounted) Navigator.of(context).pop();
  }

  Future<bool> _confirmDiscard() async {
    if (!_dirty && _newImages.isEmpty) return true;
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('変更を破棄しますか？'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('キャンセル')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('破棄', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (r == true) {
      for (final n in _newImages) {
        await ImageStore.instance.delete(n);
      }
    }
    return r == true;
  }

  @override
  Widget build(BuildContext context) {
    final d = _draft.dateTime;
    final dayColor = d.weekday == DateTime.saturday
        ? AppTheme.saturday
        : d.weekday == DateTime.sunday
            ? AppTheme.sunday
            : const Color(0xFF333333);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmDiscard() && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: () async {
              if (await _confirmDiscard() && context.mounted) Navigator.of(context).pop();
            },
          ),
          title: InkWell(
            onTap: _pickDate,
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('${d.year}年${d.month}月${d.day}日(${_wd[d.weekday - 1]})',
                    style: TextStyle(color: dayColor, fontSize: 16, fontWeight: FontWeight.w600)),
                const SizedBox(width: 8),
                Text('${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}',
                    style: const TextStyle(fontSize: 13, color: Color(0xFF888888))),
                const SizedBox(width: 4),
                const Icon(Icons.arrow_drop_down, size: 18, color: Color(0xFF888888)),
              ]),
            ),
          ),
          actions: [
            TextButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('保存', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppTheme.primaryDark)),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: _title,
                        textInputAction: TextInputAction.next,
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFF222222)),
                        decoration: const InputDecoration(hintText: 'タイトル', isDense: true, contentPadding: EdgeInsets.symmetric(vertical: 8)),
                        onSubmitted: (_) => _bodyFocus.requestFocus(),
                      ),
                      const Divider(),
                      TextField(
                        controller: _body,
                        focusNode: _bodyFocus,
                        autofocus: widget.entry == null,
                        maxLines: null,
                        minLines: 10,
                        keyboardType: TextInputType.multiline,
                        style: const TextStyle(fontSize: 16, height: 1.7, color: Color(0xFF333333)),
                        decoration: const InputDecoration(hintText: '今日はどんな一日でしたか？\n#タグ を書くと後で探しやすくなります\n写真は [img:…] の位置に表示されます', isDense: true),
                      ),
                      if (_draft.images.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final n in _draft.images)
                              GestureDetector(
                                onTap: () => _thumbMenu(n),
                                child: Stack(children: [
                                  EntryImage(n, width: 100, height: 100, borderRadius: BorderRadius.circular(8)),
                                  Positioned(
                                    left: 4,
                                    bottom: 4,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: _draft.inlineImagesIn(_body.text).contains(n) ? AppTheme.tagColor.withValues(alpha: 0.85) : Colors.black45,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        _draft.inlineImagesIn(_body.text).contains(n) ? '本文中' : '末尾',
                                        style: const TextStyle(color: Colors.white, fontSize: 10),
                                      ),
                                    ),
                                  ),
                                ]),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              Container(
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFEEEEEE)))),
                child: Row(children: [
                  IconButton(tooltip: '写真を追加', icon: const Icon(Icons.photo_library_outlined), onPressed: () => _addPhotos(ImageSource.gallery)),
                  IconButton(tooltip: 'カメラ', icon: const Icon(Icons.photo_camera_outlined), onPressed: () => _addPhotos(ImageSource.camera)),
                  IconButton(tooltip: 'タグを挿入', icon: const Icon(Icons.tag), onPressed: _insertTag),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Text('${_body.text.length}文字', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                  ),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TagPickerSheet extends StatefulWidget {
  final List<({String tag, int count, DateTime lastUsed})> tags;
  final Set<String> inDraft;
  const _TagPickerSheet({required this.tags, required this.inDraft});

  @override
  State<_TagPickerSheet> createState() => _TagPickerSheetState();
}

class _TagPickerSheetState extends State<_TagPickerSheet> {
  final _filter = TextEditingController();

  String _ago(DateTime d) {
    final diff = DateTime.now().difference(d).inDays;
    if (diff <= 0) return '今日';
    if (diff == 1) return '昨日';
    if (diff < 30) return '$diff日前';
    if (diff < 365) return '${diff ~/ 30}か月前';
    return '${d.year}年${d.month}月';
  }

  @override
  Widget build(BuildContext context) {
    final q = _filter.text.trim().replaceFirst('#', '');
    var list = widget.tags.where((t) => q.isEmpty || t.tag.toLowerCase().contains(q.toLowerCase())).toList();
    final notInDraft = list.where((t) => !widget.inDraft.contains(t.tag)).toList();
    final already = list.where((t) => widget.inDraft.contains(t.tag)).toList();
    list = [...notInDraft, ...already];
    final exact = widget.tags.any((t) => t.tag == q);
    final maxH = MediaQuery.of(context).size.height * 0.7;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: _filter,
                autofocus: false,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.tag, color: AppTheme.tagColor),
                  hintText: 'タグを検索、または新しいタグ名を入力',
                  isDense: true,
                  filled: true,
                  fillColor: const Color(0xFFF5F5F5),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (v) {
                  final t = v.trim().replaceFirst('#', '');
                  Navigator.pop(context, t.isEmpty ? '' : t);
                },
              ),
            ),
            if (q.isNotEmpty && !exact)
              ListTile(
                dense: true,
                leading: const Icon(Icons.add, color: AppTheme.tagColor),
                title: Text('#$q を新しく追加', style: const TextStyle(color: AppTheme.tagColor, fontWeight: FontWeight.w600)),
                onTap: () => Navigator.pop(context, q),
              ),
            if (q.isEmpty)
              ListTile(
                dense: true,
                leading: const Icon(Icons.edit_outlined, color: Colors.grey),
                title: const Text('# だけ挿入して自分で入力', style: TextStyle(color: Colors.grey)),
                onTap: () => Navigator.pop(context, ''),
              ),
            const Divider(),
            Flexible(
              child: list.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('タグはまだありません', style: TextStyle(color: Colors.grey)),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      itemCount: list.length,
                      itemBuilder: (_, i) {
                        final t = list[i];
                        final used = widget.inDraft.contains(t.tag);
                        return ListTile(
                          dense: true,
                          leading: Icon(Icons.tag, color: used ? Colors.grey : AppTheme.tagColor),
                          title: Text(t.tag,
                              style: TextStyle(
                                  fontWeight: FontWeight.w600, color: used ? Colors.grey : const Color(0xFF333333))),
                          subtitle: Text('${_ago(t.lastUsed)} ・ ${t.count}件${used ? ' ・ 入力済み' : ''}',
                              style: const TextStyle(fontSize: 12)),
                          onTap: () => Navigator.pop(context, t.tag),
                        );
                      },
                    ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
