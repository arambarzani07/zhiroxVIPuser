import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:zhirox/services/credit_approval_rpc.dart';

const _id = '00000000-0000-4000-8000-000000000005';
const _customer = '00000000-0000-4000-8000-000000000007';

http.Response _json(Object? value, [int status = 200]) => http.Response(
  jsonEncode(value),
  status,
  headers: {'content-type': 'application/json'},
);

CreditApprovalRpc _rpc(Future<http.Response> Function(http.Request) reply) {
  final client = SupabaseClient(
    'https://fixture.invalid',
    'fixture-public-key',
    httpClient: MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.origin, 'https://fixture.invalid');
      final response = await reply(request);
      return http.Response.bytes(
        response.bodyBytes,
        response.statusCode,
        headers: response.headers,
        request: request,
      );
    }),
  );
  addTearDown(client.dispose);
  return CreditApprovalRpc(client);
}

Future<String> _request(CreditApprovalRpc rpc) => rpc.request(
  customerId: _customer,
  debtAmount: 200,
  projectedBalance: 315,
  reason: '  manual review  ',
);

Future<Map<String, dynamic>> _decide(
  CreditApprovalRpc rpc, {
  bool approve = true,
}) => rpc.decide(requestId: _id, approve: approve, note: '  checked  ');

Matcher _message(String text) => isA<CreditApprovalFailure>().having(
  (failure) => failure.message,
  'safe Sorani message',
  contains(text),
);

void main() {
  test(
    'request sends the exact named RPC JSON and accepts UUID scalar',
    () async {
      final rpc = _rpc((request) async {
        expect(request.url.path, '/rest/v1/rpc/request_credit_approval');
        expect(jsonDecode(request.body), {
          'p_customer_id': _customer,
          'p_debt_amount': 200,
          'p_projected_balance': 315,
          'p_reason': 'manual review',
        });
        return _json(_id);
      });
      expect(await _request(rpc), _id);
    },
  );

  for (final status in ['pending', 'approved', 'rejected']) {
    test(
      'decision uses the expected path, body, and status: $status',
      () async {
        final approve = status != 'rejected';
        final rpc = _rpc((request) async {
          expect(request.url.path, '/rest/v1/rpc/decide_credit_approval');
          expect(jsonDecode(request.body), {
            'p_request_id': _id,
            'p_decision': approve ? 'approved' : 'rejected',
            'p_note': 'checked',
          });
          return _json({'status': status, 'required_approvals': 2});
        });
        expect((await _decide(rpc, approve: approve))['status'], status);
      },
    );
  }

  for (final (code, label, message) in [
    ('P0001', 'credit_approval_expired', 'ماوەی ئەم داواکارییە تەواو بووە'),
    ('22023', 'credit_projection_changed', 'باڵانسی کڕیار گۆڕاوە'),
    ('55000', 'credit_balance_unavailable', 'نەتوانرا باڵانسی کڕیار'),
    ('42501', 'forbidden', 'دەسەڵاتی ئەم کردارەت نییە'),
    ('P0001', 'already_decided', 'پێشتر تۆمار کراوە'),
    ('P0001', 'request_not_found', 'داواکارییەکە بەردەست نییە'),
    ('P0001', 'approval_not_required', 'پێویستی بە داواکاریی پەسەندکردن نییە'),
    ('42501', 'requester_cannot_self_approve', 'ناتوانیت داواکاریی خۆت'),
  ]) {
    test('pinned SDK decodes $label without leaking server details', () async {
      final rpc = _rpc(
        (_) async => _json({
          'code': code,
          'message': label,
          'details': 'fixture private detail',
          'hint': 'fixture private hint',
        }, code == '42501' ? 403 : 400),
      );
      await expectLater(_decide(rpc), throwsA(_message(message)));
    });
  }

  test('unknown message with known code is not treated as expiry', () async {
    final rpc = _rpc(
      (_) async => _json({
        'code': 'P0001',
        'message': 'credit_approval_expired fixture private detail',
      }, 400),
    );
    await expectLater(_decide(rpc), throwsA(_message('پشتڕاست نەکرایەوە')));
  });

  for (final value in [
    null,
    '',
    {'id': _id},
  ]) {
    test(
      'ambiguous request success body $value is not confirmed or retried',
      () async {
        var calls = 0;
        final rpc = _rpc((_) async {
          calls++;
          return _json(value);
        });
        await expectLater(
          _request(rpc),
          throwsA(_message('لیستی داواکارییەکان')),
        );
        expect(calls, 1);
      },
    );
  }

  test('contradictory decision success body is not confirmed', () async {
    final rpc = _rpc((_) async => _json({'status': 'rejected'}));
    await expectLater(_decide(rpc), throwsA(_message('پشتڕاست نەکرایەوە')));
  });

  test(
    'network failure stays unconfirmed and does not repeat the POST',
    () async {
      var calls = 0;
      final rpc = _rpc((_) async {
        calls++;
        throw http.ClientException('fixture private error');
      });
      await expectLater(_request(rpc), throwsA(_message('پشتڕاست نەکرایەوە')));
      expect(calls, 1);
    },
  );
  test('ambiguous server error does not retry a credit decision', () async {
    var calls = 0;
    final rpc = _rpc((_) async {
      calls++;
      return http.Response('fixture unavailable', 503);
    });
    await expectLater(_decide(rpc), throwsA(_message('پشتڕاست نەکرایەوە')));
    expect(calls, 1);
  });
}
