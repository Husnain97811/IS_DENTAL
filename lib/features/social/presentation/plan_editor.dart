import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sizer/sizer.dart';
import 'package:is_dental/core/constants/views.dart';
import 'package:is_dental/features/patients/data/photo_compare_image.dart';
import 'package:is_dental/features/showcase/data/showcase_cases.dart';

import '../data/social_api.dart';

/// New posting plan: Week or Month, a post every 1–7 days at one time, and
/// a Showcase case chosen for every date. Pictures use the same design as
/// Showcase → Create a post. Returns true when the plan was scheduled.
Future<bool?> showPlanEditor(BuildContext context, SocialStatus status) =>
    showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PlanEditor(status: status),
    );

const _kContactKey = 'showcase_contact'; // shared with Create a post
const _kDefaultTemplate =
    '{treatment} — {duration}. Book your visit at {clinic}: {contact}';

class _PlanEditor extends ConsumerStatefulWidget {
  const _PlanEditor({required this.status});
  final SocialStatus status;
  @override
  ConsumerState<_PlanEditor> createState() => _PlanEditorState();
}

class _PlanEditorState extends ConsumerState<_PlanEditor> {
  String _period = 'month';
  int _every = 2;
  late DateTime _start;
  TimeOfDay _time = const TimeOfDay(hour: 19, minute: 0);
  final _template = TextEditingController(text: _kDefaultTemplate);
  final _contact = TextEditingController();
  ShowcaseFormat _format = ShowcaseFormat.square;
  int _accent = 0;
  bool _showContact = true;
  String _clinic = '';

  /// date number → chosen case
  final Map<int, ShowcaseCase> _picks = {};

