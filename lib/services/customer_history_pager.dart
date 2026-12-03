import 'dart:collection';

/// Tracks a customer history query while refreshes and offset pages overlap.
/// Identity is used only to deduplicate records already returned by the API.
class CustomerHistoryPager<T> {
  CustomerHistoryPager(this._idOf);

  final String Function(T) _idOf;
  final List<T> _items = [];
  final Set<String> _ids = {};
  int _page = 0;
  int _totalPages = 0;
  int _totalItems = 0;
  HistoryPageRequest? _request;

  late final List<T> items = UnmodifiableListView<T>(_items);
  int get length => _items.length;
  int get totalItems => _totalItems;
  bool get hasMore => _page < _totalPages;
  bool get isLoadingMore => _request != null;

  void reset(
    List<T> firstPage, {
    required int totalItems,
    required int totalPages,
  }) {
    _request = null; // Any older response is now irrelevant.
    _page = 1;
    _totalItems = totalItems;
    _totalPages = totalPages;
    _items.clear();
    _ids.clear();
    _add(firstPage);
  }

  HistoryPageRequest? beginNext() {
    if (_request != null || !hasMore) return null;
    return _request = HistoryPageRequest._(_page + 1);
  }

  bool isCurrent(HistoryPageRequest request) => identical(request, _request);

  bool complete(
    HistoryPageRequest request,
    List<T> page, {
    required int totalItems,
    required int totalPages,
  }) {
    if (!isCurrent(request)) return false;
    _request = null;
    _page = request.page;
    _totalItems = totalItems;
    _totalPages = totalPages;
    _add(page);
    return true;
  }

  bool fail(HistoryPageRequest request) {
    if (!isCurrent(request)) return false;
    _request = null;
    return true;
  }

  void _add(List<T> items) {
    for (final item in items) {
      final id = _idOf(item);
      if (id.isEmpty || _ids.add(id)) _items.add(item);
    }
  }
}

class HistoryPageRequest {
  HistoryPageRequest._(this.page);
  final int page;
}
