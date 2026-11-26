import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:is_dental/core/db/app_database.dart';

import 'help_models.dart';

/// Downloads help from the `help-feed` Edge Function and keeps it on this
/// computer.
///
/// • Articles are saved in the app's ENCRYPTED database (AppSettings), so no
///   new table, no migration, and nothing touches sync or restore.
/// • Pictures are saved once in the app-support folder (`help_images/`).
/// • Videos are never saved: `videoLink` asks for a 15-minute link when
///   someone presses play.
/// • Every call sends this computer's signed licence; the server refuses
///   anything that isn't genuine and current.
class HelpRepository {
  HelpRepository(this._db);
  final AppDatabase _db;

  static const _fn = 'help-feed';
  static const _kLicence = 'license_blob'; // written by LicenseService
  static const _kCache = 'help_cache_v1';
  static const _kCursor = 'help_cursor_v1';
  static const _kSyncedAt = 'help_synced_at';
  static const _maxImageBytes = 5 * 1024 * 1024;

  // ── saved copy ──

  Future<List<HelpArticle>> cached() async {
    final raw = await _db.getSetting(_kCache);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      return _sorted([
        for (final m in list)
          if (m is Map) HelpArticle.fromJson(m),
      ]);
    } catch (_) {
      return const []; // a damaged copy is simply downloaded again
    }
  }

  Future<DateTime?> lastSynced() async =>
      DateTime.tryParse(await _db.getSetting(_kSyncedAt) ?? '');

  static List<HelpArticle> _sorted(Iterable<HelpArticle> all) =>
      all.where((a) => a.isValid).toList()..sort((a, b) {
        final s = a.screen.compareTo(b.screen);
        if (s != 0) return s;
        final o = a.sort.compareTo(b.sort);
        return o != 0 ? o : a.title.compareTo(b.title);
      });

  // ── server ──

  Future<Map<String, dynamic>> _call(Map<String, dynamic> body) async {
    final licence = await _db.getSetting(_kLicence);
    if (licence == null || licence.isEmpty) throw const HelpError('no_licence');
    try {
      final res = await Supabase.instance.client.functions.invoke(
        _fn,
        body: {'licence': licence, ...body},
      );
      final data = res.data;
      if (data is Map && data['ok'] == true) {
        return data.cast<String, dynamic>();
      }
      throw HelpError(data is Map ? '${data['error'] ?? 'server'}' : 'server');
    } on HelpError {
      rethrow;
    } on FunctionException catch (e) {
      final d = e.details;
      throw HelpError(d is Map ? '${d['error'] ?? 'server'}' : 'server');
    } catch (_) {
      throw const HelpError('offline');
    }
  }

  /// Brings the saved help up to date and returns the full list.
  ///
  /// Only what changed since the last download comes over the wire. Articles
  /// that were unpublished or deleted on the server disappear here too.
  Future<List<HelpArticle>> sync() async {
    final saved = await cached();

    // A picture missing on disk (deleted, failed earlier) → download
    // everything once more. Help is small, so this stays cheap.
    var cursor = await _db.getSetting(_kCursor);
    for (final a in saved) {
      for (final p in a.imagePaths) {
        if (!await (await imageFile(p)).exists()) cursor = null;
      }
    }

    final r = await _call({
      'since': (cursor == null || cursor.isEmpty) ? null : cursor,
    });

    final byId = {for (final a in saved) a.id: a};
    final changed = r['articles'];
    for (final m in changed is List ? changed : const []) {
      if (m is! Map) continue;
      final a = HelpArticle.fromJson(m);
      if (a.isValid) byId[a.id] = a;
    }
    final ids = r['ids'];
    if (ids is List) {
      final live = {for (final id in ids) '$id'};
      byId.removeWhere((id, _) => !live.contains(id));
    }
    final list = _sorted(byId.values);
    await _db.setSetting(
      _kCache,
      jsonEncode([for (final a in list) a.toJson()]),
    );

    final images = r['images'];
    final picturesOk = images is Map ? await _saveImages(images) : true;

    // Move the cursor only when everything arrived; otherwise the next
    // sync asks for the same articles (and their pictures) again.
    final next = r['cursor'];
    if (picturesOk && next is String && next.isNotEmpty) {
      await _db.setSetting(_kCursor, next);
    }
    await _db.setSetting(_kSyncedAt, DateTime.now().toIso8601String());
    await _pruneImages(list);
    return list;
  }

  /// A private link for this article's video. It stops working after
  /// about 15 minutes — ask again (and resume) if it runs out.
  Future<({String url, DateTime expiresAt})> videoLink(String articleId) async {
    final r = await _call({'video': articleId});
    final url = r['url'];
    final secs = (r['expires_in'] as num?)?.toInt() ?? 900;
    if (url is! String || !url.startsWith('https://')) {
      throw const HelpError('no_video');
    }
    return (
      url: url,
      // a little early, so the player never starts on a dying link
      expiresAt: DateTime.now().add(Duration(seconds: secs - 60)),
    );
  }

  // ── pictures ──

  Future<Directory> imageDir() async {
    final base = await getApplicationSupportDirectory();
    return Directory('${base.path}${Platform.pathSeparator}help_images');
  }

  /// Where a picture is (or will be) saved. Only call with a cleaned path.
  Future<File> imageFile(String path) async {
    final dir = await imageDir();
    final rel = path.replaceAll('/', Platform.pathSeparator);
    return File('${dir.path}${Platform.pathSeparator}$rel');
  }

  /// Returns false if any picture failed (it will be tried again next time).
  Future<bool> _saveImages(Map images) async {
    var allOk = true;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      for (final e in images.entries) {
        final path = cleanHelpImagePath(e.key);
        final url = e.value;
        if (path == null || url is! String || !url.startsWith('https://')) {
          continue;
        }
        try {
          final req = await client.getUrl(Uri.parse(url));
          final res = await req.close().timeout(const Duration(seconds: 30));
          if (res.statusCode != 200) {
            await res.drain<void>();
            allOk = false;
            continue;
          }
          final bytes = await consolidateHttpClientResponseBytes(res);
          if (bytes.isEmpty || bytes.length > _maxImageBytes) {
            allOk = false;
            continue;
          }
          final file = await imageFile(path);
          await file.parent.create(recursive: true);
          // write next to it first, so a cut-off download never leaves
          // half a picture behind
          final part = File('${file.path}.part');
          await part.writeAsBytes(bytes, flush: true);
          if (await file.exists()) await file.delete();
          await part.rename(file.path);
        } catch (_) {
          allOk = false;
        }
      }
    } finally {
      client.close(force: true);
    }
    return allOk;
  }

  /// Deletes saved pictures no article uses any more. Only ever touches
  /// files inside `help_images/`.
  Future<void> _pruneImages(List<HelpArticle> list) async {
    try {
      final dir = await imageDir();
      if (!await dir.exists()) return;
      final keep = <String>{
        for (final a in list)
          for (final p in a.imagePaths) (await imageFile(p)).path,
      };
      await for (final f in dir.list(recursive: true, followLinks: false)) {
        if (f is File && !keep.contains(f.path)) await f.delete();
      }
    } catch (_) {
      // tidy-up only; never worth an error
    }
  }
}

