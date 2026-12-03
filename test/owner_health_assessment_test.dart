import 'package:flutter_test/flutter_test.dart';
import 'package:zhirox/utils/owner_health_assessment.dart';

void main() {
  test('reported issues and missing metrics remain distinct', () {
    final assessment = OwnerHealthAssessment.fromOverview({
      'database_ok': true,
      'checked_at': '2026-12-01T08:00:00Z',
      'backup_stale_tenants': 2,
      'billing_failed_30d': 0,
    });
    expect(assessment.attentionCount, 1);
    expect(assessment.unknownCount, 1);
    expect(assessment.checkedAt, isNotNull);
  });

  test('absent evidence is never interpreted as zero or healthy', () {
    final assessment = OwnerHealthAssessment.fromOverview({});
    expect(assessment.unknownCount, 4);
    expect(assessment.attentionCount, 0);
    expect(assessment.checkedAt, isNull);
  });

  test('invalid count values fail closed', () {
    for (final invalid in [null, -1, 1.5, double.infinity, 'bad', true]) {
      expect(OwnerHealthAssessment.count(invalid), isNull);
    }
    expect(OwnerHealthAssessment.count('2'), 2);
    expect(OwnerHealthAssessment.count(0), 0);
  });

  test('reported failed database and positive counts demand attention', () {
    final assessment = OwnerHealthAssessment.fromOverview({
      'database_ok': false,
      'backup_stale_tenants': 1,
      'billing_failed_30d': 2,
      'billing_pending_30d': 3,
    });
    expect(assessment.attentionCount, 4);
    expect(assessment.unknownCount, 0);
  });
}
