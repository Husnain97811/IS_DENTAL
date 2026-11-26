/// DentOS Help Center — the data the help panel shows.
///
/// Articles come from the `help-feed` Edge Function (only for a genuine
/// licence) and are kept on this computer inside the encrypted database,
/// so help also works without internet.
library;

/// One step of an article: a line of text, optionally with a picture
/// (a path inside the private `help-images` bucket, e.g. `patients/add-1.png`).
class HelpStep {
  const HelpStep(this.text, {this.image});
  final String text;
  final String? image;

  /// Accepts `"Open Patients."` or `{"text": "...", "image": "patients/add-1.png"}`.
  static HelpStep? fromJson(Object? v) {
    if (v is String) {
      final t = v.trim();
      return t.isEmpty ? null : HelpStep(t);
    }
    if (v is Map) {
      final t = '${v['text'] ?? ''}'.trim();
      final img = cleanHelpImagePath(v['image']);
      if (t.isEmpty && img == null) return null;
      return HelpStep(t, image: img);
    }
    return null;
  }

  Object toJson() => image == null ? text : {'text': text, 'image': image};
}

/// A picture path we are willing to store and open: no `..`, no odd
/// characters, no leading slash. Anything else is ignored.
String? cleanHelpImagePath(Object? v) {
  if (v is! String) return null;
  final p = v.trim().replaceFirst(RegExp(r'^/+'), '');
  if (p.isEmpty || p.length > 200 || p.contains('..')) return null;
  if (!RegExp(r'^[A-Za-z0-9_\-./]+$').hasMatch(p)) return null;
  return p;
}

class HelpArticle {
  const HelpArticle({
    required this.id,
    required this.slug,
    required this.screen,
    required this.title,
    this.summary = '',
    this.steps = const [],
    this.keywords = '',
    this.hasVideo = false,
    this.sort = 100,
    required this.updatedAt,
  });

  final String id;
  final String slug;

  /// Which screen it helps with: `appointments`, `patients`, … or `general`.
  final String screen;
  final String title;
  final String summary;
  final List<HelpStep> steps;

  /// Extra search words (English + Roman Urdu). Never shown.
  final String keywords;

  /// There is a private video for this article. The file itself is never
  /// sent to the PC — a 15-minute link is asked for when someone presses play.
  final bool hasVideo;
  final int sort;
  final DateTime updatedAt;

  bool get isValid => id.isNotEmpty && title.isNotEmpty;

  Iterable<String> get imagePaths =>
      steps.map((s) => s.image).whereType<String>();

  factory HelpArticle.fromJson(Map m) {
    final raw = m['steps'];
    return HelpArticle(
      id: '${m['id'] ?? ''}',
      slug: '${m['slug'] ?? ''}',
      screen: '${m['screen'] ?? 'general'}'.trim().isEmpty
          ? 'general'
          : '${m['screen']}'.trim(),
      title: '${m['title'] ?? ''}'.trim(),
      summary: '${m['summary'] ?? ''}'.trim(),
      steps: [
        for (final s in raw is List ? raw : const [])
          if (HelpStep.fromJson(s) case final step?) step,
      ],
      keywords: '${m['keywords'] ?? ''}',
      hasVideo: m['has_video'] == true,
      sort: (m['sort'] as num?)?.toInt() ?? 100,
      updatedAt:
          DateTime.tryParse('${m['updated_at'] ?? ''}') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'slug': slug,
    'screen': screen,
    'title': title,
    'summary': summary,
    'steps': [for (final s in steps) s.toJson()],
    'keywords': keywords,
    'has_video': hasVideo,
    'sort': sort,
    'updated_at': updatedAt.toIso8601String(),
  };
}

/// Why help could not be updated or a video could not start.
class HelpError implements Exception {
  const HelpError(this.code);
  final String code;

  /// True when the saved help is still fine to show (only the update failed).
  bool get canShowSaved => code == 'offline' || code == 'server';

  String get message => switch (code) {
    'offline' =>
      'No internet right now — showing the help saved on this computer.',
    'no_licence' => 'Finish setting up DentOS to get help.',
    'invalid_licence' =>
      "Help couldn't confirm this computer's licence. Please contact support.",
    'expired' => 'Your DentOS subscription has ended. Renew to get help.',
    'suspended' => 'This clinic is suspended. Please contact Inover Studio.',
    'no_video' => "This video isn't available right now.",
    _ => "Help couldn't be updated right now. Please try again later.",
  };

  @override
  String toString() => 'HelpError($code)';
}

/// Everything the help panel needs, in one value.
class HelpLibrary {
  const HelpLibrary({
    this.articles = const [],
    this.syncing = false,
    this.error,
    this.syncedAt,
  });

  final List<HelpArticle> articles;
  final bool syncing;
  final HelpError? error;
  final DateTime? syncedAt;

  HelpLibrary copyWith({
    List<HelpArticle>? articles,
    bool? syncing,
    HelpError? error,
    bool clearError = false,
    DateTime? syncedAt,
  }) => HelpLibrary(
    articles: articles ?? this.articles,
    syncing: syncing ?? this.syncing,
    error: clearError ? null : (error ?? this.error),
    syncedAt: syncedAt ?? this.syncedAt,
  );
}
