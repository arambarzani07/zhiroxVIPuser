import 'package:flutter_test/flutter_test.dart';
import 'package:zhirox/utils/owner_command_matcher.dart';

void main() {
  test('Sorani commands find the existing backup destination', () {
    expect(OwnerCommandMatcher.matches('پاشەکەوت بپشکنە', 'کۆنترۆڵی داتابەیس'), isTrue);
    expect(OwnerCommandMatcher.matches('پاشەکەوت بپشکنە', 'ناوەندی پاراستن'), isFalse);
  });

  test('normalizes Arabic variants and Latin case', () {
    expect(OwnerCommandMatcher.matches('ماركێت', 'بەڕێوەبەرانی مارکێت'), isTrue);
    expect(OwnerCommandMatcher.matches('BACKUP', 'کۆنترۆڵی داتابەیس'), isTrue);
  });

  test('unknown and empty commands do not resolve to arbitrary destinations', () {
    expect(OwnerCommandMatcher.matches('سڕینەوەی هەموو داتا', 'کۆنترۆڵی داتابەیس'), isFalse);
    expect(OwnerCommandMatcher.matches('هەموو بپشکنە', 'کۆنترۆڵی داتابەیس'), isFalse);
    expect(OwnerCommandMatcher.matches('', 'کۆنترۆڵی داتابەیس'), isFalse);
  });
}
