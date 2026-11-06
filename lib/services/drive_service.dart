import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:hive_flutter/hive_flutter.dart';
import 'package:http/http.dart' as http;

import '../models/diary_entry.dart';
import 'diary_repository.dart';
import 'gsi_http_client.dart';
import 'image_store.dart';

/// Google Drive backup.
///
/// Layout on Drive (visible to the user in the Drive app):
///   日々の記録帳/
///     entries.json          all entries (overwritten on every save)
///     images/name.jpg     every photo, uploaded once
class DriveService extends ChangeNotifier {
  static const rootFolderName = '日々の記録帳';
  static const entriesFileName = 'entries.json';
  static const imagesFolderName = 'images';

  final GoogleSignIn _gsi = GoogleSignIn(scopes: const [drive.DriveApi.driveFileScope]);
  GoogleSignInAccount? account;
  drive.DriveApi? _api;
  String? _rootId;
  String? _imagesId;
  late Box _settings;

  bool syncing = false;
  String status = '';
  String? lastError;
  DateTime? get lastBackup {
    final v = _settings.get('lastBackup');
    return v is String ? DateTime.tryParse(v) : null;
  }

  bool get autoBackup => _settings.get('autoBackup', defaultValue: true) as bool;
  set autoBackup(bool v) {
    _settings.put('autoBackup', v);
    notifyListeners();
  }

  bool get signedIn => account != null;
  bool get configured => true;

  Set<String> get _uploaded =>
      ((_settings.get('uploadedImages') as List?) ?? const []).map((e) => e.toString()).toSet();
  Future<void> _setUploaded(Set<String> s) => _settings.put('uploadedImages', s.toList());

  bool get dirty => _settings.get('dirty', defaultValue: false) as bool;
  Future<void> _setDirty(bool v) => _settings.put('dirty', v);

  Future<void> init() async {
    _settings = await Hive.openBox('settings');
    _gsi.onCurrentUserChanged.listen((acc) {
      account = acc;
      _api = null;
      _rootId = null;
      _imagesId = null;
      notifyListeners();
    });
    try {
      account = await _gsi.signInSilently();
    } catch (e) {
      lastError = e.toString();
    }
    notifyListeners();
  }

  Future<bool> signIn() async {
    lastError = null;
    try {
      account = await _gsi.signIn();
      if (account != null && kIsWeb) {
        // On web, scopes have to be granted explicitly.
        final ok = await _gsi.requestScopes(const [drive.DriveApi.driveFileScope]);
        if (!ok) {
          lastError = 'Googleドライブへのアクセスが許可されませんでした';
        }
      }
    } catch (e) {
      lastError = _friendly(e);
    }
    notifyListeners();
    return account != null;
  }

  Future<void> signOut() async {
    await _gsi.disconnect().catchError((_) => null);
    await _gsi.signOut();
    account = null;
    _api = null;
    _rootId = null;
    _imagesId = null;
    notifyListeners();
  }

  Future<drive.DriveApi> _client() async {
    if (_api != null) return _api!;
    if (account == null) throw Exception('Googleにログインしていません');
    final http.Client c = GsiHttpClient(_gsi);
    _api = drive.DriveApi(c);
    return _api!;
  }

  String _esc(String s) => s.replaceAll("'", "\\'");

  Future<String?> _findChild(drive.DriveApi api, String parent, String name, {bool folder = false}) async {
    final mime = folder ? " and mimeType='application/vnd.google-apps.folder'" : '';
    final res = await api.files.list(
      q: "name='${_esc(name)}' and '$parent' in parents and trashed=false$mime",
      spaces: 'drive',
      $fields: 'files(id,name)',
      pageSize: 5,
    );
    if (res.files == null || res.files!.isEmpty) return null;
    return res.files!.first.id;
  }

