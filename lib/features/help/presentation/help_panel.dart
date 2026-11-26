import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sizer/sizer.dart';
import 'package:is_dental/core/constants/views.dart';

import '../data/help_models.dart';
import '../data/help_repository.dart';
import '../domain/help_search.dart';
import 'help_article_page.dart';
import 'help_screens.dart';
import 'help_support.dart';

bool _helpOpen = false;

/// Opens the help panel from the right, showing help for [route] first.
/// The search box searches ALL help. Does nothing if it is already open.
Future<void> openHelp(BuildContext context, {required String route}) async {
  if (_helpOpen) return;
  _helpOpen = true;
  try {
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close help',
      barrierColor: Colors.black26,
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, __, ___) => Align(
        alignment: Alignment.centerRight,
        child: _HelpPanel(route: route),
      ),
      transitionBuilder: (_, anim, __, child) => SlideTransition(
        position: Tween(
          begin: const Offset(1, 0),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
        child: child,
      ),
    );
  } finally {
    _helpOpen = false;
  }
}

class _HelpPanel extends ConsumerStatefulWidget {
  const _HelpPanel({required this.route});
  final String route;
  @override
  ConsumerState<_HelpPanel> createState() => _HelpPanelState();
}

class _HelpPanelState extends ConsumerState<_HelpPanel> {
  final _search = TextEditingController();
  String _q = '';
  String? _openScreen; // expanded group under "All topics"

