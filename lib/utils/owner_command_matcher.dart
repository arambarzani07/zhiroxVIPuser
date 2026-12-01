/// Deterministic, local Sorani command discovery. No network or execution.
class OwnerCommandMatcher {
  const OwnerCommandMatcher._();

  static const _aliases = <String, String>{
    'تەندروستی و تۆماری سیستەم': 'دۆخ چاودێری پشکنین هەڵە تۆمار health status audit',
    'ژێرخانی سیستەم': 'سێرڤەر خزمەتگوزاری api server infrastructure',
    'دۆمەین و پاراستنی پەیوەندی': 'دۆمەین بڕوانامە domain ssl',
    'بەڕێوەبەرانی مارکێت': 'مارکێت بەڕێوەبەر هەژمار market admin',
    'کۆنترۆڵی پلاتفۆرم': 'مارکێت پلاتفۆرم سنوور platform tenant',
    'پلان و تایبەتمەندی': 'پلان تایبەتمەندی مۆڵەت plan entitlement',
    'بەشداری و پارەدان': 'بەشداری نوێکردنەوە subscription billing',
    'ئامادەیی مارکێتەکان': 'مارکێت ئامادەیی readiness',
    'پشتیوانی': 'یارمەتی داواکاری support ticket',
    'ناسنامە و ڕووکار': 'لۆگۆ ڕەنگ دیزاین branding',
    'مۆڵەتی هێنانەژوورەوە': 'هاوردەکردن import csv',
    'دەسەڵاتەکانی خاوەن': 'دەسەڵات مۆڵەت permission owner',
    'هەژمار و ئامێر': 'ئامێر هەژمار گەڕاندنەوە device recovery',
    'ناوەندی پاراستن': 'ئاسایش پاراستن دانیشتن security session',
    'سیاسەت و پابەندبوون': 'سیاسەت پابەندبوون policy compliance',
    'ڕووداوەکان': 'مەترسی ڕووداو incident',
    'بەڕێوەبردنی کردارەکان': 'فرمان چاککردنەوە ڕاگەیاندن maintenance operations',
    'ناوەندی کارە خۆکارەکان': 'خۆکاری خۆکار automation autopilot',
    'بۆتی تێلەگرام': 'تێلەگرام بۆت telegram bot',
    'کۆنترۆڵی داتابەیس': 'داتا داتابەیس پاشەکەوت گەڕاندنەوە backup restore database',
    'نوێکردنەوەی سیستەم': 'وەشان بڵاوکردنەوە نوێکردنەوە update release ipa',
  };

  static const _stopWords = <String>{
    'بپشکنە', 'بکە', 'بکەوە', 'بدۆزەوە', 'نیشان', 'بدە', 'بزانە',
    'هەموو', 'تکایە', 'دۆخی', 'دەوێت', 'بۆ', 'لە', 'و', 'the',
    'show', 'check', 'open', 'please',
  };

  static String normalize(String value) => value
      .toLowerCase()
      .replaceAll('ي', 'ی')
      .replaceAll('ى', 'ی')
      .replaceAll('ك', 'ک')
      .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640\u200C\u200D]'), '')
      .replaceAll(RegExp(r'[^a-z0-9\u0600-\u06FF\s]'), ' ')
      .replaceAll(RegExp(r'[،؛؟]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static bool matches(String query, String label) {
    final terms = normalize(query)
        .split(' ')
        .where((term) => term.isNotEmpty && !_stopWords.contains(term))
        .toList();
    if (terms.isEmpty) return false;
    final searchable = normalize('$label ${_aliases[label] ?? ''}');
    // All substantive words must match. Unknown text cannot execute anything.
    return terms.every((term) => searchable.contains(term));
  }
}
