import '../data/help_models.dart';

/// Search over the help saved on this computer. Pure Dart, no internet.
///
/// Forgiving on purpose: staff type fast, in English and Roman Urdu, with
/// typos. "mareez", "mariz" and "marez" find the same article; one wrong
/// letter in a longer word ("appointmnt") still matches.

/// Lower-case, letters and digits only, light Roman Urdu spelling folding.
String helpNormalize(String s) {
  var t = s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9؀-ۿ]+'), ' ');
  t = t
      .replaceAll('ee', 'i')
      .replaceAll('ea', 'i')
      .replaceAll('oo', 'u')
      .replaceAll('ou', 'u')
      .replaceAll('aa', 'a')
      .replaceAll('ph', 'f')
      .replaceAll('kh', 'k')
      .replaceAll('gh', 'g');
  // collapse doubled letters: appointment → apointment, bill → bil
  t = t.replaceAllMapped(RegExp(r'([a-z])\1+'), (m) => m[1]!);
  return t.replaceAll(RegExp(r'\s+'), ' ').trim();
}

List<String> helpTokens(String s) =>
    helpNormalize(s).split(' ').where((w) => w.isNotEmpty).toList();

/// Words too common to search on.
const _stop = {
  'a',
  'an',
  'the',
  'to',
  'of',
  'in',
  'on',
  'for',
  'and',
  'or',
  'is',
  'it',
  'how',
  'do',
  'i',
  'my',
  'can',
  'kaise',
  'kese',
  'kesy',
  'kaisy',
  'kya',
  'ka',
  'ki',
  'ke',
  'ko',
  'se',
  'me',
  'mein',
  'hai',
  'karna',
  'krna',
  'karen',
};

/// At most one letter different (insert, delete or change).
bool _withinOne(String a, String b) {
  if (a == b) return true;
  final la = a.length, lb = b.length;
  if ((la - lb).abs() > 1) return false;
  var i = 0, j = 0, edits = 0;
  while (i < la && j < lb) {
    if (a.codeUnitAt(i) == b.codeUnitAt(j)) {
      i++;
      j++;
      continue;
    }
    if (++edits > 1) return false;
    if (la > lb) {
      i++;
    } else if (lb > la) {
      j++;
    } else {
      i++;
      j++;
    }
  }
  return edits + (la - i) + (lb - j) <= 1;
}

/// How well one query word matches a list of words: 3 exact, 2 starts-with,
/// 1 close (typo), 0 none.
int _wordScore(String q, List<String> words) {
  var best = 0;
  for (final w in words) {
    if (w == q) return 3;
    if (q.length >= 2 && w.startsWith(q)) {
      best = best < 2 ? 2 : best;
    } else if (q.length >= 4 && w.length >= 4 && _withinOne(q, w)) {
      best = best < 1 ? 1 : best;
    }
  }
  return best;
}

class HelpHit {
  const HelpHit(this.article, this.score);
  final HelpArticle article;
  final int score;
}

/// Pre-split text of one article, so typing stays fast with many articles.
class _Indexed {
  _Indexed(this.article)
    : title = helpTokens(article.title),
      keywords = helpTokens(article.keywords),
      summary = helpTokens(article.summary),
      body = helpTokens(article.steps.map((s) => s.text).join(' '));
  final HelpArticle article;
  final List<String> title, keywords, summary, body;
}

/// Every article that matches ALL the meaningful words, best first.
/// Articles of [preferScreen] get a small push up.
List<HelpHit> searchHelp(
  List<HelpArticle> articles,
  String query, {
  String? preferScreen,
  int limit = 40,
}) {
  final words = helpTokens(query).where((w) => !_stop.contains(w)).toList();
  final q = words.isEmpty ? helpTokens(query) : words;
  if (q.isEmpty) return const [];

  final hits = <HelpHit>[];
  for (final a in articles) {
    final ix = _Indexed(a);
    var total = 0;
    var all = true;
    for (final w in q) {
      final s =
          _wordScore(w, ix.title) * 5 +
          _wordScore(w, ix.keywords) * 3 +
          _wordScore(w, ix.summary) * 2 +
          _wordScore(w, ix.body);
      if (s == 0) {
        all = false;
        break;
      }
      total += s;
    }
    if (!all) continue;
    if (preferScreen != null && a.screen == preferScreen) total += 4;
    hits.add(HelpHit(a, total));
  }
  hits.sort((x, y) {
    final s = y.score.compareTo(x.score);
    return s != 0 ? s : x.article.sort.compareTo(y.article.sort);
  });
  return hits.length > limit ? hits.sublist(0, limit) : hits;
}