final helpRepositoryProvider = Provider<HelpRepository>(
  (ref) => HelpRepository(ref.read(appDatabaseProvider)),
);

/// The help library: the saved copy straight away, then a background update.
/// Lives for the whole session (not auto-disposed) so the panel opens instantly.
final helpLibraryProvider =
    AsyncNotifierProvider<HelpLibraryNotifier, HelpLibrary>(
      HelpLibraryNotifier.new,
    );

class HelpLibraryNotifier extends AsyncNotifier<HelpLibrary> {
  static const _minGap = Duration(minutes: 15);
  Future<void>? _running;
  DateTime? _lastTry;

  @override
  Future<HelpLibrary> build() async {
    final repo = ref.read(helpRepositoryProvider);
    final saved = HelpLibrary(
      articles: await repo.cached(),
      syncedAt: await repo.lastSynced(),
    );
    Future.microtask(syncNow);
    return saved;
  }

  /// Updates help from the server. Called at start-up and whenever the help
  /// panel opens; at most once every 15 minutes unless [force] (the panel's
  /// "Check for new help" button). Never throws — problems land in `error`.
  Future<void> syncNow({bool force = false}) {
    final running = _running;
    if (running != null) return running;
    final last = _lastTry;
    if (!force && last != null && DateTime.now().difference(last) < _minGap) {
      return Future.value();
    }
    _lastTry = DateTime.now();
    final job = _sync();
    _running = job;
    return job.whenComplete(() => _running = null);
  }

  Future<void> _sync() async {
    final repo = ref.read(helpRepositoryProvider);
    HelpLibrary before;
    try {
      before = await future; // the saved copy, once build() has finished
    } catch (_) {
      before = const HelpLibrary();
    }
    if (!ref.mounted) return;
    state = AsyncData(before.copyWith(syncing: true));
    try {
      final list = await repo.sync();
      if (kDebugMode) debugPrint('[help] up to date · ${list.length} articles');
      if (!ref.mounted) return;
      state = AsyncData(HelpLibrary(articles: list, syncedAt: DateTime.now()));
    } on HelpError catch (e) {
      if (kDebugMode) debugPrint('[help] not updated · ${e.code}');
      if (!ref.mounted) return;
      state = AsyncData(before.copyWith(syncing: false, error: e));
    } catch (_) {
      if (!ref.mounted) return;
      state = AsyncData(
        before.copyWith(syncing: false, error: const HelpError('server')),
      );
    }
  }
}