  // after "Schedule": the plan on the server and how each date went
  String? _planId;
  List<PlanSlot> _slots = const [];
  final Set<int> _done = {};
  final Map<int, String> _failed = {};
  bool _working = false;
  String _progress = '';

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _start = DateTime(now.year, now.month, now.day + 1);
    _loadDefaults();
  }

  @override
  void dispose() {
    _template.dispose();
    _contact.dispose();
    super.dispose();
  }

  Future<void> _loadDefaults() async {
    final db = ref.read(appDatabaseProvider);
    final clinic = await db.clinicName() ?? '';
    final saved = (await db.getSetting(_kContactKey) ?? '').trim();
    final contact = saved.isNotEmpty
        ? saved
        : (await db.rxSetting('contact')).trim();
    if (!mounted) return;
    setState(() {
      _clinic = clinic;
      _contact.text = contact;
    });
  }

  List<DateTime> get _dates => planDates(
    period: _period,
    everyDays: _every,
    startsOn: _start,
    hour: _time.hour,
    minute: _time.minute,
  );

  int get _limit => widget.status.limits.forPeriod(_period);

  String? get _problem {
    final dates = _dates;
    if (dates.length > _limit) {
      return 'Your plan allows $_limit posts a $_period — this has ${dates.length}. '
          'Post less often (every ${_minEvery()} days or more).';
    }
    if (dates.first.isBefore(DateTime.now().add(const Duration(minutes: 10)))) {
      return 'The first post must be at least 10 minutes from now.';
    }
    if (_template.text.trim().isEmpty) return 'Write a caption template.';
    final missing = [
      for (var i = 0; i < dates.length; i++)
        if (!_picks.containsKey(i)) i,
    ];
    if (missing.isNotEmpty) {
      return 'Choose a Showcase case for every date (${missing.length} left).';
    }
    return null;
  }

  int _minEvery() {
    for (var e = 1; e <= 7; e++) {
      if (planDates(
            period: _period,
            everyDays: e,
            startsOn: _start,
            hour: 0,
            minute: 0,
          ).length <=
          _limit)
        return e;
    }
    return 7;
  }

  // ── actions ──

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = await showDatePicker(
      context: context,
      initialDate: _start,
      firstDate: today,
      lastDate: today.add(const Duration(days: 60)),
    );
    if (d != null) setState(() => _start = d);
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(context: context, initialTime: _time);
    if (t != null) setState(() => _time = t);
  }

  Future<void> _chooseCase(int index) async {
    final picked = await showDialog<ShowcaseCase>(
      context: context,
      builder: (_) => _CasePicker(
        posted: widget.status.postedCases,
        inThisPlan: {
          for (final e in _picks.entries)
            if (e.key != index) e.value.id,
        },
      ),
    );
    if (picked != null) setState(() => _picks[index] = picked);
  }

  Future<void> _schedule() async {
    final api = ref.read(socialApiProvider);
    final vault = ref.read(xrayVaultProvider);
    final db = ref.read(appDatabaseProvider);
    final messenger = ScaffoldMessenger.of(context);
    final contact = _showContact ? _contact.text.trim() : '';
    setState(() {
      _working = true;
      _progress = 'Creating the plan…';
    });
    await db.setSetting(_kContactKey, _contact.text.trim());

    try {
      // 1 · the plan (only the first time — a retry reuses it)
      if (_planId == null) {
        final (plan, slots) = await api.createPlan(
          period: _period,
          everyDays: _every,
          postTime:
              '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}',
          startsOn: _start,
          captionTemplate: _template.text.trim(),
        );
        _planId = plan.id;
        _slots = slots;
      }

      // 2 · each date: draw the picture, send it
      final todo = [
        for (final s in _slots)
          if (!_done.contains(s.slot)) s,
      ];
      var n = 0;
      for (final s in todo) {
        n++;
        if (!mounted) return;
        setState(() => _progress = 'Scheduling ${n} of ${todo.length}…');
        final c = _picks[s.slot];
        if (c == null) {
          _failed[s.slot] = 'No case chosen';
          continue;
        }
        try {
          final photos = await Future.wait([
            vault.read(c.before),
            vault.read(c.after),
          ]);
          final png = await buildShowcasePng(
            before: photos[0],
            after: photos[1],
            beforeCrop: c.beforeCrop,
            afterCrop: c.afterCrop,
            format: _format,
            clinicName: _clinic,
            contact: contact,
            treatment: c.title,
            duration: c.durationLine,
            accent: kShowcaseAccents[_accent],
          );
          if (png.length > 4 * 1024 * 1024) {
            _failed[s.slot] = 'Picture too large — try the Square shape';
            continue;
          }
          await api.addPlanPost(
            planId: _planId!,
            slot: s.slot,
            caseId: c.id,
            caption: fillCaption(
              _template.text,
              treatment: c.title,
              duration: c.durationLine,
              clinic: _clinic,
              contact: contact,
            ),
            image: Uint8List.fromList(png),
          );
          _done.add(s.slot);
          _failed.remove(s.slot);
        } catch (e) {
          _failed[s.slot] = e is SocialError ? e.message : '$e';
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _working = false;
        _progress = '';
      });
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            e is SocialError ? e.message : 'Could not create the plan: $e',
          ),
        ),
      );
      return;
    }

    if (!mounted) return;
    ref.invalidate(socialStatusProvider);
    if (_failed.isEmpty) {
      messenger.showSnackBar(
        SnackBar(content: Text('${_done.length} posts scheduled.')),
      );
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _working = false;
      _progress = '';
    });
  }

  // ── UI ──

  @override
  Widget build(BuildContext context) {
    final d = context.dent;
    final dates = _dates;
    final locked = _planId != null; // settings can't change once created
    final problem = locked ? null : _problem;
    final maxW = 100.w < 900 ? 94.w : (70.w).clamp(760.0, 1100.0);

    return Dialog(
      backgroundColor: d.surface,
      insetPadding: EdgeInsets.all((2.w).clamp(12.0, 40.0)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxW, maxHeight: 92.h),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'New posting plan',
                          style: TextStyle(
                            fontFamily: AppFonts.display,
                            color: d.text1,
                            fontSize: 14.sp,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Showcase cases, posted on ${widget.status.platforms.map(_platformName).join(' & ')} — even when this computer is off',
                          style: TextStyle(color: d.text3, fontSize: 9.5.sp),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, size: 19, color: d.text3),
                    onPressed: _working
                        ? null
                        : () => Navigator.pop(context, _done.isNotEmpty),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AbsorbPointer(
                        absorbing: locked || _working,
                        child: Opacity(
                          opacity: locked ? .6 : 1,
                          child: _settings(d),
                        ),
                      ),
                      const SizedBox(height: 16),
                      _label(
                        d,
                        'DATES  ·  ${dates.length} POSTS  ·  LIMIT $_limit A ${_period.toUpperCase()}',
                      ),
                      for (var i = 0; i < dates.length; i++)
                        _dateRow(d, i, dates[i], locked),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              if (problem != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    problem,
                    style: TextStyle(color: d.warn, fontSize: 9.5.sp),
                  ),
                ),
              if (_failed.isNotEmpty && !_working)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    '${_done.length} scheduled, ${_failed.length} not — see the red dates. '
                    'Fix the problem and press Retry, or close: the plan keeps the dates that worked.',
                    style: TextStyle(color: d.alert, fontSize: 9.5.sp),
                  ),
                ),
              Row(
                children: [
                  Icon(
                    Icons.verified_user_outlined,
                    size: 16,
                    color: d.tealDeep,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _working
                          ? _progress
                          : 'Only consented Showcase cases · no patient name · pictures are deleted from the cloud once posted',
                      style: TextStyle(color: d.text3, fontSize: 9.sp),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: _working || (problem != null && !locked)
                        ? null
                        : _schedule,
                    style: FilledButton.styleFrom(
                      backgroundColor: d.ice,
                      foregroundColor: AppPalette.onAccent,
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                    ),
                    icon: _working
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.event_available_rounded, size: 18),
                    label: Text(
                      locked
                          ? 'Retry ${_failed.length} failed'
                          : 'Schedule ${dates.length} posts',
                      style: TextStyle(fontSize: 10.5.sp),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _platformName(String p) =>
      p == 'facebook' ? 'Facebook' : 'Instagram';

  Widget _settings(DentColors d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final timeLabel =
        '${_time.hourOfPeriod == 0 ? 12 : _time.hourOfPeriod}:${two(_time.minute)} ${_time.period == DayPeriod.am ? 'AM' : 'PM'}';
    return Wrap(
      spacing: 18,
      runSpacing: 14,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [
        _group(
          d,
          'PERIOD',
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'week', label: Text('Week')),
              ButtonSegment(value: 'month', label: Text('Month')),
            ],
            selected: {_period},
            onSelectionChanged: (s) => setState(() {
              _period = s.first;
              _picks.removeWhere((k, _) => k >= _dates.length);
            }),
          ),
        ),
        _group(
          d,
          'STARTS',
          OutlinedButton.icon(
            onPressed: _pickDate,
            icon: const Icon(Icons.calendar_today_rounded, size: 16),
            label: Text(
              _dateText(_start, withTime: false),
              style: TextStyle(fontSize: 10.sp),
            ),
          ),
        ),
        _group(
          d,
          'POST EVERY',
          DropdownButton<int>(
            value: _every,
            items: [
              for (var e = 1; e <= 7; e++)
                DropdownMenuItem(
                  value: e,
                  child: Text(
                    e == 1 ? 'day' : '$e days',
                    style: TextStyle(fontSize: 10.sp),
                  ),
                ),
            ],
            onChanged: (v) => setState(() {
              _every = v ?? _every;
              _picks.removeWhere((k, _) => k >= _dates.length);
            }),
          ),
        ),
        _group(
          d,
          'AT',
          OutlinedButton.icon(
            onPressed: _pickTime,
            icon: const Icon(Icons.schedule_rounded, size: 16),
            label: Text(timeLabel, style: TextStyle(fontSize: 10.sp)),
          ),
        ),
        _group(
          d,
          'SHAPE',
          SegmentedButton<ShowcaseFormat>(
            segments: const [
              ButtonSegment(
                value: ShowcaseFormat.square,
                label: Text('Square'),
              ),
              ButtonSegment(
                value: ShowcaseFormat.portrait,
                label: Text('Portrait'),
              ),
            ],
            selected: {_format},
            onSelectionChanged: (s) => setState(() => _format = s.first),
          ),
        ),
        _group(
          d,
          'COLOUR',
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < kShowcaseAccents.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => setState(() => _accent = i),
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: kShowcaseAccents[i],
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: i == _accent ? d.text1 : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        SizedBox(
          width: double.infinity,
          child: _group(
            d,
            'CAPTION  ·  {treatment} {duration} {clinic} {contact} are filled in for each post',
            TextField(
              controller: _template,
              minLines: 2,
              maxLines: 4,
              maxLength: 2000,
              onChanged: (_) => setState(() {}),
              style: TextStyle(fontSize: 10.sp, color: d.text1),
              decoration: _box(d, 'Caption for every post'),
            ),
          ),
        ),
        SizedBox(
          width: double.infinity,
          child: Row(
            children: [
              Switch(
                value: _showContact,
                onChanged: (v) => setState(() => _showContact = v),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _contact,
                  enabled: _showContact,
                  style: TextStyle(fontSize: 10.sp, color: d.text1),
                  decoration: _box(
                    d,
                    'Clinic contact on the picture, e.g. 0300 1234567 · @smileclinic',
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _dateRow(DentColors d, int i, DateTime at, bool locked) {
    final c = _picks[i];
    final failed = _failed[i];
    final done = _done.contains(i);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: d.surface2,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: failed != null
              ? d.alert
              : done
              ? d.tealDeep
              : d.line,
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 150,
            child: Text(
              _dateText(at),
              style: TextStyle(
                color: d.text1,
                fontSize: 10.sp,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (c != null) ...[
            _Thumb(c: c, size: 44),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: d.text1, fontSize: 10.sp),
                  ),
                  Text(
                    failed ?? (done ? 'Scheduled' : c.durationLine),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: failed != null
                          ? d.alert
                          : done
                          ? d.tealDeep
                          : d.text3,
                      fontSize: 9.sp,
                    ),
                  ),
                ],
              ),
            ),
          ] else
            Expanded(
              child: Text(
                failed ?? 'No case chosen',
                style: TextStyle(
                  color: failed != null ? d.alert : d.text4,
                  fontSize: 9.5.sp,
                ),
              ),
            ),
          if (!done && !_working)
            TextButton(
              onPressed: () => _chooseCase(i),
              child: Text(
                c == null ? 'Choose case' : 'Change',
                style: TextStyle(fontSize: 10.sp),
              ),
            ),
        ],
      ),
    );
  }

  static String _dateText(DateTime t, {bool withTime = true}) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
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
    final base = '${days[t.weekday - 1]} ${t.day} ${m[t.month - 1]}';
    if (!withTime) return base;
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return '$base · $h:${t.minute.toString().padLeft(2, '0')} ${t.hour >= 12 ? 'PM' : 'AM'}';
  }

  Widget _group(DentColors d, String label, Widget child) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [_label(d, label), child],
  );

  Widget _label(DentColors d, String t) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      t,
      style: TextStyle(
        color: d.text4,
        fontSize: 8.5.sp,
        fontWeight: FontWeight.w700,
        letterSpacing: .6,
      ),
    ),
  );

  InputDecoration _box(DentColors d, String hint) => InputDecoration(
    isDense: true,
    hintText: hint,
    hintStyle: TextStyle(color: d.text4, fontSize: 9.5.sp),
    filled: true,
    fillColor: d.surface2,
    counterText: '',
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: d.line),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: d.ice),
    ),
  );
}

