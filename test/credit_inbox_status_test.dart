import 'package:flutter_test/flutter_test.dart';
import 'package:zhirox/services/credit_inbox_status.dart';

void main() {
  test('only an actionable request can present review buttons', () {
    expect(CreditInboxStatus.fromApi('pending').canDecide, isTrue);
    for (final raw in [
      'expired',
      'awaiting_other_reviewer',
      'already_reviewed',
      'approved',
      'rejected',
      'consumed',
      'PENDING',
      null,
      1,
    ]) {
      expect(CreditInboxStatus.fromApi(raw).canDecide, isFalse, reason: '$raw');
    }
  });
  test('the three synthetic review states get explicit Sorani labels', () {
    expect(CreditInboxStatus.fromApi('expired').label, 'بەسەرچوو');
    expect(
      CreditInboxStatus.fromApi('awaiting_other_reviewer').label,
      'چاوەڕێی پەسەندکەر',
    );
    expect(
      CreditInboxStatus.fromApi('already_reviewed').label,
      'بڕیارت تۆمار کراوە',
    );
    expect(
      CreditInboxStatus.fromApi('server_detail_marker').label,
      'دۆخی نادیار',
    );
  });
}
