import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:is_dental/core/constants/views.dart';

/// Social media posting through Zernio (Facebook Page + Instagram).
///
/// The PC never talks to Zernio and never holds its key. It only calls the
/// zernio-* Supabase functions, which check the clinic's signed licence
/// ("Social media posting" add-on, its platforms and limits) and use the
/// clinic from this computer's cloud login — never a clinic id sent from here.

class SocialError implements Exception {
  SocialError(this.code, [this.detail, this.extra = const {}]);
  final String code;
  final String? detail;
  final Map<String, dynamic> extra;

  String get message => switch (code) {
    'not_signed_in' =>
      "This computer isn't signed in to the cloud. Check the internet and try again.",
    'not_on_plan' => "Social media posting isn't on this clinic's licence.",
    'platform_not_on_plan' => "That platform isn't on this clinic's licence.",
    'expired' => 'The licence has expired. Renew it to post.',
    'suspended' => 'This clinic is suspended. Please contact Inover Studio.',
    'view_only' =>
      'Payment overdue — posting is paused until the subscription is renewed.',
    'not_connected' =>
      'Connect Facebook or Instagram first, then press Refresh.',
    'bad_image' =>
      'The picture must be a PNG or JPEG under 4 MB. Try the Square shape.',
    'bad_caption' => 'The caption is empty or longer than 2,200 characters.',
    'too_many' =>
      'Daily limit reached (${extra['max'] ?? 5} posts a day). Choose another day.',
    'over_limit' =>
      'Your plan allows ${extra['max']} posts a ${extra['period'] ?? 'period'} — '
          'this one has ${extra['posts']}. Post less often.',
    'too_soon' =>
      'The first post must be at least 10 minutes from now. Pick a later time or start tomorrow.',
    'plan_active' =>
      'A posting plan is already running. Cancel it first, or wait until it ends.',
    'plan_cancelled' => 'This plan was cancelled.',
    'bad_plan' => detail ?? 'Check the plan settings.',
    'bad_slot' => 'That date is not part of the plan.',
    'not_found' => 'Not found.',
    'bad_platform' => 'Unknown platform.',
    'offline' => 'No internet connection. Check it and try again.',
    'zernio' => 'The posting service said: ${detail ?? 'unknown error'}',
    _ => 'Something went wrong${detail == null ? '.' : ': $detail'}',
  };

  @override
  String toString() => message;
}

class SocialAccount {
  const SocialAccount({required this.connected, required this.username});
  final bool connected;
  final String username;

  static SocialAccount? fromJson(Object? j) => j is Map
      ? SocialAccount(
          connected: j['connected'] == true,
          username: '${j['username'] ?? ''}',
        )
      : null;
}

class SocialPlatformResult {
  const SocialPlatformResult({
    required this.platform,
    this.status,
    this.url,
    this.error,
  });
  final String platform;
  final String? status, url, error;

  static SocialPlatformResult fromJson(Map j) => SocialPlatformResult(
    platform: '${j['platform'] ?? ''}',
    status: j['status']?.toString(),
    url: j['url']?.toString(),
    error: j['error']?.toString(),
  );
}

DateTime? _time(Object? v) => DateTime.tryParse('${v ?? ''}')?.toLocal();

class SocialPost {
  const SocialPost({
    required this.id,
    required this.status,
    this.error,
    this.createdAt,
    this.scheduledFor,
    this.slot,
    this.caseId,
    this.results = const [],
  });
  final String id, status;
  final String? error, caseId;
  final DateTime? createdAt, scheduledFor;
  final int? slot;
  final List<SocialPlatformResult> results;

  bool get waiting => status == 'sending' || status == 'publishing';

  static SocialPost fromJson(Map j) => SocialPost(
    id: '${j['id']}',
    status: '${j['status'] ?? 'sending'}',
    error: j['error']?.toString(),
    createdAt: _time(j['created_at']),
    scheduledFor: _time(j['scheduled_for']),
    slot: j['slot'] is num ? (j['slot'] as num).toInt() : null,
    caseId: j['case_id']?.toString(),
    results: [
      for (final r in (j['results'] is List ? j['results'] as List : const []))
        if (r is Map) SocialPlatformResult.fromJson(r),
    ],
  );
}

class SocialLimits {
  const SocialLimits({this.perDay = 5, this.perWeek = 4, this.perMonth = 16});
  final int perDay, perWeek, perMonth;
  int forPeriod(String period) => period == 'week' ? perWeek : perMonth;