  Future<String> _ensureFolder(drive.DriveApi api, String parent, String name) async {
    final found = await _findChild(api, parent, name, folder: true);
    if (found != null) return found;
    final f = drive.File()
      ..name = name
      ..mimeType = 'application/vnd.google-apps.folder'
      ..parents = [parent];
    final created = await api.files.create(f, $fields: 'id');
    return created.id!;
  }

  Future<void> _ensureFolders() async {
    if (_rootId != null && _imagesId != null) return;
    final api = await _client();
    _rootId = await _ensureFolder(api, 'root', rootFolderName);
    _imagesId = await _ensureFolder(api, _rootId!, imagesFolderName);
  }

  Future<void> _uploadBytes(drive.DriveApi api, String parent, String name, Uint8List bytes, String mime) async {
    final existing = await _findChild(api, parent, name);
    final media = drive.Media(Stream.value(bytes), bytes.length, contentType: mime);
    if (existing != null) {
      await api.files.update(drive.File(), existing, uploadMedia: media);
    } else {
      final f = drive.File()
        ..name = name
        ..parents = [parent];
      await api.files.create(f, uploadMedia: media, $fields: 'id');
    }
  }

  Future<Uint8List> _download(drive.DriveApi api, String id) async {
    final media = await api.files.get(id, downloadOptions: drive.DownloadOptions.fullMedia) as drive.Media;
    final chunks = <int>[];
    await for (final c in media.stream) {
      chunks.addAll(c);
    }
    return Uint8List.fromList(chunks);
  }

  Future<Map<String, String>> _listFolder(drive.DriveApi api, String folderId) async {
    final out = <String, String>{};
    String? token;
    do {
      final res = await api.files.list(
        q: "'$folderId' in parents and trashed=false",
        spaces: 'drive',
        $fields: 'nextPageToken,files(id,name)',
        pageSize: 1000,
        pageToken: token,
      );
      for (final f in res.files ?? const <drive.File>[]) {
        if (f.name != null && f.id != null) out[f.name!] = f.id!;
      }
      token = res.nextPageToken;
    } while (token != null);
    return out;
  }

  Uint8List _entriesJson(DiaryRepository repo) {
    final data = {
      'app': 'hibi_diary',
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'entries': repo.entries.map((e) => e.toJson()).toList(),
    };
    return Uint8List.fromList(utf8.encode(const JsonEncoder.withIndent(' ').convert(data)));
  }

  /// Called after every save. Marks dirty and tries to sync if signed in.
  Future<void> onEntrySaved(DiaryRepository repo) async {
    await _setDirty(true);
    if (!autoBackup || !signedIn) return;
    unawaited(backup(repo));
  }

