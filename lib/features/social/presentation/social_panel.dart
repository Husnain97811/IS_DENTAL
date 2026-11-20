import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sizer/sizer.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:is_dental/core/constants/views.dart' hide showPlanEditor;

import '../data/social_api.dart';
import '../data/test_post_image.dart';
import 'plan_editor.dart';

/// Settings → Social media. Shown only when the licence has the
/// "Social media posting" add-on (ent.socialPosting).
///
/// Connect the clinic's Facebook Page / Instagram (only the platforms on the
/// licence), send a test post, and run a posting plan of Showcase cases.
/// Connecting and plans need the "Social media posting" permission.
class SocialPanel extends ConsumerStatefulWidget {
  const SocialPanel({super.key});
  @override
  ConsumerState<SocialPanel> createState() => _SocialPanelState();
}

class _SocialPanelState extends ConsumerState<SocialPanel> {
  final _caption = TextEditingController(
    text: 'Test post from DentOS — please ignore.',
  );
  String? _busy; // 'facebook' · 'instagram' · 'post' · a post id
  SocialPost? _last;

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  void _say(ScaffoldMessengerState m, String text) =>
      m.showSnackBar(SnackBar(content: Text(text)));

  Future<void> _connect(String platform) async {
    final api = ref.read(socialApiProvider);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = platform);
    try {
      final link = await api.connectLink(platform);
      final opened = await launchUrl(
        Uri.parse(link),
        mode: LaunchMode.externalApplication,
      );
      if (!opened) throw SocialError('server', 'Could not open the browser.');
      if (!mounted) return;
      setState(() => _busy = null);
      await _finishInBrowser(platform);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = null);
      _say(messenger, e is SocialError ? e.message : 'Could not connect: $e');
    }
  }

  /// The login happens in the browser; when they're done, read it back.
  Future<void> _finishInBrowser(String platform) async {
    final name = platform == 'facebook' ? 'Facebook' : 'Instagram';
    final done = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        title: Text('Finish in your browser'),
        content: Text(
          'Log in to $name in the browser window that just opened and approve'
          '${platform == 'facebook' ? ', then tick the clinic\'s Page' : ''}.'
          '\n\nWhen it says the account is connected, close that tab and press'
          ' "I\'ve finished".',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text("I've finished"),
          ),
        ],
      ),
    );
    if (done == true && mounted) ref.invalidate(socialStatusProvider);
  }

  Future<void> _sendTest() async {
    final api = ref.read(socialApiProvider);
    final messenger = ScaffoldMessenger.of(context);
    final clinicName =
        ref.read(licenseControllerProvider).value?.license?.clinicName ?? '';
    final caption = _caption.text.trim();
    if (caption.isEmpty) {
      _say(messenger, 'Write a caption first.');
      return;
    }
    setState(() => _busy = 'post');
    try {
      final image = await buildTestPostImage(clinicName);
      final post = await api.post(caption: caption, image: image);
      if (!mounted) return;
      setState(() {
        _busy = null;
        _last = post;
      });
      _say(messenger, _statusText(post));
      ref.invalidate(socialStatusProvider);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = null);
      _say(messenger, e is SocialError ? e.message : 'Could not post: $e');
    }
  }

  Future<void> _check(SocialPost p) async {
    final api = ref.read(socialApiProvider);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = p.id);
    try {
      final fresh = await api.checkPost(p.id);
      if (!mounted) return;
      setState(() {
        _busy = null;
        if (_last?.id == fresh.id) _last = fresh;
      });
      _say(messenger, _statusText(fresh));
      ref.invalidate(socialStatusProvider);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = null);
      _say(messenger, e is SocialError ? e.message : '$e');
    }
  }

  static String _statusText(SocialPost p) => switch (p.status) {
    'published' => 'Posted.',
    'partial' => 'Posted on some platforms only — see the error below.',
    'failed' => 'Posting failed${p.error == null ? '.' : ': ${p.error}'}',
    _ => 'Still publishing — press "Check" in a minute.',
  };

  @override
  Widget build(BuildContext context) {
    final d = context.dent;
    final async = ref.watch(socialStatusProvider);

    return DentPanel(
      title: 'Social media',
      subtitle: "Post to the clinic's Facebook Page and Instagram",
      trailing: IconButton(
        tooltip: 'Refresh connection',
        onPressed: _busy != null
            ? null
            : () => ref.invalidate(socialStatusProvider),
        icon: async.isLoading
            ? SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: d.text3,
                ),
              )
            : Icon(Icons.refresh_rounded, size: 20, color: d.text3),
      ),
      child: async.when(
        skipLoadingOnRefresh: true,
        loading: () => const Padding(
          padding: EdgeInsets.all(26),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (e, _) => Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Icon(Icons.cloud_off_rounded, color: d.text3, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  e is SocialError ? e.message : 'Could not load: $e',
                  style: TextStyle(color: d.text2, fontSize: 10.sp),
                ),
              ),
              TextButton(
                onPressed: () => ref.invalidate(socialStatusProvider),
                child: Text('Retry', style: TextStyle(fontSize: 10.sp)),
              ),
            ],
          ),
        ),
        data: (s) => _content(d, s),
      ),
    );
  }

  Future<void> _newPlan(SocialStatus s) async {
    final ok = await showPlanEditor(context, s);
    if (ok == true && mounted) ref.invalidate(socialStatusProvider);
  }

  Future<void> _cancelPlan(SocialPlan plan) async {
    final api = ref.read(socialApiProvider);
    final messenger = ScaffoldMessenger.of(context);
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Cancel this posting plan?'),
        content: const Text(
          'Posts that haven\'t gone out yet are removed. Posts already on '
          'Facebook / Instagram stay there.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Keep it'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Cancel plan'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _busy = 'cancel');
    try {
      final n = await api.cancelPlan(plan.id);
      if (!mounted) return;
      setState(() => _busy = null);
      _say(messenger, 'Plan cancelled · $n post${n == 1 ? '' : 's'} removed.');
      ref.invalidate(socialStatusProvider);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = null);
      _say(messenger, e is SocialError ? e.message : '$e');
    }
  }

  Widget _content(DentColors d, SocialStatus s) {
    final canEdit = ref.watch(canProvider(Perm.scheduleSocial));
    final posts = [
      if (_last != null) _last!,
      ...s.recent.where((p) => p.id != _last?.id),
    ].take(5).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (s.status == 'reconnect_needed')
          Container(
            margin: const EdgeInsets.fromLTRB(18, 14, 18, 0),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: d.warn.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              'A login has expired. Press Reconnect on the account below.',
              style: TextStyle(color: d.text1, fontSize: 10.sp),
            ),
          ),
        if (s.platforms.contains('facebook'))
          _accountRow(
            d,
            platform: 'facebook',
            title: 'Facebook Page',
            icon: Icons.facebook,
            account: s.facebook,
            canEdit: canEdit,
          ),
        if (s.platforms.contains('instagram'))
          _accountRow(
            d,
            platform: 'instagram',
            title: 'Instagram',
            icon: Icons.photo_camera_rounded,
            account: s.instagram,
            canEdit: canEdit,
          ),
        if (s.platforms.contains('instagram') &&
            !(s.instagram?.connected ?? false))
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
            child: Text(
              'Instagram must be a Professional account (Business or Creator): '
              'Instagram app → Settings → Account type and tools → Switch to professional account.',
              style: TextStyle(color: d.text3, fontSize: 9.sp),
            ),
          ),

        // ── posting plan ──
        _planSection(d, s, canEdit),

        // ── test post ──
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 6),
          child: Text(
            'Test post',
            style: TextStyle(
              color: d.text1,
              fontSize: 11.sp,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _caption,
                  minLines: 1,
                  maxLines: 3,
                  maxLength: 2200,
                  style: TextStyle(fontSize: 10.sp, color: d.text1),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: d.surface2,
                    counterText: '',
                    hintText: 'Caption',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: d.line),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: d.line),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: _busy != null || !s.anyConnected || !canEdit
                    ? null
                    : _sendTest,
                style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                icon: _busy == 'post'
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send_rounded, size: 18),
                label: Text(
                  _busy == 'post' ? 'Posting…' : 'Send test post',
                  style: TextStyle(fontSize: 10.sp),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 8),
          child: Text(
            s.anyConnected
                ? 'Posts a plain test image with this caption to every connected account. It can take up to 20 seconds.'
                : 'Connect at least one account first.',
            style: TextStyle(color: d.text3, fontSize: 9.5.sp),
          ),
        ),

        // ── recent test posts ──
        if (posts.isNotEmpty) ...[
          Divider(height: 1, color: d.line),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 4),
            child: Text(
              'Recent test posts',
              style: TextStyle(
                color: d.text3,
                fontSize: 9.5.sp,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          for (final p in posts) _postRow(d, p),
        ],
        const SizedBox(height: 6),
      ],
    );
  }

  Widget _accountRow(
    DentColors d, {
    required String platform,
    required String title,
    required IconData icon,
    required SocialAccount? account,
    required bool canEdit,
  }) {
    final connected = account?.connected ?? false;
    final expired = account != null && !account.connected;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: d.line)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 22, color: connected ? d.teal : d.text4),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: d.text1,
                    fontSize: 10.5.sp,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  connected
                      ? 'Connected${(account?.username ?? '').isEmpty ? '' : ' · ${account?.username}'}'
                      : expired
                      ? 'Login expired — reconnect'
                      : 'Not connected',
                  style: TextStyle(
                    color: connected
                        ? d.tealDeep
                        : expired
                        ? d.alert
                        : d.text3,
                    fontSize: 9.5.sp,
                  ),
                ),
              ],
            ),
          ),
          _busy == platform
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : OutlinedButton(
                  onPressed: _busy != null || !canEdit
                      ? null
                      : () => _connect(platform),
                  child: Text(
                    connected ? 'Reconnect' : 'Connect',
                    style: TextStyle(fontSize: 10.sp),
                  ),
                ),
        ],
      ),
    );
  }

  Widget _planSection(DentColors d, SocialStatus s, bool canEdit) {
    final plan = s.plan;
    // (plan! below is safe: only used when running / ended, which need a plan)
    final running = plan != null && !plan.finished;
    final ended = plan != null && plan.finished && !plan.cancelled;
    final head = Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Posting plan',
                  style: TextStyle(
                    color: d.text1,
                    fontSize: 11.sp,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  running
                      ? '${plan!.period == 'week' ? 'Week' : 'Month'} · every ${plan!.everyDays == 1 ? 'day' : '${plan!.everyDays} days'} · ${_clock(plan!.postTime)} · '
                            '${_day(plan!.startsOn)} – ${_day(plan!.endsOn)}'
                      : 'Limit: ${s.limits.perWeek} a week · ${s.limits.perMonth} a month · ${s.limits.perDay} a day',
                  style: TextStyle(color: d.text3, fontSize: 9.5.sp),
                ),
              ],
            ),
          ),
          if (running)
            _busy == 'cancel'
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : TextButton(
                    onPressed: _busy != null || !canEdit
                        ? null
                        : () => _cancelPlan(plan!),
                    child: Text(
                      'Cancel plan',
                      style: TextStyle(fontSize: 10.sp, color: d.alert),
                    ),
                  )
          else
            FilledButton.icon(
              onPressed: _busy != null || !canEdit || !s.anyConnected
                  ? null
                  : () => _newPlan(s),
              icon: const Icon(Icons.event_note_rounded, size: 18),
              label: Text(
                'New posting plan',
                style: TextStyle(fontSize: 10.sp),
              ),
            ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Divider(height: 1, color: d.line),
        head,
        if (ended)
          Container(
            margin: const EdgeInsets.fromLTRB(18, 0, 18, 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: d.ice.withValues(alpha: .10),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              'Posting plan finished on ${_day(plan!.endsOn)} — make the next one.',
              style: TextStyle(color: d.text1, fontSize: 10.sp),
            ),
          ),
        if (!s.anyConnected && !running)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
            child: Text(
              'Connect an account first.',
              style: TextStyle(color: d.text3, fontSize: 9.5.sp),
            ),
          ),
        if (running) ...[
          for (var i = 0; i < plan!.slots; i++)
            _planRow(
              d,
              plan!,
              i,
              s.planPosts.where((p) => p.slot == i).toList(),
            ),
          const SizedBox(height: 6),
        ],
      ],
    );
  }

  Widget _planRow(
    DentColors d,
    SocialPlan plan,
    int slot,
    List<SocialPost> posts,
  ) {
    // the live one wins over failed / cancelled tries of the same date
    SocialPost? p;
    for (final x in posts) {
      if (x.status != 'failed' && x.status != 'cancelled') p = x;
    }
    p ??= posts.isEmpty ? null : posts.last;
    final day = DateTime(
      plan.startsOn.year,
      plan.startsOn.month,
      plan.startsOn.day + slot * plan.everyDays,
    );
    final status = p?.status ?? 'not scheduled';
    final tone = switch (status) {
      'published' => d.tealDeep,
      'partial' => d.warn,
      'failed' || 'not scheduled' => d.alert,
      'cancelled' => d.text4,
      _ => d.ice,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 130,
            child: Text(
              '${_day(day)} · ${_clock(plan.postTime)}',
              style: TextStyle(color: d.text2, fontSize: 9.5.sp),
            ),
          ),
          Container(
            width: 104,
            padding: const EdgeInsets.symmetric(vertical: 3),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: tone.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              status.toUpperCase(),
              style: TextStyle(
                color: tone,
                fontSize: 7.5.sp,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: p == null
                ? const SizedBox()
                : Wrap(
                    spacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final r in p.results)
                        if (r.url != null && r.url!.isNotEmpty)
                          TextButton(
                            onPressed: () => launchUrl(
                              Uri.parse(r.url!),
                              mode: LaunchMode.externalApplication,
                            ),
                            child: Text(
                              'Open on ${r.platform}',
                              style: TextStyle(fontSize: 9.sp),
                            ),
                          ),
                      if (p.error != null && p.error!.isNotEmpty)
                        Text(
                          p.error!,
                          style: TextStyle(color: d.alert, fontSize: 8.5.sp),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  static String _day(DateTime t) {
    const m = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${t.day} ${m[t.month - 1]}';
  }

  /// '19:00' → '7:00 PM'
  static String _clock(String hhmm) {
    final p = hhmm.split(':');
    final h = int.tryParse(p.first) ?? 0;
    final mm = p.length > 1 ? p[1] : '00';
    return '${h % 12 == 0 ? 12 : h % 12}:$mm ${h >= 12 ? 'PM' : 'AM'}';
  }

  Widget _postRow(DentColors d, SocialPost p) {
    final tone = switch (p.status) {
      'published' => d.tealDeep,
      'partial' => d.warn,
      'failed' => d.alert,
      _ => d.ice,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: d.line)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 86,
            padding: const EdgeInsets.symmetric(vertical: 4),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: tone.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              p.status.toUpperCase(),
              style: TextStyle(
                color: tone,
                fontSize: 8.sp,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.createdAt == null ? '' : _when(p.createdAt!),
                  style: TextStyle(color: d.text3, fontSize: 9.sp),
                ),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final r in p.results)
                      if (r.url != null && r.url!.isNotEmpty)
                        TextButton.icon(
                          onPressed: () => launchUrl(
                            Uri.parse(r.url!),
                            mode: LaunchMode.externalApplication,
                          ),
                          icon: const Icon(Icons.open_in_new_rounded, size: 14),
                          label: Text(
                            'Open on ${r.platform}',
                            style: TextStyle(fontSize: 9.5.sp),
                          ),
                        ),
                  ],
                ),
                if (p.error != null && p.error!.isNotEmpty)
                  Text(
                    p.error!,
                    style: TextStyle(color: d.alert, fontSize: 9.sp),
                  ),
              ],
            ),
          ),
          if (p.waiting)
            _busy == p.id
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : TextButton(
                    onPressed: _busy != null ? null : () => _check(p),
                    child: Text('Check', style: TextStyle(fontSize: 10.sp)),
                  ),
        ],
      ),
    );
  }

  static String _when(DateTime t) {
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    const m = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${t.day} ${m[t.month - 1]} · $h:${t.minute.toString().padLeft(2, '0')} ${t.hour >= 12 ? 'PM' : 'AM'}';
  }
}