  static SocialLimits fromJson(Object? j) => j is Map
      ? SocialLimits(
          perDay: (j['perDay'] as num?)?.toInt() ?? 5,
          perWeek: (j['perWeek'] as num?)?.toInt() ?? 4,
          perMonth: (j['perMonth'] as num?)?.toInt() ?? 16,
        )
      : const SocialLimits();
}

class SocialPlan {
  const SocialPlan({
    required this.id,
    required this.period,
    required this.everyDays,
    required this.postTime,
    required this.startsOn,
    required this.endsOn,
    required this.slots,
    required this.captionTemplate,
    required this.status,
  });
  final String id, period, postTime, captionTemplate, status;
  final int everyDays, slots;
  final DateTime startsOn, endsOn; // dates only

  bool get cancelled => status == 'cancelled';

  /// True once the last day has passed (or it was cancelled).
  bool get finished {
    if (cancelled) return true;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return endsOn.isBefore(today);
  }

  static SocialPlan? fromJson(Object? j) {
    if (j is! Map) return null;
    DateTime day(Object? v) => DateTime.parse('$v'.substring(0, 10));
    return SocialPlan(
      id: '${j['id']}',
      period: '${j['period']}',
      everyDays: (j['every_days'] as num).toInt(),
      postTime: '${j['post_time']}',
      startsOn: day(j['starts_on']),
      endsOn: day(j['ends_on']),
      slots: (j['slots'] as num).toInt(),
      captionTemplate: '${j['caption_template'] ?? ''}',
      status: '${j['status']}',
    );
  }
}

/// A Showcase case already scheduled or posted — so it isn't repeated.
class PostedCase {
  const PostedCase(this.status, this.at);
  final String status;
  final DateTime? at;
}

class SocialStatus {
  const SocialStatus({
    required this.status,
    this.facebook,
    this.instagram,
    this.platforms = const ['facebook', 'instagram'],
    this.limits = const SocialLimits(),
    this.plan,
    this.planPosts = const [],
    this.recent = const [],
    this.postedCases = const {},
  });

  /// not_connected · partial · connected · reconnect_needed
  final String status;
  final SocialAccount? facebook, instagram;

  /// The platforms on the licence.
  final List<String> platforms;
  final SocialLimits limits;
  final SocialPlan? plan;
  final List<SocialPost> planPosts;
  final List<SocialPost> recent;
  final Map<String, PostedCase> postedCases;

  bool get anyConnected =>
      (facebook?.connected ?? false) || (instagram?.connected ?? false);
}

/// One date of a plan, as the server worked it out.
class PlanSlot {
  const PlanSlot(this.slot, this.at);
  final int slot;
  final DateTime at;
}

class SocialApi {
  SocialApi(this._ref);
  final Ref _ref;

  Future<Map<String, dynamic>> _call(
    String fn,
    Map<String, dynamic> body,
  ) async {
    try {
      await _ref.read(cloudServiceProvider).ensureSignedIn();
    } catch (_) {
      throw SocialError('not_signed_in');
    }
    try {
      final res = await Supabase.instance.client.functions.invoke(
        fn,
        body: body,
      );
      final data = res.data;
      if (data is Map && data['ok'] == true)
        return data.cast<String, dynamic>();
      if (data is Map) {
        throw SocialError(
          '${data['error'] ?? 'server'}',
          data['message']?.toString(),
          data.cast<String, dynamic>(),
        );
      }
      throw SocialError('server');
    } on SocialError {
      rethrow;
    } on FunctionException catch (e) {
      final d = e.details;
      if (d is Map) {
        throw SocialError(
          '${d['error'] ?? 'server'}',
          d['message']?.toString(),
          d.cast<String, dynamic>(),
        );
      }
      throw SocialError('server', e.reasonPhrase ?? '${e.status}');
    } catch (_) {
      throw SocialError('offline');
    }
  }

  /// The login link for Facebook or Instagram, opened in the browser.
  Future<String> connectLink(String platform) async {
    final r = await _call('zernio-connect', {'platform': platform});
    return '${r['authUrl']}';
  }

  /// Disconnects Facebook or Instagram: removed at Zernio (it stops costing)
  /// and forgotten here.
  Future<void> disconnect(String platform) async {
    await _call('zernio-connect', {
      'platform': platform,
      'action': 'disconnect',
    });
  }

