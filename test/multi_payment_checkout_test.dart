import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/core/network/api_client.dart';
import 'package:hardware_app/core/network/api_exception.dart';
import 'package:hardware_app/data/repositories/checkout_repository.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test(
    'M4b installment checkout reuses stable order and installment keys',
    () async {
      const owner = 'm4b@example.invalid';
      const installment = '27f82d50-43b1-4ebc-922c-602435dbfe18';
      const attempt = '445ba7fd-d256-4272-8b72-617e9157fe28';
      const session = 'cs_test_installment';
      final state = <String, String>{};
      final draft = <String, String>{};
      final orderKeys = <String>[];
      final installmentKeys = <String>[];
      final client = ApiClient(
        baseUri: Uri.parse('https://api.example.invalid'),
        client: MockClient((request) async {
          switch ((request.method, request.url.path)) {
            case ('POST', '/api/orders'):
              orderKeys.add(request.headers['Idempotency-Key']!);
              final body = jsonDecode(request.body) as Map<String, dynamic>;
              expect(body['paymentPlan'], isA<Map>());
              return http.Response(
                jsonEncode({
                  'orderId': 51,
                  'total': 1000,
                  'currency': 'EGP',
                  'paymentMode': 'Snpl',
                }),
                201,
                headers: {'content-type': 'application/json'},
              );
            case ('GET', '/api/orders/51/payment-plan'):
              return http.Response(
                jsonEncode({
                  'paymentPlanId': '8179b2ed-9d13-4ef2-9f84-e6712157acb2',
                  'orderId': 51,
                  'mode': 'Snpl',
                  'totalAmountMinor': 100000,
                  'currency': 'EGP',
                  'installments': [
                    {
                      'installmentId': installment,
                      'sequenceNumber': 1,
                      'status': 'Unpaid',
                      'canPay': true,
                      'amountMinor': 100000,
                    },
                  ],
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            case (
              'POST',
              '/api/orders/51/installments/$installment/payment-attempts',
            ):
              installmentKeys.add(request.headers['Idempotency-Key']!);
              return http.Response(
                jsonEncode({
                  'orderId': 51,
                  'paymentAttemptId': attempt,
                  'checkoutSessionId': session,
                  'hostedCheckoutUrl':
                      'https://checkout.stripe.com/c/pay/$session',
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            case ('GET', '/api/orders/51/payment-attempts/$attempt'):
              return http.Response(
                jsonEncode({
                  'orderId': 51,
                  'paymentAttemptId': attempt,
                  'checkoutSessionId': session,
                  'status': 'RequiresCustomerAction',
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            default:
              return http.Response('{}', 404);
          }
        }),
      )..setBearerToken('synthetic');
      final repository = CheckoutRepository(
        client,
        read: (key) => state[key],
        write: (key, value) => state[key] = value,
        loadDraft: (key) async => draft[key],
        saveDraft: (key, value) async {
          if (value == null) {
            draft.remove(key);
          } else {
            draft[key] = value;
          }
        },
      );
      final request = <String, Object?>{
        'items': [
          {'productId': 3, 'quantity': 1},
        ],
        'shippingOptionId': 'standard',
        'paymentPlan': {'mode': 'Snpl', 'installmentCount': 2},
      };
      final quote = {'quoteToken': 'q', 'total': 1000, 'currency': 'EGP'};
      bool sameOwner() => true;

      final first = await repository.submit(owner, sameOwner, request, quote);
      final retry = await repository.submit(owner, sameOwner, request, quote);

      expect(first.toString(), 'https://checkout.stripe.com/c/pay/$session');
      expect(retry, first);
      expect(orderKeys, hasLength(2));
      expect(orderKeys.first, orderKeys.last);
      expect(installmentKeys, hasLength(2));
      expect(installmentKeys.first, installmentKeys.last);
    },
  );

  test(
    'server payment mode routes to installments even when local plan is absent',
    () async {
      const owner = 'server-mode@example.invalid';
      const installment = '0a4b2704-c280-4a5b-8e43-9ec640bafcc0';
      final state = <String, String>{};
      final draft = <String, String>{};
      var installmentCalls = 0;
      var fullCalls = 0;
      final client = ApiClient(
        baseUri: Uri.parse('https://api.example.invalid'),
        client: MockClient((request) async {
          if (request.method == 'POST' && request.url.path == '/api/orders') {
            return http.Response(
              jsonEncode({
                'orderId': 52,
                'total': 1000,
                'currency': 'EGP',
                'paymentMode': 'Split',
              }),
              201,
            );
          }
          if (request.method == 'GET' &&
              request.url.path == '/api/orders/52/payment-plan') {
            return http.Response(
              jsonEncode({
                'paymentPlanId': 'f34b0330-b045-49db-9a54-7683a3c78666',
                'orderId': 52,
                'mode': 'Split',
                'totalAmountMinor': 100000,
                'currency': 'EGP',
                'installments': [
                  {
                    'installmentId': installment,
                    'sequenceNumber': 1,
                    'status': 'Unpaid',
                    'canPay': true,
                    'amountMinor': 100000,
                  },
                ],
              }),
              200,
            );
          }
          if (request.url.path.contains('/installments/')) {
            installmentCalls++;
            return http.Response(
              jsonEncode({
                'orderId': 52,
                'paymentAttemptId': 'a',
                'checkoutSessionId': 'cs_test_servermode',
                'hostedCheckoutUrl':
                    'https://checkout.stripe.com/c/pay/cs_test_servermode',
              }),
              200,
            );
          }
          if (request.url.path.endsWith('/payment-attempts')) fullCalls++;
          return http.Response('{}', 404);
        }),
      )..setBearerToken('synthetic');
      final repo = CheckoutRepository(
        client,
        read: (key) => state[key],
        write: (key, value) => state[key] = value,
        loadDraft: (key) async => draft[key],
        saveDraft: (key, value) async {
          if (value == null) {
            draft.remove(key);
          } else {
            draft[key] = value;
          }
        },
      );
      final url = await repo.submit(
        owner,
        () => true,
        {
          'items': [
            {'productId': 3, 'quantity': 1},
          ],
          'shippingOptionId': 'standard',
        },
        {'quoteToken': 'q', 'total': 1000, 'currency': 'EGP'},
      );
      expect(url.host, 'checkout.stripe.com');
      expect(installmentCalls, 1);
      expect(fullCalls, 0);
    },
  );

  test('missing server plan never falls back to full payment', () async {
    const owner = 'missing-plan@example.invalid';
    final state = <String, String>{};
    final draft = <String, String>{};
    var fullCalls = 0;
    final client = ApiClient(
      baseUri: Uri.parse('https://api.example.invalid'),
      client: MockClient((request) async {
        if (request.method == 'POST' && request.url.path == '/api/orders') {
          return http.Response(
            jsonEncode({
              'orderId': 53,
              'total': 1000,
              'currency': 'EGP',
              'paymentMode': 'Split',
            }),
            201,
          );
        }
        if (request.method == 'GET') return http.Response('null', 200);
        if (request.url.path.endsWith('/payment-attempts')) fullCalls++;
        return http.Response('{}', 404);
      }),
    )..setBearerToken('synthetic');
    final repo = CheckoutRepository(
      client,
      read: (key) => state[key],
      write: (key, value) => state[key] = value,
      loadDraft: (key) async => draft[key],
      saveDraft: (key, value) async {
        if (value == null) {
          draft.remove(key);
        } else {
          draft[key] = value;
        }
      },
    );
    await expectLater(
      repo.submit(
        owner,
        () => true,
        {
          'items': [
            {'productId': 3, 'quantity': 1},
          ],
          'shippingOptionId': 'standard',
        },
        {'quoteToken': 'q', 'total': 1000, 'currency': 'EGP'},
      ),
      throwsA(isA<ApiException>()),
    );
    expect(fullCalls, 0);
  });

  for (final scenario in <String, Object?>{
    'missing': null,
    'null': null,
    'false': false,
  }.entries) {
    test(
      'Split plan canPay ${scenario.key} never invokes payment endpoint',
      () async {
        const owner = 'invalid-can-pay@example.invalid';
        final state = <String, String>{};
        final draft = <String, String>{};
        var fullCalls = 0;
        var installmentCalls = 0;
        final installment = <String, Object?>{
          'installmentId': '33e4ac62-07c6-4476-9342-e22a1ac6a655',
          'sequenceNumber': 1,
          'status': 'Unpaid',
          'amountMinor': 100000,
          if (scenario.key != 'missing') 'canPay': scenario.value,
        };
        final client = ApiClient(
          baseUri: Uri.parse('https://api.example.invalid'),
          client: MockClient((request) async {
            if (request.method == 'POST' && request.url.path == '/api/orders') {
              return http.Response(
                jsonEncode({
                  'orderId': 54,
                  'total': 1000,
                  'currency': 'EGP',
                  'paymentMode': 'Split',
                }),
                201,
              );
            }
            if (request.method == 'GET' &&
                request.url.path == '/api/orders/54/payment-plan') {
              return http.Response(
                jsonEncode({
                  'paymentPlanId': 'e4719889-682a-49f8-94c3-8ac463fbfe9d',
                  'orderId': 54,
                  'mode': 'Split',
                  'totalAmountMinor': 100000,
                  'currency': 'EGP',
                  'installments': [installment],
                }),
                200,
              );
            }
            if (request.method == 'POST' &&
                request.url.path.contains('/installments/')) {
              installmentCalls++;
            } else if (request.method == 'POST' &&
                request.url.path.endsWith('/payment-attempts')) {
              fullCalls++;
            }
            return http.Response('{}', 404);
          }),
        )..setBearerToken('synthetic');
        final repo = CheckoutRepository(
          client,
          read: (key) => state[key],
          write: (key, value) => state[key] = value,
          loadDraft: (key) async => draft[key],
          saveDraft: (key, value) async {
            if (value == null) {
              draft.remove(key);
            } else {
              draft[key] = value;
            }
          },
        );

        await expectLater(
          repo.submit(
            owner,
            () => true,
            {
              'items': [
                {'productId': 3, 'quantity': 1},
              ],
              'shippingOptionId': 'standard',
            },
            {'quoteToken': 'q', 'total': 1000, 'currency': 'EGP'},
          ),
          throwsA(isA<ApiException>()),
        );
        expect(installmentCalls, 0);
        expect(fullCalls, 0);
      },
    );
  }

  test('definitive 503 clears a pre-order draft and allows a fresh idempotency key', () async {
    const owner = 'definitive-rejection@example.invalid';
    final state = <String, String>{};
    final draft = <String, String>{};
    final orderKeys = <String>[];
    var firstRequest = true;
    final client = ApiClient(
      baseUri: Uri.parse('https://api.example.invalid'),
      client: MockClient((request) async {
        if (request.url.path == '/api/orders' && request.method == 'POST') {
          orderKeys.add(request.headers['Idempotency-Key']!);
          if (firstRequest) {
            firstRequest = false;
            return http.Response(
              jsonEncode({
                'code': 'payment_plan_unavailable',
                'message': 'unavailable',
              }),
              503,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode({
              'orderId': 54,
              'total': 1000,
              'currency': 'EGP',
              'paymentMode': null,
            }),
            201,
          );
        }
        if (request.url.path == '/api/orders/54/payment-attempts') {
          return http.Response(
            jsonEncode({
              'orderId': 54,
              'paymentAttemptId': 'attempt',
              'checkoutSessionId': 'cs_test_retry',
              'hostedCheckoutUrl':
                  'https://checkout.stripe.com/c/pay/cs_test_retry',
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      }),
    )..setBearerToken('synthetic');
    final repo = CheckoutRepository(
      client,
      read: (key) => state[key],
      write: (key, value) => state[key] = value,
      loadDraft: (key) async => draft[key],
      saveDraft: (key, value) async {
        if (value == null) {
          draft.remove(key);
        } else {
          draft[key] = value;
        }
      },
    );
    final request = <String, Object?>{
      'items': [
        {'productId': 3, 'quantity': 1},
      ],
      'shippingOptionId': 'standard',
    };
    final quote = {'quoteToken': 'q', 'total': 1000, 'currency': 'EGP'};
    await expectLater(
      repo.submit(owner, () => true, request, quote),
      throwsA(isA<ApiHttpException>()),
    );
    expect(draft, isEmpty);
    final uri = await repo.submit(owner, () => true, request, quote);
    expect(uri.host, 'checkout.stripe.com');
    expect(orderKeys, hasLength(2));
    expect(orderKeys[0], isNot(orderKeys[1]));
  });

  test(
    'ambiguous network failure preserves the draft and idempotency key',
    () async {
      const owner = 'ambiguous-network@example.invalid';
      final state = <String, String>{};
      final draft = <String, String>{};
      final orderKeys = <String>[];
      var firstRequest = true;
      final client = ApiClient(
        baseUri: Uri.parse('https://api.example.invalid'),
        client: MockClient((request) async {
          if (request.url.path == '/api/orders' && request.method == 'POST') {
            orderKeys.add(request.headers['Idempotency-Key']!);
            if (firstRequest) {
              firstRequest = false;
              throw http.ClientException('simulated connection interruption');
            }
            return http.Response(
              jsonEncode({
                'orderId': 55,
                'total': 1000,
                'currency': 'EGP',
                'paymentMode': null,
              }),
              201,
            );
          }
          if (request.url.path == '/api/orders/55/payment-attempts') {
            return http.Response(
              jsonEncode({
                'orderId': 55,
                'paymentAttemptId': 'attempt',
                'checkoutSessionId': 'cs_test_ambiguous',
                'hostedCheckoutUrl':
                    'https://checkout.stripe.com/c/pay/cs_test_ambiguous',
              }),
              200,
            );
          }
          return http.Response('{}', 404);
        }),
      )..setBearerToken('synthetic');
      final repo = CheckoutRepository(
        client,
        read: (key) => state[key],
        write: (key, value) => state[key] = value,
        loadDraft: (key) async => draft[key],
        saveDraft: (key, value) async {
          if (value == null) {
            draft.remove(key);
          } else {
            draft[key] = value;
          }
        },
      );
      final request = <String, Object?>{
        'items': [
          {'productId': 3, 'quantity': 1},
        ],
        'shippingOptionId': 'standard',
      };
      final quote = {'quoteToken': 'q', 'total': 1000, 'currency': 'EGP'};
      await expectLater(
        repo.submit(owner, () => true, request, quote),
        throwsA(isA<ApiNetworkException>()),
      );
      expect(draft, isNotEmpty);
      await repo.submit(owner, () => true, request, quote);
      expect(orderKeys, hasLength(2));
      expect(orderKeys[0], orderKeys[1]);
    },
  );

  for (final terminalStatus in ['Expired', 'Failed']) {
    test(
      'SNPL submit rotates attemptKey for $terminalStatus attempt, preserves orderKey, and persists before retry',
      () async {
        const owner = 'snpl-retry@example.invalid';
        const orderId = 5279;
        const planId = '082c5969-93ce-49fe-8c76-1ecfdaa88f39';
        const installmentId = 'c1d77f45-0d70-4674-9f5d-ef5ed7afa676';
        const expiredAttempt = '30b35115-b590-45f3-86f9-55d2bda3b443';
        const newAttempt = '7d5d5115-b590-45f3-86f9-55d2bda3b444';
        const expiredSession = 'cs_test_expired1';
        const newSession = 'cs_test_retry1';
        final state = <String, String>{};
        final draft = <String, String>{};
        final orderKeys = <String>[];
        final attemptKeys = <String>[];
        final createdByKey = <String, Map<String, Object?>>{};
        String? persistedKeyDuringPost;
        var priorStatus = 'RequiresCustomerAction';
        var canPay = true;
        var failNextPost = false;

        final client = ApiClient(
          baseUri: Uri.parse('https://api.example.invalid'),
          client: MockClient((request) async {
            switch ((request.method, request.url.path)) {
              case ('POST', '/api/orders'):
                orderKeys.add(request.headers['Idempotency-Key']!);
                return http.Response(
                  jsonEncode({
                    'orderId': orderId,
                    'total': 13500,
                    'currency': 'EGP',
                    'paymentStatus': 'Unpaid',
                    'paymentMode': 'Snpl',
                  }),
                  201,
                  headers: {'content-type': 'application/json'},
                );
              case ('GET', '/api/orders/$orderId/payment-plan'):
                return http.Response(
                  jsonEncode({
                    'paymentPlanId': planId,
                    'orderId': orderId,
                    'mode': 'Snpl',
                    'status': 'Active',
                    'totalAmountMinor': 1350000,
                    'currency': 'EGP',
                    'installments': [
                      {
                        'installmentId': installmentId,
                        'sequenceNumber': 1,
                        'status': 'Unpaid',
                        'canPay': canPay,
                        'amountMinor': 405000,
                      },
                      {
                        'installmentId': 'inst-2',
                        'sequenceNumber': 2,
                        'status': 'Unpaid',
                        'canPay': true,
                        'amountMinor': 945000,
                      },
                    ],
                  }),
                  200,
                  headers: {'content-type': 'application/json'},
                );
              case ('GET', '/api/orders/$orderId/payment-attempts/$expiredAttempt'):
                return http.Response(
                  jsonEncode({
                    'orderId': orderId,
                    'paymentAttemptId': expiredAttempt,
                    'checkoutSessionId': expiredSession,
                    'status': priorStatus,
                  }),
                  200,
                  headers: {'content-type': 'application/json'},
                );
              case ('GET', '/api/orders/$orderId/payment-attempts/$newAttempt'):
                return http.Response(
                  jsonEncode({
                    'orderId': orderId,
                    'paymentAttemptId': newAttempt,
                    'checkoutSessionId': newSession,
                    'status': 'RequiresCustomerAction',
                  }),
                  200,
                  headers: {'content-type': 'application/json'},
                );
              case (
                'POST',
                '/api/orders/$orderId/installments/$installmentId/payment-attempts',
              ):
                final key = request.headers['Idempotency-Key']!;
                attemptKeys.add(key);
                final savedState = jsonDecode(state.values.single) as Map<String, dynamic>;
                persistedKeyDuringPost = savedState['attemptKey'] as String?;
                if (failNextPost) {
                  failNextPost = false;
                  throw http.ClientException('simulated timeout');
                }
                final existing = createdByKey[key];
                if (existing != null) {
                  return http.Response(
                    jsonEncode(existing),
                    200,
                    headers: {'content-type': 'application/json'},
                  );
                }
                final isFirst = createdByKey.isEmpty;
                final response = <String, Object?>{
                  'orderId': orderId,
                  'paymentAttemptId': isFirst ? expiredAttempt : newAttempt,
                  'checkoutSessionId': isFirst ? expiredSession : newSession,
                  'status': 'RequiresCustomerAction',
                  'hostedCheckoutUrl':
                      'https://checkout.stripe.com/c/pay/${isFirst ? expiredSession : newSession}',
                };
                createdByKey[key] = response;
                return http.Response(
                  jsonEncode(response),
                  200,
                  headers: {'content-type': 'application/json'},
                );
              default:
                return http.Response('{}', 404);
            }
          }),
        )..setBearerToken('synthetic');

        final repo = CheckoutRepository(
          client,
          read: (key) => state[key],
          write: (key, value) => state[key] = value,
          loadDraft: (key) async => draft[key],
          saveDraft: (key, value) async {
            if (value == null) {
              draft.remove(key);
            } else {
              draft[key] = value;
            }
          },
        );
        final request = <String, Object?>{
          'items': [
            {'productId': 7, 'quantity': 1},
          ],
          'shippingOptionId': 'standard',
          'paymentPlan': {'mode': 'Snpl', 'installmentCount': 2},
        };
        final quote = {'quoteToken': 'q', 'total': 13500, 'currency': 'EGP'};

        // 1. Initial checkout creates the first attempt.
        final first = await repo.submit(owner, () => true, request, quote);
        expect(first.pathSegments.last, expiredSession);
        expect(createdByKey, hasLength(1));

        // 2. Backend marks prior attempt terminal and permits retry (canPay=true).
        // Simulate a network timeout on the retry POST: the rotated attemptKey
        // must already be persisted before POST and reused on the next retry.
        priorStatus = terminalStatus;
        failNextPost = true;
        await expectLater(
          repo.submit(owner, () => true, request, quote),
          throwsA(isA<ApiNetworkException>()),
        );
        final rotatedKey = attemptKeys.last;
        expect(rotatedKey, isNot(attemptKeys.first));
        expect(persistedKeyDuringPost, rotatedKey);

        final savedAfterTimeout =
            jsonDecode(state.values.single) as Map<String, dynamic>;
        expect(savedAfterTimeout['attemptKey'], rotatedKey);
        expect(savedAfterTimeout.containsKey('attempt'), isFalse);

        // 3. Retrying after the timeout reuses the rotated key and creates at most
        // one new attempt; retrying again while active reuses the same attempt.
        final retried = await repo.submit(owner, () => true, request, quote);
        final reused = await repo.submit(owner, () => true, request, quote);
        expect(retried.pathSegments.last, newSession);
        expect(reused, retried);
        expect(orderKeys.toSet(), hasLength(1));
        expect(attemptKeys, [
          attemptKeys.first,
          rotatedKey,
          rotatedKey,
          rotatedKey,
        ]);
        expect(createdByKey, hasLength(2));
      },
    );
  }

  test(
    'SNPL submit does not rotate attemptKey on pending attempt or attempt-status timeout',
    () async {
      const owner = 'snpl-pending@example.invalid';
      const orderId = 5280;
      const planId = 'plan-5280';
      const installmentId = 'inst-5280-1';
      const attemptId = 'attempt-5280-1';
      const sessionId = 'cs_test_pending1';
      final state = <String, String>{};
      final draft = <String, String>{};
      final orderKeys = <String>[];
      final attemptKeys = <String>[];
      var timeoutAttemptLookup = false;
      var attemptStatus = 'Processing';

      final client = ApiClient(
        baseUri: Uri.parse('https://api.example.invalid'),
        client: MockClient((request) async {
          switch ((request.method, request.url.path)) {
            case ('POST', '/api/orders'):
              orderKeys.add(request.headers['Idempotency-Key']!);
              return http.Response(
                jsonEncode({
                  'orderId': orderId,
                  'total': 1000,
                  'currency': 'EGP',
                  'paymentStatus': 'Unpaid',
                  'paymentMode': 'Snpl',
                }),
                201,
                headers: {'content-type': 'application/json'},
              );
            case ('GET', '/api/orders/$orderId/payment-plan'):
              return http.Response(
                jsonEncode({
                  'paymentPlanId': planId,
                  'orderId': orderId,
                  'mode': 'Snpl',
                  'status': 'Active',
                  'totalAmountMinor': 100000,
                  'currency': 'EGP',
                  'installments': [
                    {
                      'installmentId': installmentId,
                      'sequenceNumber': 1,
                      'status': 'Unpaid',
                      'canPay': true,
                      'amountMinor': 100000,
                    },
                  ],
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            case ('GET', '/api/orders/$orderId/payment-attempts/$attemptId'):
              if (timeoutAttemptLookup) {
                throw http.ClientException('simulated status timeout');
              }
              return http.Response(
                jsonEncode({
                  'orderId': orderId,
                  'paymentAttemptId': attemptId,
                  'checkoutSessionId': sessionId,
                  'status': attemptStatus,
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            case (
              'POST',
              '/api/orders/$orderId/installments/$installmentId/payment-attempts',
            ):
              attemptKeys.add(request.headers['Idempotency-Key']!);
              return http.Response(
                jsonEncode({
                  'orderId': orderId,
                  'paymentAttemptId': attemptId,
                  'checkoutSessionId': sessionId,
                  'status': attemptStatus,
                  'hostedCheckoutUrl':
                      'https://checkout.stripe.com/c/pay/$sessionId',
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            default:
              return http.Response('{}', 404);
          }
        }),
      )..setBearerToken('synthetic');

      final repo = CheckoutRepository(
        client,
        read: (key) => state[key],
        write: (key, value) => state[key] = value,
        loadDraft: (key) async => draft[key],
        saveDraft: (key, value) async {
          if (value == null) {
            draft.remove(key);
          } else {
            draft[key] = value;
          }
        },
      );
      final request = <String, Object?>{
        'items': [
          {'productId': 3, 'quantity': 1},
        ],
        'shippingOptionId': 'standard',
        'paymentPlan': {'mode': 'Snpl', 'installmentCount': 2},
      };
      final quote = {'quoteToken': 'q', 'total': 1000, 'currency': 'EGP'};

      await repo.submit(owner, () => true, request, quote);
      final originalAttemptKey = attemptKeys.single;

      // Attempt-status lookup fails with network error -> key must remain unchanged.
      timeoutAttemptLookup = true;
      await expectLater(
        repo.submit(owner, () => true, request, quote),
        throwsA(isA<ApiNetworkException>()),
      );
      final savedAfterStatusTimeout =
          jsonDecode(state.values.single) as Map<String, dynamic>;
      expect(savedAfterStatusTimeout['attemptKey'], originalAttemptKey);
      expect(attemptKeys, hasLength(1));

      // Pending/Processing attempt -> key must remain unchanged.
      timeoutAttemptLookup = false;
      attemptStatus = 'Processing';
      await repo.submit(owner, () => true, request, quote);
      expect(attemptKeys, [originalAttemptKey, originalAttemptKey]);
      expect(orderKeys.toSet(), hasLength(1));
    },
  );

  test(
    'SNPL submit does not rotate or retry Failed attempt when backend disallows retry (canPay=false)',
    () async {
      const owner = 'snpl-blocked@example.invalid';
      const orderId = 5281;
      const planId = 'plan-5281';
      const installmentId = 'inst-5281-1';
      const attemptId = 'attempt-5281-1';
      final state = <String, String>{};
      final draft = <String, String>{};
      var canPay = true;
      var postCount = 0;

      final client = ApiClient(
        baseUri: Uri.parse('https://api.example.invalid'),
        client: MockClient((request) async {
          switch ((request.method, request.url.path)) {
            case ('POST', '/api/orders'):
              return http.Response(
                jsonEncode({
                  'orderId': orderId,
                  'total': 1000,
                  'currency': 'EGP',
                  'paymentStatus': 'Unpaid',
                  'paymentMode': 'Snpl',
                }),
                201,
                headers: {'content-type': 'application/json'},
              );
            case ('GET', '/api/orders/$orderId/payment-plan'):
              return http.Response(
                jsonEncode({
                  'paymentPlanId': planId,
                  'orderId': orderId,
                  'mode': 'Snpl',
                  'status': 'Active',
                  'totalAmountMinor': 100000,
                  'currency': 'EGP',
                  'installments': [
                    {
                      'installmentId': installmentId,
                      'sequenceNumber': 1,
                      'status': 'Unpaid',
                      'canPay': canPay,
                      'amountMinor': 100000,
                    },
                  ],
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            case (
              'POST',
              '/api/orders/$orderId/installments/$installmentId/payment-attempts',
            ):
              postCount++;
              return http.Response(
                jsonEncode({
                  'orderId': orderId,
                  'paymentAttemptId': attemptId,
                  'checkoutSessionId': 'cs_test_initial',
                  'status': 'RequiresCustomerAction',
                  'hostedCheckoutUrl':
                      'https://checkout.stripe.com/c/pay/cs_test_initial',
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            default:
              return http.Response('{}', 404);
          }
        }),
      )..setBearerToken('synthetic');

      final repo = CheckoutRepository(
        client,
        read: (key) => state[key],
        write: (key, value) => state[key] = value,
        loadDraft: (key) async => draft[key],
        saveDraft: (key, value) async {
          if (value == null) {
            draft.remove(key);
          } else {
            draft[key] = value;
          }
        },
      );
      final request = <String, Object?>{
        'items': [
          {'productId': 3, 'quantity': 1},
        ],
        'shippingOptionId': 'standard',
        'paymentPlan': {'mode': 'Snpl', 'installmentCount': 2},
      };
      final quote = {'quoteToken': 'q', 'total': 1000, 'currency': 'EGP'};

      await repo.submit(owner, () => true, request, quote);
      final initialKey =
          (jsonDecode(state.values.single) as Map<String, dynamic>)['attemptKey'];

      canPay = false;
      await expectLater(
        repo.submit(owner, () => true, request, quote),
        throwsA(same(CheckoutRepository.invalid)),
      );
      expect(
        (jsonDecode(state.values.single) as Map<String, dynamic>)['attemptKey'],
        initialKey,
      );
      expect(postCount, 1);
    },
  );

  test(
    'Split submit rotates attemptKey when leg 1 attempt is Expired and preserves orderKey',
    () async {
      const owner = 'split-expired@example.invalid';
      const orderId = 5282;
      const planId = 'plan-5282';
      const leg1 = 'leg-1';
      const oldAttempt = 'attempt-split-old';
      const newAttempt = 'attempt-split-new';
      final state = <String, String>{};
      final draft = <String, String>{};
      final orderKeys = <String>[];
      final attemptKeys = <String>[];
      var leg1Status = 'RequiresCustomerAction';
      var postCount = 0;

      final client = ApiClient(
        baseUri: Uri.parse('https://api.example.invalid'),
        client: MockClient((request) async {
          switch ((request.method, request.url.path)) {
            case ('POST', '/api/orders'):
              orderKeys.add(request.headers['Idempotency-Key']!);
              return http.Response(
                jsonEncode({
                  'orderId': orderId,
                  'total': 13500,
                  'currency': 'EGP',
                  'paymentStatus': 'Unpaid',
                  'paymentMode': 'Split',
                }),
                201,
                headers: {'content-type': 'application/json'},
              );
            case ('GET', '/api/orders/$orderId/payment-plan'):
              return http.Response(
                jsonEncode({
                  'paymentPlanId': planId,
                  'orderId': orderId,
                  'mode': 'Split',
                  'status': 'Active',
                  'totalAmountMinor': 1350000,
                  'currency': 'EGP',
                  'installments': [
                    {
                      'installmentId': leg1,
                      'sequenceNumber': 1,
                      'status': 'Unpaid',
                      'canPay': true,
                      'amountMinor': 500000,
                    },
                    {
                      'installmentId': 'leg-2',
                      'sequenceNumber': 2,
                      'status': 'Unpaid',
                      'canPay': false,
                      'amountMinor': 850000,
                    },
                  ],
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            case ('GET', '/api/orders/$orderId/payment-attempts/$oldAttempt'):
              return http.Response(
                jsonEncode({
                  'orderId': orderId,
                  'paymentAttemptId': oldAttempt,
                  'checkoutSessionId': 'cs_test_splitold',
                  'status': leg1Status,
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            case (
              'POST',
              '/api/orders/$orderId/installments/$leg1/payment-attempts',
            ):
              postCount++;
              attemptKeys.add(request.headers['Idempotency-Key']!);
              final session = postCount == 1
                  ? 'cs_test_splitold'
                  : 'cs_test_splitnew';
              return http.Response(
                jsonEncode({
                  'orderId': orderId,
                  'paymentAttemptId': postCount == 1 ? oldAttempt : newAttempt,
                  'checkoutSessionId': session,
                  'status': 'RequiresCustomerAction',
                  'hostedCheckoutUrl':
                      'https://checkout.stripe.com/c/pay/$session',
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            default:
              return http.Response('{}', 404);
          }
        }),
      )..setBearerToken('synthetic');

      final repo = CheckoutRepository(
        client,
        read: (key) => state[key],
        write: (key, value) => state[key] = value,
        loadDraft: (key) async => draft[key],
        saveDraft: (key, value) async {
          if (value == null) {
            draft.remove(key);
          } else {
            draft[key] = value;
          }
        },
      );
      final request = <String, Object?>{
        'items': [
          {'productId': 7, 'quantity': 1},
        ],
        'shippingOptionId': 'standard',
        'paymentPlan': {'mode': 'Split'},
      };
      final quote = {'quoteToken': 'q', 'total': 13500, 'currency': 'EGP'};

      final first = await repo.submit(owner, () => true, request, quote);
      expect(first.pathSegments.last, 'cs_test_splitold');
      leg1Status = 'Expired';
      final retry = await repo.submit(owner, () => true, request, quote);
      expect(retry.pathSegments.last, 'cs_test_splitnew');
      expect(orderKeys.toSet(), hasLength(1));
      expect(attemptKeys, hasLength(2));
      expect(attemptKeys[0], isNot(attemptKeys[1]));
    },
  );
}
