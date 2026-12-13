import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/core/network/api_client.dart';
import 'package:hardware_app/core/network/api_exception.dart';
import 'package:hardware_app/data/repositories/checkout_repository.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const session = 'cs_test_example';
  const attempt = '39da0559-af8e-411c-9434-65bda42f195e';
  const owner = 'customer@example.invalid';
  final body = {
    'items': [
      {'productId': 8, 'quantity': 1},
    ],
    'shippingOptionId': 'standard',
  };
  late Map<String, String> storage;
  late List<String?> orderKeys, paymentKeys;
  late bool timeout, webhook, ownerMatches, changeOwnerDuringAttempt;
  late String hosted, orderStatus, paymentStatus, attemptStatus;
  late CheckoutRepository repo;
  setUp(() {
    storage = {};
    orderKeys = [];
    paymentKeys = [];
    attemptStatus = 'RequiresCustomerAction';
    timeout = false;
    ownerMatches = true;
    changeOwnerDuringAttempt = false;
    webhook = false;
    hosted = 'https://checkout.stripe.com/c/pay/$session';
    orderStatus = 'PendingPayment';
    paymentStatus = 'Unpaid';
    final client = ApiClient(
      baseUri: Uri.parse('http://localhost'),
      client: MockClient((r) async {
        expect(r.headers['Authorization'], 'Bearer synthetic');
        Object json;
        switch ((r.method, r.url.path)) {
          case ('POST', '/api/orders/quote'):
            expect(jsonDecode(r.body), body);
            json = {
              'quoteToken': 'synthetic-quote',
              'items': [],
              'total': 19,
              'currency': 'EGP',
            };
          case ('POST', '/api/orders'):
            orderKeys.add(r.headers['Idempotency-Key']);
            expect(jsonDecode(r.body), {
              ...body,
              'quoteToken': 'synthetic-quote',
            });
            json = {'orderId': 21, 'total': 19, 'currency': 'EGP'};
          case ('POST', '/api/orders/21/payment-attempts'):
            paymentKeys.add(r.headers['Idempotency-Key']);
            if (timeout) throw http.ClientException('uncertain');
            if (changeOwnerDuringAttempt) ownerMatches = false;
            expect(jsonDecode(r.body), isEmpty);
            json = {
              'orderId': 21,
              'paymentAttemptId': attempt,
              'checkoutSessionId': session,
              'hostedCheckoutUrl': hosted,
            };
          case ('GET', '/api/orders/21/payment-attempts/$attempt'):
            json = {
              'orderId': 21,
              'paymentAttemptId': attempt,
              'checkoutSessionId': session,
              'status': attemptStatus,
            };
          case ('GET', '/api/orders/21'):
            json = {
              'orderId': 21,
              'status': orderStatus,
              'paymentStatus': paymentStatus,
            };
          case ('GET', '/api/orders/21/payments'):
            json = {
              'orderId': 21,
              'orderTotalMinor': 1900,
              'confirmedPaidMinor': 1900,
              'remainingMinor': 0,
              'currency': 'EGP',
              'paymentStatus': paymentStatus,
              'transactions': [
                {
                  'type': 'Charge',
                  'status': 'Succeeded',
                  'amountMinor': 1900,
                  'currency': 'EGP',
                  'paymentAttemptId': attempt,
                  'checkoutSessionId': session,
                  'successWebhookProcessed': webhook,
                },
              ],
            };
          default:
            throw StateError('Unexpected route');
        }
        return http.Response(jsonEncode(json), 200);
      }),
    )..setBearerToken('synthetic');
    repo = CheckoutRepository(
      client,
      read: (k) => storage[k],
      write: (k, v) => storage[k] = v,
      loadDraft: (k) async => storage['draft:$k'],
      saveDraft: (k, v) async {
        if (v == null) {
          storage.remove('draft:$k');
        } else {
          storage['draft:$k'] = v;
        }
      },
    );
  });
  Future<Uri> submit() async =>
      repo.submit(owner, () => ownerMatches, body, await repo.quote(body));
  test(
    'uncertain payment retries use stable and distinct order and attempt keys',
    () async {
      timeout = true;
      await expectLater(submit(), throwsA(isA<ApiNetworkException>()));
      timeout = false;
      expect((await submit()).host, 'checkout.stripe.com');
      expect(orderKeys.toSet(), hasLength(1));
      expect(paymentKeys.toSet(), hasLength(1));
      expect(orderKeys.first, isNotNull);
      expect(paymentKeys.first, isNotNull);
      expect(orderKeys.first, isNot(paymentKeys.first));
      expect(
        storage.entries.firstWhere((e) => !e.key.startsWith("draft:")).value,
        isNot(contains('synthetic-quote')),
      );
    },
  );
  group('Stripe handoff', () {
    for (final prefix in ['g', 'c']) {
      test('accepts /$prefix/pay and preserves the fragment', () async {
        hosted = 'https://checkout.stripe.com/$prefix/pay/$session#synthetic';
        expect((await submit()).toString(), hosted);
      });
    }

    test('accepts explicit HTTPS port 443', () async {
      hosted = 'https://checkout.stripe.com:443/g/pay/$session';
      expect((await submit()).port, 443);
    });

    const host = 'checkout.stripe.com';
    const path = '/g/pay/$session';
    for (final entry in const {
      'different Session': 'https://$host/g/pay/cs_test_different',
      'wrong host': 'https://$host.example.invalid$path',
      'HTTP': 'http://$host:443$path',
      'unknown prefix': 'https://$host/x/pay/$session',
      'wrong action': 'https://$host/g/other/$session',
      'extra segment': 'https://$host$path/extra',
      'wrong port': 'https://$host:8443$path',
      'user information': 'https://user@$host$path',
    }.entries) {
      test('rejects ${entry.key}', () async {
        hosted = entry.value;
        await expectLater(submit(), throwsA(same(CheckoutRepository.invalid)));
      });
    }

    test('rejects owner change during the attempt request', () async {
      changeOwnerDuringAttempt = true;
      await expectLater(submit(), throwsA(same(CheckoutRepository.invalid)));
      expect(paymentKeys, hasLength(1));
    });
  });
  test(
    'manual return, cancel and delayed webhook cannot confirm payment',
    () async {
      expect(await repo.status(owner, session: session, cancel: false), isNull);
      await submit();
      expect(
        await repo.status(
          'another@example.invalid',
          session: session,
          cancel: false,
        ),
        isNull,
      );
      expect(
        await repo.status(owner, session: 'cs_test_wrong', cancel: false),
        isNull,
      );
      expect(await repo.status(owner, cancel: true), CheckoutState.pending);
      orderStatus = 'Confirmed';
      paymentStatus = 'Paid';
      expect(
        await repo.status(owner, session: session, cancel: false),
        CheckoutState.pending,
      );
      webhook = true;
      expect(
        await repo.status(owner, session: session, cancel: false),
        CheckoutState.paid,
      );
    },
  );
  test('failed attempt cannot confirm or close the order', () async {
    await submit();
    attemptStatus = 'Failed';
    expect(await repo.status(owner, cancel: true), CheckoutState.unsuccessful);
  });
  test('expired order remains closed and unpaid', () async {
    await submit();
    orderStatus = 'Expired';
    expect(await repo.status(owner, cancel: true), CheckoutState.closed);
  });
}
