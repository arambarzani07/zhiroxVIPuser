import 'package:supabase_flutter/supabase_flutter.dart';

/// The named request/decision API shared by the debt form and approval inbox.
class CreditApprovalRpc {
  CreditApprovalRpc(this._client);

  final SupabaseClient _client;
  static final _requestId = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  Future<String> request({
    required String customerId,
    required double debtAmount,
    required double projectedBalance,
    required String reason,
  }) async {
    final result = await _call('request_credit_approval', {
      'p_customer_id': customerId,
      'p_debt_amount': debtAmount,
      'p_projected_balance': projectedBalance,
      'p_reason': reason.trim(),
    });
    if (result is String && _requestId.hasMatch(result)) return result;
    throw const CreditApprovalFailure.unconfirmed();
  }

  Future<Map<String, dynamic>> decide({
    required String requestId,
    required bool approve,
    required String note,
  }) async {
    final result = await _call('decide_credit_approval', {
      'p_request_id': requestId,
      'p_decision': approve ? 'approved' : 'rejected',
      'p_note': note.trim(),
    });
    if (result is Map<String, dynamic> &&
        (approve
            ? const {'pending', 'approved'}.contains(result['status'])
            : result['status'] == 'rejected')) {
      return result;
    }
    throw const CreditApprovalFailure.unconfirmed();
  }

  Future<dynamic> _call(String name, Map<String, dynamic> params) async {
    try {
      return await _client.rpc(name, params: params);
    } on PostgrestException catch (e) {
      throw CreditApprovalFailure.fromServer(e);
    } on Exception {
      // A transport failure does not prove the server transaction failed.
      throw const CreditApprovalFailure.unconfirmed();
    }
  }
}

/// Only exact SQLSTATE/message pairs are classified. Internal server details
/// are not shown in the app, and unknown results are not reported as success.
class CreditApprovalFailure implements Exception {
  const CreditApprovalFailure._(this.message);

  const CreditApprovalFailure.unconfirmed()
    : this._(
        'ئەنجامی کردارەکە پشتڕاست نەکرایەوە. پێش دووبارەکردنەوە، لیستی داواکارییەکان بپشکنە.',
      );

  factory CreditApprovalFailure.fromServer(PostgrestException error) {
    return switch ((error.code, error.message)) {
      ('P0001', 'credit_approval_expired') => const CreditApprovalFailure._(
        'ماوەی ئەم داواکارییە تەواو بووە. داواکارییەکی نوێ بنێرە.',
      ),
      ('22023', 'credit_projection_changed') => const CreditApprovalFailure._(
        'باڵانسی کڕیار گۆڕاوە. باڵانسی نوێ بپشکنە و داواکارییەکی نوێ بنێرە.',
      ),
      ('55000', 'credit_balance_unavailable') => const CreditApprovalFailure._(
        'نەتوانرا باڵانسی کڕیار پشتڕاست بکرێتەوە. دواتر دووبارە هەوڵ بدە.',
      ),
      ('P0001', 'already_decided') => const CreditApprovalFailure._(
        'بڕیارت بۆ ئەم داواکارییە پێشتر تۆمار کراوە.',
      ),
      ('P0001', 'request_not_found') => const CreditApprovalFailure._(
        'داواکارییەکە بەردەست نییە. لیستەکە نوێ بکەرەوە.',
      ),
      ('P0001', 'approval_not_required') => const CreditApprovalFailure._(
        'ئەم قەرزە ئێستا پێویستی بە داواکاریی پەسەندکردن نییە. دۆخی قەرزەکە دووبارە بپشکنە.',
      ),
      ('42501', 'requester_cannot_self_approve') => const CreditApprovalFailure._(
        'ناتوانیت داواکاریی خۆت پەسەند بکەیت. کەسێکی تری دەسەڵاتدار پێویستە بڕیار بدات.',
      ),
      ('42501', 'forbidden') => const CreditApprovalFailure._(
        'دەسەڵاتی ئەم کردارەت نییە.',
      ),
      _ => const CreditApprovalFailure.unconfirmed(),
    };
  }

  final String message;
}
