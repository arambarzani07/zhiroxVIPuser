/// Read-only interpretation of the existing owner health overview.
enum OwnerHealthLevel { attention, unknown, clear }

class OwnerHealthFinding {
  const OwnerHealthFinding(this.label, this.detail, this.level);
  final String label;
  final String detail;
  final OwnerHealthLevel level;
}

class OwnerHealthAssessment {
  const OwnerHealthAssessment(this.findings, this.checkedAt);
  final List<OwnerHealthFinding> findings;
  final DateTime? checkedAt;

  int get attentionCount =>
      findings.where((item) => item.level == OwnerHealthLevel.attention).length;

  int get unknownCount =>
      findings.where((item) => item.level == OwnerHealthLevel.unknown).length;

  static int? count(dynamic value) {
    final number = value is num ? value : num.tryParse(value?.toString() ?? '');
    if (number == null || !number.isFinite || number < 0 || number % 1 != 0) {
      return null;
    }
    return number.toInt();
  }

  factory OwnerHealthAssessment.fromOverview(Map<String, dynamic> overview) {
    final findings = <OwnerHealthFinding>[];
    final checkedAt = DateTime.tryParse(overview['checked_at']?.toString() ?? '');
    final database = overview['database_ok'];
    findings.add(OwnerHealthFinding(
      'پەیوەندیی داتابەیس',
      database == true
          ? 'API ـی تەندروستی وەڵامی سەرکەوتووی داوەتەوە.'
          : database == false
              ? 'سەرەتا پەیوەندیی داتابەیس بپشکنە.'
              : 'دۆخی پەیوەندی پشتڕاست نەکراوەتەوە.',
      database == true
          ? OwnerHealthLevel.clear
          : database == false
              ? OwnerHealthLevel.attention
              : OwnerHealthLevel.unknown,
    ));

    void evaluate(String key, String label, String advice, String noIssue) {
      final value = count(overview[key]);
      findings.add(OwnerHealthFinding(
        label,
        value == null ? 'زانیاریی پشتڕاستکراو بەردەست نییە.' : value > 0 ? '$value — $advice' : noIssue,
        value == null
            ? OwnerHealthLevel.unknown
            : value > 0
                ? OwnerHealthLevel.attention
                : OwnerHealthLevel.clear,
      ));
    }

    evaluate('backup_stale_tenants', 'پاشەکەوت',
        'ڕاپۆرتی پاشەکەوتی کۆن یان نەبوو؛ ناوەندی پاشەکەوت بپشکنە.',
        'لە پێوەری ئێستادا پاشەکەوتی کۆن تۆمار نەکراوە؛ ئەمە تاقیکردنەوەی گەڕاندنەوە نییە.');
    evaluate('billing_failed_30d', 'پارەدانی بەشداری',
        'پارەدانی شکست‌هێناو لە ٣٠ ڕۆژی ڕابردوو؛ هۆکارەکان بپشکنە.',
        'لە ڕاپۆرتی ٣٠ ڕۆژدا شکستی پارەدان تۆمار نەکراوە.');
    evaluate('billing_pending_30d', 'پارەدانی چاوەڕوان',
        'پارەدانی چاوەڕوان لە ٣٠ ڕۆژی ڕابردوو؛ دۆخی بەشداری بپشکنە.',
        'لە ڕاپۆرتی ٣٠ ڕۆژدا پارەدانی چاوەڕوان تۆمار نەکراوە.');

    return OwnerHealthAssessment(List.unmodifiable(findings), checkedAt);
  }
}
