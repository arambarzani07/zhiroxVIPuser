/// The inbox RPC returns a display state for the current reviewer.
enum CreditInboxStatus {
  pending('چاوەڕوانە'),
  expired('بەسەرچوو'),
  awaitingOtherReviewer('چاوەڕێی پەسەندکەر'),
  alreadyReviewed('بڕیارت تۆمار کراوە'),
  approved('پەسەندکراو'),
  rejected('ڕەتکراوە'),
  consumed('بەکارهاتوو'),
  unknown('دۆخی نادیار');

  const CreditInboxStatus(this.label);
  final String label;

  bool get canDecide => this == pending;

  static CreditInboxStatus fromApi(Object? raw) => switch (raw) {
    'pending' => pending,
    'expired' => expired,
    'awaiting_other_reviewer' => awaitingOtherReviewer,
    'already_reviewed' => alreadyReviewed,
    'approved' => approved,
    'rejected' => rejected,
    'consumed' => consumed,
    _ => unknown,
  };
}
