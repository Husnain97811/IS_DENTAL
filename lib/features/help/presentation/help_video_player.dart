import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:is_dental/core/constants/views.dart';

import '../data/help_models.dart';
import '../data/help_repository.dart';

/// Plays one help video INSIDE DentOS.
///
/// The video is a private file. When this widget opens it asks `help-feed`
/// for a link that works for 15 minutes; if the link runs out (a long pause),
/// the page asks again and carries on from the same second.
///
/// The player is our own tiny HTML page: no download button, no right-click
/// menu, no picture-in-picture, no way to navigate anywhere else. It is only
/// created while an article with a video is open, and closed when it leaves.
class HelpVideoPlayer extends ConsumerStatefulWidget {
  const HelpVideoPlayer({super.key, required this.articleId});
  final String articleId;

  @override
  ConsumerState<HelpVideoPlayer> createState() => _HelpVideoPlayerState();
}

/// One shared Edge-engine profile for every help video (Windows). Kept in the
/// app's own folder — the default next to the .exe isn't writable in
/// Program Files.
Future<WebViewEnvironment?>? _envFuture;
Future<WebViewEnvironment?> _environment() => _envFuture ??= () async {
  if (!Platform.isWindows) return null;
  final version = await WebViewEnvironment.getAvailableVersion();
  if (version == null) throw const _NoEngine();
  final base = await getApplicationSupportDirectory();
  return WebViewEnvironment.create(
    settings: WebViewEnvironmentSettings(
      userDataFolder: '${base.path}${Platform.pathSeparator}help_player',
    ),
  );
}();

class _NoEngine implements Exception {
  const _NoEngine();
}

class _HelpVideoPlayerState extends ConsumerState<HelpVideoPlayer> {
  WebViewEnvironment? _env;
  String? _html;
  String? _error;
  bool _noEngine = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    setState(() {
      _error = null;
      _html = null;
    });
    final repo = ref.read(helpRepositoryProvider);
    WebViewEnvironment? env;
    try {
      env = await _environment();
    } on _NoEngine {
      _envFuture = null; // installed later? try again next time
      if (mounted) setState(() => _noEngine = true);
      return;
    } catch (_) {
      _envFuture = null;
      if (mounted) setState(() => _error = "The video player couldn't start.");
      return;
    }
    try {
      final link = await repo.videoLink(widget.articleId);
      if (!mounted) return;
      setState(() {
        _env = env;
        _html = _page(link.url);
      });
    } on HelpError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = "The video couldn't start.");
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = context.dent;
    Widget message(IconData icon, String text, {bool retry = false}) =>
        Container(
          color: const Color(0xFF0B1220),
          alignment: Alignment.center,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white70, size: 34),
              const SizedBox(height: 12),
              Text(
                text,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  height: 1.4,
                ),
              ),
              if (retry) ...[
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: _start,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white38),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Try again'),
                ),
              ],
            ],
          ),
        );

    if (_noEngine) {
      return message(
        Icons.extension_off_rounded,
        'Videos need Microsoft Edge WebView2, which is missing on this computer.\n'
        'The written steps below show the same thing. Install "WebView2 Runtime" '
        'from Microsoft, or WhatsApp us.',
      );
    }
    if (_error != null) {
      return message(Icons.videocam_off_rounded, _error!, retry: true);
    }
    final html = _html;
    if (html == null) {
      return Container(
        color: const Color(0xFF0B1220),
        alignment: Alignment.center,
        child: SizedBox(
          width: 26,
          height: 26,
          child: CircularProgressIndicator(strokeWidth: 2.5, color: d.ice),
        ),
      );
    }

    return InAppWebView(
      webViewEnvironment: _env,
      initialData: InAppWebViewInitialData(
        data: html,
        baseUrl: WebUri('https://help.dentos.local/'),
      ),
      initialSettings: InAppWebViewSettings(
        isInspectable: kDebugMode,
        transparentBackground: false,
        supportZoom: false,
        disableContextMenu: true,
        allowsInlineMediaPlayback: true,
        mediaPlaybackRequiresUserGesture: false,
        javaScriptCanOpenWindowsAutomatically: false,
        supportMultipleWindows: false,
        useShouldOverrideUrlLoading: true,
      ),
      onWebViewCreated: (c) {
        // the page asks for a fresh link when the old one has run out
        c.addJavaScriptHandler(
          handlerName: 'freshLink',
          callback: (_) async {
            try {
              final link = await ref
                  .read(helpRepositoryProvider)
                  .videoLink(widget.articleId);
              return link.url;
            } catch (_) {
              return null;
            }
          },
        );
      },
      // stay on our page: no links, no YouTube-style "open elsewhere"
      shouldOverrideUrlLoading: (c, action) async {
        final url = action.request.url?.toString() ?? '';
        final ours =
            url.startsWith('https://help.dentos.local') ||
            url == 'about:blank' ||
            url.startsWith('data:');
        return ours
            ? NavigationActionPolicy.ALLOW
            : NavigationActionPolicy.CANCEL;
      },
      onCreateWindow: (c, action) async => false, // never open new windows
    );
  }

  /// Our own player page. The link is only ever inside this page.
  static String _page(String url) =>
      '''
<!doctype html>
<html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<style>
  html,body{margin:0;height:100%;background:#000;overflow:hidden;user-select:none;-webkit-user-select:none}
  video{width:100%;height:100%;object-fit:contain;background:#000;outline:none}
</style></head>
<body>
<video id="v" controls playsinline preload="metadata"
  controlsList="nodownload noremoteplayback" disablePictureInPicture disableRemotePlayback></video>
<script>
  const v = document.getElementById('v');
  document.addEventListener('contextmenu', e => e.preventDefault(), true);
  document.addEventListener('dragstart', e => e.preventDefault(), true);
  document.addEventListener('keydown', e => {
    const k = (e.key || '').toLowerCase();
    if ((e.ctrlKey || e.metaKey) && ['s','p','u','o'].includes(k)) e.preventDefault();
    if (k === 'f12' || ((e.ctrlKey || e.metaKey) && e.shiftKey && ['i','j','c'].includes(k))) e.preventDefault();
  }, true);
  v.src = ${jsonEncode(url)};
  let tries = 0, asking = false;
  async function fresh() {
    if (asking || tries >= 3) return;
    asking = true; tries++;
    const t = v.currentTime || 0, wasPlaying = !v.paused;
    try {
      const u = await window.flutter_inappwebview.callHandler('freshLink');
      if (u) {
        v.addEventListener('loadedmetadata', () => {
          v.currentTime = t;
          if (wasPlaying) v.play();
        }, { once: true });
        v.src = u;
      }
    } catch (_) {}
    asking = false;
  }
  v.addEventListener('error', fresh);
  v.addEventListener('playing', () => { tries = 0; });
</script>
</body></html>
''';
}