  /// Accounts, licence rules, the current plan and recent posts.
  Future<SocialStatus> sync() async {
    final r = await _call('zernio-sync-accounts', {});
    List<SocialPost> posts(Object? v) => [
      for (final p in (v is List ? v : const []))
        if (p is Map) SocialPost.fromJson(p),
    ];
    final used = <String, PostedCase>{};
    final pc = r['postedCases'];
    if (pc is Map) {
      pc.forEach((k, v) {
        if (v is Map) used['$k'] = PostedCase('${v['status']}', _time(v['at']));
      });
    }
    return SocialStatus(
      status: '${r['status'] ?? 'not_connected'}',
      facebook: SocialAccount.fromJson(r['facebook']),
      instagram: SocialAccount.fromJson(r['instagram']),
      platforms: [
        for (final p
            in (r['platforms'] is List
                ? r['platforms'] as List
                : const ['facebook', 'instagram']))
          '$p',
      ],
      limits: SocialLimits.fromJson(r['limits']),
      plan: SocialPlan.fromJson(r['plan']),
      planPosts: posts(r['planPosts']),
      recent: posts(r['recent']),
      postedCases: used,
    );
  }

  /// A test post, now.
  Future<SocialPost> post({
    required String caption,
    required Uint8List image,
    List<String>? platforms,
  }) async {
    final r = await _call('zernio-post', {
      'caption': caption,
      'image_base64': base64Encode(image),
      if (platforms != null) 'platforms': platforms,
    });
    return SocialPost.fromJson(r['post'] as Map);
  }

  /// Asks again for a post that was still publishing.
  Future<SocialPost> checkPost(String id) async {
    final r = await _call('zernio-post', {'post_id': id});
    return SocialPost.fromJson(r['post'] as Map);
  }

  /// Makes a plan. The server works out the dates and checks the limits.
  Future<(SocialPlan, List<PlanSlot>)> createPlan({
    required String period,
    required int everyDays,
    required String postTime, // 'HH:MM'
    required DateTime startsOn,
    required String captionTemplate,
  }) async {
    String d2(int n) => n.toString().padLeft(2, '0');
    final r = await _call('zernio-plan', {
      'action': 'create',
      'period': period,
      'every_days': everyDays,
      'post_time': postTime,
      'starts_on': '${startsOn.year}-${d2(startsOn.month)}-${d2(startsOn.day)}',
      'caption_template': captionTemplate,
    });
    final plan = SocialPlan.fromJson(r['plan'])!;
    final slots = [
      for (final s in (r['slots'] as List))
        if (s is Map)
          PlanSlot((s['slot'] as num).toInt(), _time(s['scheduled_for'])!),
    ];
    return (plan, slots);
  }

  /// Schedules one date of a plan at Zernio.
  Future<SocialPost> addPlanPost({
    required String planId,
    required int slot,
    required String caseId,
    required String caption,
    required Uint8List image,
  }) async {
    final r = await _call('zernio-plan', {
      'action': 'add_post',
      'plan_id': planId,
      'slot': slot,
      'case_id': caseId,
      'caption': caption,
      'image_base64': base64Encode(image),
    });
    return SocialPost.fromJson(r['post'] as Map);
  }

  /// Removes every post of the plan that hasn't gone out.
  Future<int> cancelPlan(String planId) async {
    final r = await _call('zernio-plan', {
      'action': 'cancel',
      'plan_id': planId,
    });
    return (r['removed'] as num?)?.toInt() ?? 0;
  }
}

final socialApiProvider = Provider<SocialApi>((ref) => SocialApi(ref));

/// Everything the Social media panel shows. Invalidate to refresh.
final socialStatusProvider = FutureProvider.autoDispose<SocialStatus>(
  (ref) => ref.read(socialApiProvider).sync(),
);

/// The plan's dates — the same rule the server uses (it re-checks).
List<DateTime> planDates({
  required String period,
  required int everyDays,
  required DateTime startsOn,
  required int hour,
  required int minute,
}) {
  final days = period == 'week' ? 7 : 30;
  return [
    for (var k = 0; k * everyDays < days; k++)
      DateTime(
        startsOn.year,
        startsOn.month,
        startsOn.day + k * everyDays,
        hour,
        minute,
      ),
  ];
}

/// Fills a caption template: {treatment} {duration} {clinic} {contact}.
String fillCaption(
  String template, {
  required String treatment,
  required String duration,
  required String clinic,
  required String contact,
}) => template
    .replaceAll('{treatment}', treatment)
    .replaceAll('{duration}', duration)
    .replaceAll('{clinic}', clinic)
    .replaceAll('{contact}', contact)
    .replaceAll(RegExp(r'[ \t]+'), ' ')
    .trim();