// ═════════════════════════ choose a Showcase case ═════════════════════════

class _CasePicker extends ConsumerStatefulWidget {
  const _CasePicker({required this.posted, required this.inThisPlan});
  final Map<String, PostedCase> posted;
  final Set<String> inThisPlan;
  @override
  ConsumerState<_CasePicker> createState() => _CasePickerState();
}

class _CasePickerState extends ConsumerState<_CasePicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final d = context.dent;
    final async = ref.watch(showcaseCasesProvider);
    final maxW = 100.w < 900 ? 94.w : (60.w).clamp(700.0, 980.0);
    return Dialog(
      backgroundColor: d.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxW, maxHeight: 84.h),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Choose a Showcase case',
                      style: TextStyle(
                        color: d.text1,
                        fontSize: 12.sp,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: d.text3),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              TextField(
                onChanged: (v) => setState(() => _q = v),
                style: TextStyle(fontSize: 10.sp, color: d.text1),
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  hintText: 'Search treatment, tooth…',
                  filled: true,
                  fillColor: d.surface2,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: async.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(
                    child: Text('$e', style: TextStyle(color: d.alert)),
                  ),
                  data: (all) {
                    final here = all.where((c) => c.isLocal).toList();
                    final list = here.where((c) => c.matches(_q)).toList();
                    final away = all.length - here.length;
                    if (list.isEmpty) {
                      return Center(
                        child: Text(
                          all.isEmpty
                              ? 'No Showcase cases yet. A case appears once the patient\'s marketing consent is ticked and it has a Before and an After photo.'
                              : 'Nothing matches.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: d.text3, fontSize: 10.sp),
                        ),
                      );
                    }
                    return Column(
                      children: [
                        if (away > 0)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              '$away case${away == 1 ? '' : 's'} not shown — the photos aren\'t on this computer.',
                              style: TextStyle(color: d.text4, fontSize: 9.sp),
                            ),
                          ),
                        Expanded(
                          child: GridView.builder(
                            gridDelegate:
                                const SliverGridDelegateWithMaxCrossAxisExtent(
                                  maxCrossAxisExtent: 220,
                                  mainAxisSpacing: 12,
                                  crossAxisSpacing: 12,
                                  childAspectRatio: .82,
                                ),
                            itemCount: list.length,
                            itemBuilder: (_, i) => _tile(d, list[i]),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tile(DentColors d, ShowcaseCase c) {
    final used = widget.posted[c.id];
    final inPlan = widget.inThisPlan.contains(c.id);
    String? badge;
    if (inPlan) {
      badge = 'In this plan';
    } else if (used != null) {
      final at = used.at;
      final when = at == null ? '' : ' ${at.day}/${at.month}';
      badge = used.status == 'scheduled' ? 'Scheduled$when' : 'Posted$when';
    }
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => Navigator.pop(context, c),
      child: Container(
        decoration: BoxDecoration(
          color: d.surface2,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: d.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _Thumb(c: c),
                  if (badge != null)
                    Positioned(
                      left: 8,
                      top: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xCC0F172A),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          badge,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 8.sp,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: d.text1,
                      fontSize: 10.sp,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    c.durationLine,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: d.text3, fontSize: 9.sp),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The After photo, small. Decoded at thumbnail size so 100 cases stay light.
class _Thumb extends ConsumerStatefulWidget {
  const _Thumb({required this.c, this.size});
  final ShowcaseCase c;
  final double? size;
  @override
  ConsumerState<_Thumb> createState() => _ThumbState();
}

class _ThumbState extends ConsumerState<_Thumb> {
  static final _cache = <String, Future<Uint8List>>{};
  late Future<Uint8List> _bytes;

  @override
  void initState() {
    super.initState();
    final key = widget.c.after.uuid;
    if (_cache.length > 150) _cache.clear();
    _bytes = _cache[key] ??= ref.read(xrayVaultProvider).read(widget.c.after);
  }

  @override
  Widget build(BuildContext context) {
    final d = context.dent;
    final child = FutureBuilder<Uint8List>(
      future: _bytes,
      builder: (_, s) => s.hasData
          ? Image.memory(
              s.data!,
              fit: BoxFit.cover,
              cacheWidth: 300,
              gaplessPlayback: true,
            )
          : Container(
              color: d.line,
              alignment: Alignment.center,
              child: s.hasError
                  ? Icon(Icons.broken_image_outlined, color: d.text4, size: 18)
                  : const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
            ),
    );
    if (widget.size == null) return child;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(width: widget.size, height: widget.size, child: child),
    );
  }
}
