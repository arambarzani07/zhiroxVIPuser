import 'package:flutter_test/flutter_test.dart';
import 'package:zhirox/services/customer_history_pager.dart';

void main() {
  test('refresh invalidates both an old page and its loading state', () {
    final pager = CustomerHistoryPager<String>((id) => id);
    pager.reset(['old'], totalItems: 2, totalPages: 2);
    final oldPage = pager.beginNext()!;
    pager.reset(['fresh'], totalItems: 2, totalPages: 2);
    final freshPage = pager.beginNext()!;
    expect(
      pager.complete(oldPage, ['stale'], totalItems: 2, totalPages: 2),
      isFalse,
    );
    expect(pager.fail(oldPage), isFalse);
    expect(pager.isLoadingMore, isTrue);
    expect(
      pager.complete(freshPage, ['later'], totalItems: 2, totalPages: 2),
      isTrue,
    );
    expect(pager.items, ['fresh', 'later']);
  });

  test('duplicates cannot keep paging beyond the reported last page', () {
    final pager = CustomerHistoryPager<String>((id) => id);
    pager.reset(['one'], totalItems: 4, totalPages: 2);
    expect(pager.beginNext()!.page, 2);
    expect(pager.beginNext(), isNull);
    // Failure keeps the same page available for an explicit retry.
    pager.reset(['one'], totalItems: 4, totalPages: 2);
    final attempt = pager.beginNext()!;
    expect(pager.fail(attempt), isTrue);
    final retry = pager.beginNext()!;
    expect(retry.page, 2);
    expect(
      pager.complete(
        retry,
        ['one', 'two', 'two'],
        totalItems: 4,
        totalPages: 2,
      ),
      isTrue,
    );
    expect(pager.items, ['one', 'two']);
    expect(pager.totalItems, 4);
    expect(pager.hasMore, isFalse);
  });
}
