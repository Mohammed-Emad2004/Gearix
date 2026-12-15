import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/core/network/api_client.dart';
import 'package:hardware_app/core/network/api_exception.dart';
import 'package:hardware_app/data/repositories/refunds_repository.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('admin order filters are sent to the server with pagination', () async {
    late Uri requested;
    final api = ApiClient(
      baseUri: Uri.parse('https://gearix.invalid'),
      client: MockClient((request) async {
        requested = request.url;
        return http.Response(
          jsonEncode({
            'page': 1,
            'pageSize': 25,
            'totalCount': 1,
            'canWrite': true,
            'items': [
              {
                'orderId': 42,
                'createdAtUtc': '2026-12-15T00:00:00Z',
                'fulfillmentStatus': 'Shipped',
                'paymentStatus': 'PartiallyRefunded',
                'currency': 'EGP',
                'total': 100,
                'refundStatus': 'Unknown',
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    )..setBearerToken('test-only');
    final result = await RefundsRepository(api)
        .getOrders(paymentStatus: 'PartiallyRefunded', refundStatus: 'Unknown');
    expect(result.items.single.id, 42);
    expect(result.items.single.fulfillmentStatus, 'Shipped');
    expect(requested.path, '/api/admin/orders');
    expect(requested.queryParameters['paymentStatus'], 'PartiallyRefunded');
    expect(requested.queryParameters['refundStatus'], 'Unknown');
    expect(requested.queryParameters['pageSize'], '25');
    api.close();
  });

  test(
    'refund history retains transitions and independently nullable timestamps',
    () {
      final value = RefundRecord.fromJson({
        'request': {
          'id': 'refund-1',
          'orderId': 7,
          'originalTransactionId': 'charge-tx',
          'amountMinor': 2500,
          'currencyCode': 'EGP',
          'status': 'NeedsReview',
          'requiresSecondApproval': false,
          'dispatchDeadlineUtc': '2026-12-15T00:00:00Z',
          'safeDiagnosticCode': 'provider_outcome_unknown',
          'providerRefundReference': null,
          'reasonCategory': 'GoodwillAdjustment',
          'createdAtUtc': null,
          'updatedAtUtc': null,
        },
        'requestedByUserId': 'admin-a',
        'approvedByUserId': 'admin-b',
        'reasonCategory': 'GoodwillAdjustment',
        'reasonDetail': 'Approved test fixture reason',
        'providerRefundReference': null,
        'resultTransactionId': null,
        'transitions': [
          {
            'sequenceNumber': 1,
            'fromStatus': 'Reserved',
            'toStatus': 'NeedsReview',
            'actorType': 'AdminUser',
            'actorUserId': 'admin-b',
            'triggerSource': 'ApiCreate',
            'safeReasonCode': 'review_required',
            'createdAtUtc': '2026-12-15T00:01:00Z',
          },
        ],
      });
      expect(value.status, 'NeedsReview');
      expect(value.providerRefundReference, isNull);
      expect(value.createdAtUtc, isNull);
      expect(value.updatedAtUtc, isNull);
      expect(value.transitions.single.to, 'NeedsReview');
    },
  );

  test(
    'new refund carries one Idempotency-Key; repeat has stable key value',
    () async {
      final key = RefundsRepository.newIdempotencyKey('one-confirmed-submit');
      expect(RefundsRepository.newIdempotencyKey('one-confirmed-submit'), key);
      late String receivedKey;
      late Map<String, dynamic> body;
      final api = ApiClient(
        baseUri: Uri.parse('https://gearix.invalid'),
        client: MockClient((request) async {
          receivedKey = request.headers['Idempotency-Key']!;
          body = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'id': 'refund-1',
              'orderId': 7,
              'originalTransactionId': 'tx-1',
              'amountMinor': 1000,
              'currencyCode': 'EGP',
              'status': 'Reserved',
              'requiresSecondApproval': true,
              'dispatchDeadlineUtc': '2026-12-15T00:00:00Z',
              'safeDiagnosticCode': null,
            }),
            202,
            headers: {'content-type': 'application/json'},
          );
        }),
      )..setBearerToken('test-only');
      final record = await RefundsRepository(api).create(
        orderId: 7,
        chargeId: 'tx-1',
        amountMinor: 1000,
        reasonCategory: 'GoodwillAdjustment',
        reasonDetail: 'Fixture reason for testing',
        idempotencyKey: key,
      );
      expect(receivedKey, key);
      expect(body['amountMinor'], 1000);
      expect(record.status, 'Reserved');
      api.close();
    },
  );

  for (final status in [401, 403, 409]) {
    test(
      'refund reads preserve HTTP $status authorization/conflict errors',
      () async {
        final api = ApiClient(
          baseUri: Uri.parse('https://gearix.invalid'),
          client: MockClient(
            (_) async => http.Response(
              jsonEncode({'code': 'refund_test_error'}),
              status,
              headers: {'content-type': 'application/json'},
            ),
          ),
        )..setBearerToken('test-only');
        await expectLater(
          RefundsRepository(api).getHistory(7),
          throwsA(
            isA<ApiHttpException>().having(
              (e) => e.statusCode,
              'statusCode',
              status,
            ),
          ),
        );
        api.close();
      },
    );
  }

  test(
    'reconcile targets the existing request and never calls refund creation',
    () async {
      final calls = <String>[];
      final api = ApiClient(
        baseUri: Uri.parse('https://gearix.invalid'),
        client: MockClient((request) async {
          calls.add('${request.method} ${request.url.path}');
          return http.Response(
            jsonEncode({
              'id': 'refund-1',
              'orderId': 7,
              'originalTransactionId': 'tx-1',
              'amountMinor': 1000,
              'currencyCode': 'EGP',
              'status': 'Pending',
              'requiresSecondApproval': false,
              'dispatchDeadlineUtc': '2026-12-15T00:00:00Z',
              'safeDiagnosticCode': null,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      )..setBearerToken('test-only');
      await RefundsRepository(api).reconcile(7, 'refund-1');
      expect(calls, ['POST /api/admin/orders/7/refunds/refund-1/reconcile']);
      expect(
        calls.where((c) => c == 'POST /api/admin/orders/7/refunds'),
        isEmpty,
      );
      api.close();
    },
  );
}
