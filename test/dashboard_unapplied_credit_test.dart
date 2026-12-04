import 'package:flutter_test/flutter_test.dart';
import 'package:zhirox/services/pb_service.dart';

void main() {
  test('unapplied dashboard credit preserves unknown and exact nonnegative amounts', () {
    expect(PBService.nonnegativeDashboardCredit(null), isNull);
    expect(PBService.nonnegativeDashboardCredit('invalid'), isNull);
    expect(PBService.nonnegativeDashboardCredit(-1), isNull);
    expect(PBService.nonnegativeDashboardCredit(double.nan), isNull);
    expect(PBService.nonnegativeDashboardCredit(double.infinity), isNull);
    expect(PBService.nonnegativeDashboardCredit(0), 0.0);
    expect(PBService.nonnegativeDashboardCredit('1569750.00'), 1569750.0);
  });
}
