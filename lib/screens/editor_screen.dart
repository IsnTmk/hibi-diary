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
    _body.addListener(() => _dirty = true);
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
      for (final f in files) {
        final Uint8List bytes = await f.readAsBytes();
        final ext = f.name.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
        final name = '${_draft.id.substring(0, 8)}_${DateTime.now().millisecondsSinceEpoch}_${_draft.images.length}.$ext';
        await ImageStore.instance.write(name, bytes);
        _draft.images.add(name);
        _newImages.add(name);
      }
      setState(() => _dirty = true);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('写真を追加できませんでした: $e')));
    }
  }

  void _insertTag() {
    final text = _body.text;
    final sel = _body.selection;
    final pos = sel.isValid ? sel.start : text.length;
    final insert = (pos > 0 && text[pos - 1] != '\n' && text[pos - 1] != ' ') ? ' #' : '#';
    _body.text = text.replaceRange(pos, sel.isValid ? sel.end : pos, insert);
    _body.selection = TextSelection.collapsed(offset: pos + insert.length);
    _bodyFocus.requestFocus();
  }

  Future<void> _save() async {
    if (_saving) return;
    _draft.title = _title.text.trim();
    _draft.body = _body.text.trimRight();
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
                        decoration: const InputDecoration(hintText: '今日はどんな一日でしたか？\n#タグ を書くと後で探しやすくなります', isDense: true),
                      ),
                      if (_draft.images.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final n in _draft.images)
                              Stack(children: [
                                EntryImage(n, width: 100, height: 100, borderRadius: BorderRadius.circular(8)),
                                Positioned(
                                  right: 2,
                                  top: 2,
                                  child: GestureDetector(
                                    onTap: () => setState(() {
                                      _draft.images.remove(n);
                                      _dirty = true;
                                    }),
                                    child: Container(
                                      decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                                      padding: const EdgeInsets.all(3),
                                      child: const Icon(Icons.close, size: 14, color: Colors.white),
                                    ),
                                  ),
                                ),
                              ]),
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