  /// Upload entries.json and any image not yet uploaded.
  Future<bool> backup(DiaryRepository repo, {bool force = false}) async {
    if (syncing) return false;
    if (!signedIn) {
      lastError = 'Googleにログインしていません';
      notifyListeners();
      return false;
    }
    syncing = true;
    lastError = null;
    status = '準備中…';
    notifyListeners();
    try {
      final api = await _client();
      await _ensureFolders();

      // images
      final uploaded = _uploaded;
      final needed = <String>{};
      for (final e in repo.entries) {
        needed.addAll(e.images);
      }
      var missing = needed.where((n) => !uploaded.contains(n)).toList();
      if (force || missing.length > 20) {
        // re-sync with what actually exists on Drive
        final remote = await _listFolder(api, _imagesId!);
        uploaded
          ..clear()
          ..addAll(remote.keys.where(needed.contains));
        missing = needed.where((n) => !uploaded.contains(n)).toList();
      }
      var i = 0;
      for (final name in missing) {
        i++;
        status = '写真をアップロード中 $i/${missing.length}';
        notifyListeners();
        final bytes = await ImageStore.instance.read(name);
        if (bytes == null) continue;
        await _uploadBytes(api, _imagesId!, name, bytes, _mimeFor(name));
        uploaded.add(name);
        if (i % 10 == 0) await _setUploaded(uploaded);
      }
      await _setUploaded(uploaded);

      status = '日記データをアップロード中…';
      notifyListeners();
      await _uploadBytes(api, _rootId!, entriesFileName, _entriesJson(repo), 'application/json');

      await _settings.put('lastBackup', DateTime.now().toIso8601String());
      await _setDirty(false);
      status = '';
      return true;
    } catch (e) {
      lastError = _friendly(e);
      status = '';
      return false;
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  /// Download entries.json and all images that are not present locally.
  Future<int> restore(DiaryRepository repo, {void Function(String)? onProgress}) async {
    if (syncing) return 0;
    syncing = true;
    lastError = null;
    status = 'バックアップを探しています…';
    notifyListeners();
    try {
      final api = await _client();
      final rootId = await _findChild(api, 'root', rootFolderName, folder: true);
      if (rootId == null) throw Exception('Googleドライブに「$rootFolderName」フォルダが見つかりません');
      final entriesId = await _findChild(api, rootId, entriesFileName);
      if (entriesId == null) throw Exception('entries.json が見つかりません');
      status = '日記データをダウンロード中…';
      notifyListeners();
      final bytes = await _download(api, entriesId);
      final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      final list = (json['entries'] as List).map((e) => DiaryEntry.fromJson(e as Map<String, dynamic>)).toList();
      final changed = await repo.putAll(list);

      final imagesId = await _findChild(api, rootId, imagesFolderName, folder: true);
      if (imagesId != null) {
        final remote = await _listFolder(api, imagesId);
        final needed = <String>{};
        for (final e in repo.entries) {
          needed.addAll(e.images);
        }
        final toGet = <String>[];
        for (final n in needed) {
          if (remote.containsKey(n) && !await ImageStore.instance.exists(n)) toGet.add(n);
        }
        var i = 0;
        for (final n in toGet) {
          i++;
          status = '写真をダウンロード中 $i/${toGet.length}';
          notifyListeners();
          final b = await _download(api, remote[n]!);
          await ImageStore.instance.write(n, b);
        }
        final uploaded = _uploaded..addAll(remote.keys.where(needed.contains));
        await _setUploaded(uploaded);
      }
      _rootId = rootId;
      _imagesId = imagesId;
      await _settings.put('lastBackup', DateTime.now().toIso8601String());
      status = '';
      return changed;
    } catch (e) {
      lastError = _friendly(e);
      status = '';
      rethrow;
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  String _mimeFor(String name) {
    final l = name.toLowerCase();
    if (l.endsWith('.png')) return 'image/png';
    if (l.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  String _friendly(Object e) {
    final s = e.toString();
    if (s.contains('popup_closed') || s.contains('sign_in_canceled')) return 'ログインがキャンセルされました';
    if (s.contains('network_error') || s.contains('SocketException')) return 'ネットワークに接続できません';
    if (s.contains('ApiException: 10') || s.contains('DEVELOPER_ERROR')) {
      return 'Googleログインの設定エラー(code 10)。Google Cloud ConsoleのOAuthクライアントに、このアプリのパッケージ名とSHA-1が登録されていません。';
    }
    if (s.contains('ApiException: 12501') || s.contains('ApiException: 12500')) {
      return 'Googleログインがキャンセルまたは失敗しました(12500/12501)。OAuth同意画面にテストユーザーとして自分のアカウントを追加しているか確認してください。';
    }
    if (s.contains('invalid_token') || s.contains('Access was denied')) {
      return 'Googleの認証が期限切れになりました。もう一度「今すぐバックアップ」を押してください(続きから再開します)。';
    }
    if (s.contains('ApiRequestError') || s.contains('401') || s.contains('403')) {
      return 'Googleドライブの認証エラー。設定からログインし直してください。($s)';
    }
    return s.replaceFirst('Exception: ', '');
  }
}
