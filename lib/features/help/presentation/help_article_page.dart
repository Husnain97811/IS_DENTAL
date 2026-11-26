import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sizer/sizer.dart';
import 'package:is_dental/core/constants/views.dart';

import '../data/help_models.dart';
import '../data/help_repository.dart';
import 'help_screens.dart';
import 'help_support.dart';
import 'help_video_player.dart';

/// Opens one help article full-screen, like a short blog post:
/// the video on top, then the steps with pictures, and more help for the
/// same screen at the side.
Future<void> openHelpArticle(BuildContext context, HelpArticle article) =>
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close help',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (_, __, ___) => _HelpArticlePage(first: article),
      transitionBuilder: (_, anim, __, child) => FadeTransition(
        opacity: anim,
        child: ScaleTransition(
          scale: Tween(
            begin: .985,
            end: 1.0,
          ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
          child: child,
        ),
      ),
    );

class _HelpArticlePage extends ConsumerStatefulWidget {
  const _HelpArticlePage({required this.first});
  final HelpArticle first;
  @override
  ConsumerState<_HelpArticlePage> createState() => _HelpArticlePageState();
}

class _HelpArticlePageState extends ConsumerState<_HelpArticlePage> {
  late HelpArticle _a = widget.first;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _open(HelpArticle a) {
    setState(() => _a = a);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final d = context.dent;
    final library = ref.watch(helpLibraryProvider).value;
    final all = visibleHelp(ref, library?.articles ?? const []);
    // the newest copy of this article, if help updated while it was open
    final a = all.firstWhere((x) => x.id == _a.id, orElse: () => _a);
    final related = [
      for (final x in all)
        if (x.screen == a.screen && x.id != a.id) x,
    ];
    final screen = helpScreenLabel(a.screen);
    final wide = 100.w >= 1000;

    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (a.hasVideo) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: HelpVideoPlayer(key: ValueKey(a.id), articleId: a.id),
            ),
          ),
          const SizedBox(height: 22),
        ],
        Text(
          a.title,
          style: TextStyle(
            fontFamily: AppFonts.display,
            color: d.text1,
            fontSize: 17.sp,
            fontWeight: FontWeight.w700,
            height: 1.25,
          ),
        ),
        if (a.summary.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            a.summary,
            style: TextStyle(color: d.text3, fontSize: 11.5.sp, height: 1.45),
          ),
        ],
        const SizedBox(height: 22),
        for (var i = 0; i < a.steps.length; i++) _step(d, i + 1, a.steps[i]),
        if (a.steps.isEmpty && !a.hasVideo)
          Text(
            'This article has no steps yet.',
            style: TextStyle(color: d.text4, fontSize: 10.5.sp),
          ),
        if (!wide) ...[
          const SizedBox(height: 24),
          _side(d, a, related, screen),
        ],
      ],
    );

    return Material(
      color: d.canvas,
      child: SafeArea(
        child: Column(
          children: [
            // ── top bar ──
            Container(
              height: 64,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: d.surface,
                border: Border(bottom: BorderSide(color: d.line)),
              ),
              child: Row(
                children: [
                  TextButton.icon(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back_rounded, size: 20),
                    label: Text('Back', style: TextStyle(fontSize: 11.sp)),
                  ),
                  const SizedBox(width: 10),
                  Icon(helpScreenIcon(a.screen), size: 18, color: d.text4),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Help · $screen',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: d.text3, fontSize: 10.5.sp),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: d.text3),
                  ),
                ],
              ),
            ),
            // ── the article ──
            Expanded(
              child: SingleChildScrollView(
                controller: _scroll,
                padding: EdgeInsets.symmetric(
                  horizontal: (4.w).clamp(16.0, 48.0),
                  vertical: 28,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1180),
                    child: wide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: main),
                              const SizedBox(width: 36),
                              SizedBox(
                                width: 320,
                                child: _side(d, a, related, screen),
                              ),
                            ],
                          )
                        : main,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _step(DentColors d, int n, HelpStep s) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: d.ice.withValues(alpha: .14),
            shape: BoxShape.circle,
          ),
          child: Text(
            '$n',
            style: TextStyle(
              color: d.ice,
              fontWeight: FontWeight.w700,
              fontSize: 10.5.sp,
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (s.text.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    s.text,
                    style: TextStyle(
                      color: d.text1,
                      fontSize: 11.5.sp,
                      height: 1.5,
                    ),
                  ),
                ),
              if (s.image != null) ...[
                const SizedBox(height: 12),
                HelpImage(path: s.image!),
              ],
            ],
          ),
        ),
      ],
    ),
  );

  Widget _side(
    DentColors d,
    HelpArticle a,
    List<HelpArticle> related,
    String screen,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (related.isNotEmpty)
        Container(
          decoration: BoxDecoration(
            color: d.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: d.line),
          ),
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                child: Text(
                  'MORE ON ${screen.toUpperCase()}',
                  style: TextStyle(
                    color: d.text4,
                    fontSize: 8.5.sp,
                    fontWeight: FontWeight.w700,
                    letterSpacing: .6,
                  ),
                ),
              ),
              for (final r in related.take(8))
                InkWell(
                  onTap: () => _open(r),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          r.hasVideo
                              ? Icons.play_circle_outline_rounded
                              : Icons.article_outlined,
                          size: 18,
                          color: d.ice,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            r.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: d.text1, fontSize: 10.5.sp),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      if (helpWhatsAppEnabled) ...[
        if (related.isNotEmpty) const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: d.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: d.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Didn\'t solve it?',
                style: TextStyle(
                  color: d.text1,
                  fontSize: 11.sp,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Message Inover Studio — your clinic details are filled in for you.',
                style: TextStyle(color: d.text3, fontSize: 9.5.sp, height: 1.4),
              ),
              const SizedBox(height: 12),
              HelpWhatsAppButton(
                screenLabel: screen,
                article: a.title,
                expand: true,
              ),
            ],
          ),
        ),
      ],
    ],
  );
}