  @override
  void initState() {
    super.initState();
    // look for new help (at most every 15 minutes)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(helpLibraryProvider.notifier).syncNow();
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String get _screen => helpScreenFor(widget.route);

  @override
  Widget build(BuildContext context) {
    final d = context.dent;
    final async = ref.watch(helpLibraryProvider);
    final lib = async.value ?? const HelpLibrary();
    final all = visibleHelp(ref, lib.articles);
    final screenLabel = helpScreenLabel(_screen);
    final hits = _q.trim().isEmpty
        ? const <HelpHit>[]
        : searchHelp(all, _q, preferScreen: _screen);
    final width = (30.w).clamp(420.0, 560.0);

    return Material(
      color: d.surface,
      elevation: 24,
      shadowColor: Colors.black45,
      child: SizedBox(
        width: width,
        height: double.infinity,
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── header ──
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 12, 12),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: d.ice.withValues(alpha: .13),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(
                        Icons.support_rounded,
                        color: d.ice,
                        size: 21,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Help',
                            style: TextStyle(
                              fontFamily: AppFonts.display,
                              color: d.text1,
                              fontSize: 14.sp,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            _screen == 'general'
                                ? 'Guides and videos for DentOS'
                                : 'You are on $screenLabel',
                            style: TextStyle(color: d.text4, fontSize: 9.5.sp),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close (Esc)',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(Icons.close_rounded, color: d.text3),
                    ),
                  ],
                ),
              ),
              // ── search ──
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: TextField(
                  controller: _search,
                  autofocus: true,
                  onChanged: (v) => setState(() => _q = v),
                  onSubmitted: (_) {
                    if (hits.isNotEmpty)
                      openHelpArticle(context, hits.first.article);
                  },
                  style: TextStyle(fontSize: 11.sp, color: d.text1),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Search all help — e.g. bill, mareez, reminder',
                    hintStyle: TextStyle(color: d.text4, fontSize: 10.5.sp),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: d.text4,
                      size: 20,
                    ),
                    suffixIcon: _q.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear',
                            icon: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: d.text4,
                            ),
                            onPressed: () {
                              _search.clear();
                              setState(() => _q = '');
                            },
                          ),
                    filled: true,
                    fillColor: d.surface2,
                    contentPadding: const EdgeInsets.symmetric(vertical: 13),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: d.line),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: d.ice, width: 1.5),
                    ),
                  ),
                ),
              ),
              if (lib.syncing)
                LinearProgressIndicator(
                  minHeight: 2,
                  color: d.ice,
                  backgroundColor: d.line,
                )
              else
                Divider(height: 2, thickness: 1, color: d.line),
              // ── list ──
              Expanded(
                child: async.isLoading && lib.articles.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : _body(d, lib, all, hits, screenLabel),
              ),
              // ── footer ──
              Container(
                padding: const EdgeInsets.fromLTRB(20, 10, 12, 12),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: d.line)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _updatedText(lib),
                            maxLines: 2,
                            style: TextStyle(
                              color: lib.error != null ? d.warn : d.text4,
                              fontSize: 9.sp,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: lib.syncing
                              ? null
                              : () => ref
                                    .read(helpLibraryProvider.notifier)
                                    .syncNow(force: true),
                          icon: const Icon(Icons.refresh_rounded, size: 17),
                          label: Text(
                            'Check for new help',
                            style: TextStyle(fontSize: 9.5.sp),
                          ),
                        ),
                      ],
                    ),
                    if (helpWhatsAppEnabled) ...[
                      const SizedBox(height: 6),
                      HelpWhatsAppButton(
                        screenLabel: screenLabel,
                        searched: _q,
                        expand: true,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _updatedText(HelpLibrary lib) {
    if (lib.syncing) return 'Checking for new help…';
    final err = lib.error;
    if (err != null) return err.message;
    final t = lib.syncedAt;
    if (t == null) return 'Help is downloaded the first time you are online.';
    final m = DateTime.now().difference(t).inMinutes;
    final ago = m < 1
        ? 'just now'
        : m < 60
        ? '$m min ago'
        : m < 60 * 24
        ? '${m ~/ 60} h ago'
        : '${m ~/ (60 * 24)} days ago';
    return 'Help updated $ago';
  }

  Widget _body(
    DentColors d,
    HelpLibrary lib,
    List<HelpArticle> all,
    List<HelpHit> hits,
    String screenLabel,
  ) {
    // nothing saved at all yet
    if (lib.articles.isEmpty) {
      final err = lib.error;
      return _empty(
        d,
        lib.syncing ? Icons.cloud_download_rounded : Icons.wifi_off_rounded,
        lib.syncing
            ? 'Downloading help…'
            : err != null
            ? err.message
            : 'No help yet.',
        hint: lib.syncing || err == null || !err.canShowSaved
            ? null
            : 'Help is saved on this computer after the first download, then it works without internet.',
      );
    }

    // ── searching ──
    if (_q.trim().isNotEmpty) {
      if (hits.isEmpty) {
        return _empty(
          d,
          Icons.search_off_rounded,
          'Nothing found for “${_q.trim()}”.',
          hint: helpWhatsAppEnabled
              ? 'Try another word, or WhatsApp us below — we\'ll see what you searched.'
              : 'Try another word, or a shorter one.',
        );
      }
      // group by screen, groups in the order of their best result
      final groups = <String, List<HelpArticle>>{};
      for (final h in hits) {
        (groups[h.article.screen] ??= []).add(h.article);
      }
      return ListView(
        padding: const EdgeInsets.only(bottom: 12),
        children: [
          for (final g in groups.entries) ...[
            _section(d, helpScreenLabel(g.key), icon: helpScreenIcon(g.key)),
            for (final a in g.value) _tile(d, a),
          ],
        ],
      );
    }

    // ── this screen first ──
    final here = [
      for (final a in all)
        if (a.screen == _screen) a,
    ];
    final general = _screen == 'general'
        ? const <HelpArticle>[]
        : [
            for (final a in all)
              if (kHelpScreenRoutes[a.screen] == null) a,
          ];
    final others = <String, List<HelpArticle>>{};
    for (final a in all) {
      if (a.screen == _screen || kHelpScreenRoutes[a.screen] == null) continue;
      (others[a.screen] ??= []).add(a);
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 12),
      children: [
        _section(
          d,
          _screen == 'general' ? 'General' : 'For this screen · $screenLabel',
          icon: helpScreenIcon(_screen),
        ),
        if (here.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 8),
            child: Text(
              'No guides for this screen yet. Search above to look through all help.',
              style: TextStyle(color: d.text4, fontSize: 10.sp, height: 1.4),
            ),
          )
        else
          for (final a in here) _tile(d, a),
        if (general.isNotEmpty) ...[
          _section(d, 'General', icon: Icons.help_outline_rounded),
          for (final a in general) _tile(d, a),
        ],
        if (others.isNotEmpty) ...[
          _section(d, 'All topics', icon: Icons.menu_book_rounded),
          for (final g in others.entries) ...[
            InkWell(
              onTap: () => setState(
                () => _openScreen = _openScreen == g.key ? null : g.key,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 11,
                ),
                child: Row(
                  children: [
                    Icon(helpScreenIcon(g.key), size: 18, color: d.text3),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        helpScreenLabel(g.key),
                        style: TextStyle(color: d.text1, fontSize: 10.5.sp),
                      ),
                    ),
                    Text(
                      '${g.value.length}',
                      style: TextStyle(color: d.text4, fontSize: 9.5.sp),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      _openScreen == g.key
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 20,
                      color: d.text4,
                    ),
                  ],
                ),
              ),
            ),
            if (_openScreen == g.key)
              for (final a in g.value) _tile(d, a, indent: true),
          ],
        ],
      ],
    );
  }

  Widget _section(DentColors d, String text, {IconData? icon}) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
    child: Text(
      text.toUpperCase(),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: d.text4,
        fontSize: 8.5.sp,
        fontWeight: FontWeight.w700,
        letterSpacing: .6,
      ),
    ),
  );

  Widget _tile(DentColors d, HelpArticle a, {bool indent = false}) => InkWell(
    onTap: () => openHelpArticle(context, a),
    child: Padding(
      padding: EdgeInsets.fromLTRB(indent ? 34 : 14, 8, 14, 8),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: (a.hasVideo ? d.teal : d.ice).withValues(alpha: .13),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              a.hasVideo ? Icons.play_arrow_rounded : Icons.article_outlined,
              size: 19,
              color: a.hasVideo ? d.tealDeep : d.ice,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  a.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: d.text1,
                    fontSize: 10.5.sp,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (a.summary.isNotEmpty)
                  Text(
                    a.summary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: d.text4, fontSize: 9.sp),
                  ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: d.text4, size: 20),
        ],
      ),
    ),
  );

  Widget _empty(DentColors d, IconData icon, String text, {String? hint}) =>
      Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 34, color: d.text4),
              const SizedBox(height: 12),
              Text(
                text,
                textAlign: TextAlign.center,
                style: TextStyle(color: d.text2, fontSize: 11.sp, height: 1.4),
              ),
              if (hint != null) ...[
                const SizedBox(height: 6),
                Text(
                  hint,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: d.text4,
                    fontSize: 9.5.sp,
                    height: 1.4,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
}
