import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../services/diary_repository.dart';
import '../services/drive_service.dart';
import '../services/import_service.dart';
import '../theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String? _progress;

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? Colors.redAccent : null,
      duration: Duration(seconds: error ? 6 : 3),
    ));
  }

  Future<void> _importZip() async {
    final repo = context.read<DiaryRepository>();
    final drive = context.read<DriveService>();
    FilePickerResult? res;
    try {
      res = await FilePicker.pickFiles(
        type: FileType.any,
        withData: kIsWeb, // on Android: only the path, never load 200MB into memory
        withReadStream: false,
      );
    } catch (e) {
      _snack('ファイル選択に失敗しました: $e', error: true);
      return;
    }
    if (res == null || res.files.isEmpty) return;
    final f = res.files.first;
    if (!f.name.toLowerCase().endsWith('.zip')) {
      _snack('zipファイルを選んでください', error: true);
      return;
    }
    setState(() => _progress = '取り込み中…');
    try {
      ImportResult r;
      if (!kIsWeb && f.path != null) {
        r = await ImportService.importZipFromPath(f.path!, repo, onProgress: (m, p) {
          if (mounted) setState(() => _progress = m);
        });
      } else if (f.bytes != null) {
        r = await ImportService.importZip(f.bytes!, repo, onProgress: (m, p) {
          if (mounted) setState(() => _progress = m);
        });
      } else {
        throw Exception('ファイルを読み込めませんでした');
      }
      _snack('${r.entries}件の日記（新規/更新 ${r.changed}件）、写真${r.images}枚を取り込みました');
      drive.onEntrySaved(repo);
    } catch (e, st) {
      debugPrint('import failed: $e\n$st');
      _snack('取り込みに失敗しました: $e', error: true);
    } finally {
      if (mounted) setState(() => _progress = null);
    }
  }

  Future<void> _exportZip() async {
    final repo = context.read<DiaryRepository>();
    setState(() => _progress = 'エクスポート中…');
    try {
      final name = 'hibi_diary_backup_${DateTime.now().toIso8601String().substring(0, 10)}.zip';
      if (kIsWeb) {
        final bytes = await ImportService.exportZip(repo, onProgress: (m) {
          if (mounted) setState(() => _progress = m);
        });
        await SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, name: name, mimeType: 'application/zip')], fileNameOverrides: [name]));
      } else {
        final dir = await getTemporaryDirectory();
        final path = '${dir.path}/$name';
        await ImportService.exportZipToFile(path, repo, onProgress: (m) {
          if (mounted) setState(() => _progress = m);
        });
        if (mounted) setState(() => _progress = null);
        await SharePlus.instance.share(ShareParams(files: [XFile(path, mimeType: 'application/zip', name: name)]));
      }
    } catch (e) {
      _snack('エクスポートに失敗しました: $e', error: true);
    } finally {
      if (mounted) setState(() => _progress = null);
    }
  }

  Future<void> _exportText() async {
    final repo = context.read<DiaryRepository>();
    final text = ImportService.exportText(repo);
    final name = 'hibi_diary_${DateTime.now().toIso8601String().substring(0, 10)}.txt';
    await SharePlus.instance.share(ShareParams(
      files: [XFile.fromData(Uint8List.fromList(utf8.encode(text)), name: name, mimeType: 'text/plain')],
      fileNameOverrides: [name],
    ));
  }

  Future<void> _restore() async {
    final repo = context.read<DiaryRepository>();
    final drive = context.read<DriveService>();
    if (!drive.signedIn) {
      final ok = await drive.signIn();
      if (!ok) {
        _snack(drive.lastError ?? 'ログインできませんでした', error: true);
        return;
      }
    }
    if (!mounted) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Googleドライブから復元'),
        content: const Text('ドライブ上のバックアップを読み込み、この端末の日記と統合します。'
            '同じ日記は更新日時が新しい方が残ります。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('キャンセル')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('復元する')),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      final n = await drive.restore(repo);
      _snack('復元しました（新規/更新 $n件、合計 ${repo.count}件）');
    } catch (e) {
      _snack('復元に失敗: ${drive.lastError ?? e}', error: true);
    }
  }

  Future<void> _deleteAll() async {
    final repo = context.read<DiaryRepository>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('端末内の全データを削除'),
        content: const Text('この端末内の日記をすべて削除します。Googleドライブ上のバックアップは削除されません。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('キャンセル')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('削除', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (ok == true) {
      await repo.clearAll();
      _snack('削除しました');
    }
  }

  @override
  Widget build(BuildContext context) {
    final drive = context.watch<DriveService>();
    final repo = context.watch<DiaryRepository>();
    final busy = _progress != null || drive.syncing;
    final lb = drive.lastBackup;
    return Scaffold(
      appBar: AppBar(title: const Text('設定')),
      body: Stack(
        children: [
          ListView(
            children: [
              _header('Googleドライブ バックアップ'),
              if (!drive.signedIn)
                ListTile(
                  leading: const Icon(Icons.login, color: AppTheme.primaryDark),
                  title: const Text('Googleアカウントでログイン'),
                  subtitle: const Text('保存するたびにドライブへ自動バックアップします'),
                  onTap: busy
                      ? null
                      : () async {
                          final ok = await drive.signIn();
                          if (!ok) _snack(drive.lastError ?? 'ログインできませんでした', error: true);
                        },
                )
              else ...[
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: const Color(0xFFEEEEEE),
                    backgroundImage: drive.account?.photoUrl != null ? NetworkImage(drive.account!.photoUrl!) : null,
                    child: drive.account?.photoUrl == null ? const Icon(Icons.person, color: Colors.grey) : null,
                  ),
                  title: Text(drive.account?.displayName ?? ''),
                  subtitle: Text(drive.account?.email ?? ''),
                  trailing: TextButton(onPressed: busy ? null : drive.signOut, child: const Text('ログアウト')),
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.cloud_sync_outlined),
                  title: const Text('自動バックアップ'),
                  subtitle: Text(lb == null ? 'まだバックアップしていません' : '最終バックアップ: ${_fmt(lb)}'),
                  value: drive.autoBackup,
                  onChanged: (v) => drive.autoBackup = v,
                ),
                ListTile(
                  leading: const Icon(Icons.cloud_upload_outlined),
                  title: const Text('今すぐバックアップ'),
                  subtitle: Text(drive.syncing
                      ? drive.status
                      : drive.dirty
                          ? '未バックアップの変更があります'
                          : 'すべてバックアップ済み'),
                  onTap: busy
                      ? null
                      : () async {
                          final ok = await drive.backup(repo, force: true);
                          _snack(ok ? 'バックアップしました' : (drive.lastError ?? '失敗しました'), error: !ok);
                        },
                ),
              ],
              ListTile(
                leading: const Icon(Icons.cloud_download_outlined),
                title: const Text('Googleドライブから復元'),
                subtitle: const Text('別端末のバックアップをこの端末に読み込みます'),
                onTap: busy ? null : _restore,
              ),
              if (drive.lastError != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(drive.lastError!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                ),
              const Divider(),
              _header('データ'),
              ListTile(
                leading: const Icon(Icons.archive_outlined),
                title: const Text('移行データ(zip)を取り込む'),
                subtitle: const Text('「日常」から変換した移行パック、またはこのアプリのzipバックアップ'),
                onTap: busy ? null : _importZip,
              ),
              ListTile(
                leading: const Icon(Icons.ios_share),
                title: const Text('zipでエクスポート'),
                subtitle: const Text('日記と写真をまとめて共有・保存'),
                onTap: busy ? null : _exportZip,
              ),
              ListTile(
                leading: const Icon(Icons.text_snippet_outlined),
                title: const Text('テキストでエクスポート'),
                subtitle: const Text('「日常」と同じ形式のテキストファイル'),
                onTap: busy ? null : _exportText,
              ),
              const Divider(),
              _header('情報'),
              ListTile(
                leading: const Icon(Icons.info_outline),
                title: Text('日記 ${repo.count}件 / 写真 ${repo.entries.fold<int>(0, (s, e) => s + e.images.length)}枚'),
                subtitle: Text(kIsWeb ? 'Web プレビュー版' : '日々の記録帳 v1.0'),
              ),
              ListTile(
                leading: const Icon(Icons.delete_forever_outlined, color: Colors.red),
                title: const Text('端末内の全データを削除', style: TextStyle(color: Colors.red)),
                onTap: busy ? null : _deleteAll,
              ),
              const SizedBox(height: 40),
            ],
          ),
          if (_progress != null)
            Container(
              color: Colors.black38,
              alignment: Alignment.center,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 16),
                    Text(_progress!),
                  ]),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _header(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Text(t, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.primaryDark)),
      );

  String _fmt(DateTime d) =>
      '${d.year}/${d.month}/${d.day} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}