/// A step picture saved on this computer. Click to see it large.
class HelpImage extends ConsumerStatefulWidget {
  const HelpImage({super.key, required this.path});
  final String path;
  @override
  ConsumerState<HelpImage> createState() => _HelpImageState();
}

class _HelpImageState extends ConsumerState<HelpImage> {
  late Future<File> _file = ref
      .read(helpRepositoryProvider)
      .imageFile(widget.path);

  @override
  void didUpdateWidget(covariant HelpImage old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) {
      _file = ref.read(helpRepositoryProvider).imageFile(widget.path);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = context.dent;
    return FutureBuilder<File>(
      future: _file,
      builder: (context, snap) {
        final f = snap.data;
        if (f == null) return const SizedBox(height: 40);
        if (!f.existsSync()) {
          return Container(
            height: 90,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: d.surface2,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: d.line),
            ),
            child: Text(
              'Picture not downloaded yet — it arrives with the next help update.',
              textAlign: TextAlign.center,
              style: TextStyle(color: d.text4, fontSize: 9.5.sp),
            ),
          );
        }
        final img = ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.file(f, fit: BoxFit.contain, gaplessPlayback: true),
        );
        return MouseRegion(
          cursor: SystemMouseCursors.zoomIn,
          child: GestureDetector(
            onTap: () => showDialog<void>(
              context: context,
              builder: (ctx) => Dialog(
                backgroundColor: Colors.black,
                insetPadding: const EdgeInsets.all(24),
                child: Stack(
                  children: [
                    InteractiveViewer(
                      maxScale: 4,
                      child: Center(child: Image.file(f)),
                    ),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            child: Container(
              constraints: const BoxConstraints(maxHeight: 460),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: d.line),
              ),
              child: img,
            ),
          ),
        );
      },
    );
  }
}
