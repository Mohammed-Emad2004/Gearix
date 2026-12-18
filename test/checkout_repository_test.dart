import 'dart:convert';
import 'dart:async';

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
  late bool fulfillment, omitFulfillment, malformedFulfillment;
  late bool wrongSession, wrongOrder;
  Completer<String?>? delayedDraftRead;
  String? capturedDraft;
  late String hosted, orderStatus, paymentStatus, attemptStatus;
  late CheckoutRepository repo;
  int? statusError;
  String? orderErrorCode;
  bool wrongReference = false;
  bool installmentCanPay = true;
  int installmentPosts = 0;
  bool partialSettlement = false;
  bool snplSettlement = false;
  bool secondSnplInstallment = false;
  setUp(() {
    statusError = null;
    delayedDraftRead = null;
    capturedDraft = null;
    orderErrorCode = null;
    wrongReference = false;
    installmentCanPay = true;
    installmentPosts = 0;
    partialSettlement = false;
    snplSettlement = false;
    secondSnplInstallment = false;
    wrongSession = false;
    wrongOrder = false;
    fulfillment = true;
    omitFulfillment = false;
    malformedFulfillment = false;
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
          case ('GET', '/api/orders/88/payment-plan'):
            json = {
              'orderId': 88,
              'paymentPlanId': 'plan-88',
              'mode': 'Split',
              'status': 'Active',
              'currency': 'EGP',
              'totalAmountMinor': 1350000,
              'installments': [
                {
                  'installmentId': 'leg-1',
                  'sequenceNumber': 1,
                  'amountMinor': 500000,
                  'currency': 'EGP',
                  'status': 'Paid',
                  'canPay': false,
                },
                {
                  'installmentId': 'leg-2',
                  'sequenceNumber': 2,
                  'amountMinor': 850000,
                  'currency': 'EGP',
                  'status': 'Unpaid',
                  'canPay': installmentCanPay,
                },
              ],
            };
          case ('POST', '/api/orders/88/installments/leg-2/payment-attempts'):
            installmentPosts++;
            expect(r.headers['Idempotency-Key'], isNotEmpty);
            expect(jsonDecode(r.body), isEmpty);
            json = {
              'orderId': 88,
              'paymentAttemptId': attempt,
              'checkoutSessionId': session,
              'hostedCheckoutUrl': hosted,
            };
          case ('GET', '/api/orders/21/payment-plan'):
            json = {
              'orderId': 21,
              'paymentPlanId': 'split-plan-21',
              'mode': snplSettlement ? 'Snpl' : 'Split',
              'status': 'Active',
              'currency': 'EGP',
              'totalAmountMinor': 1350000,
              'installments': [
                {
                  'installmentId': 'split-leg-1',
                  'sequenceNumber': 1,
                  'amountMinor': snplSettlement ? 405000 : 500000,
                  'currency': 'EGP',
                  'status': 'Paid',
                  'displayStatus': 'Paid',
                  'canPay': false,
                },
                {
                  'installmentId': 'split-leg-2',
                  'sequenceNumber': 2,
                  'amountMinor': snplSettlement ? 472500 : 850000,
                  'currency': 'EGP',
                  'status': secondSnplInstallment ? 'Paid' : 'Unpaid',
                  'displayStatus': secondSnplInstallment ? 'Paid' : 'Unpaid',
                  'canPay': !secondSnplInstallment,
                },
                if (snplSettlement)
                  {
                    'installmentId': 'split-leg-3',
                    'sequenceNumber': 3,
                    'amountMinor': 472500,
                    'currency': 'EGP',
                    'status': 'Unpaid',
                    'canPay': true,
                  },
              ],
            };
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
            if (orderErrorCode != null) {
              return http.Response(
                jsonEncode({
                  'title': 'localized server message',
                  'code': orderErrorCode,
                }),
                409,
                headers: {'content-type': 'application/problem+json'},
              );
            }
            json = {'orderId': 21, 'total': 19, 'currency': 'EGP'};
          case ('POST', '/api/orders/21/payment-attempts'):
            paymentKeys.add(r.headers['Idempotency-Key']);
            if (timeout) throw http.ClientException('uncertain');
            if (changeOwnerDuringAttempt) ownerMatches = false;
            expect(jsonDecode(r.body), isEmpty);
            json = {
              'orderId': wrongOrder ? 22 : 21,
              'paymentAttemptId': attempt,
              'checkoutSessionId': session,
              'hostedCheckoutUrl': hosted,
            };
          case ('GET', '/api/orders/21/payment-attempts/$attempt'):
            json = {
              'orderId': wrongOrder ? 22 : 21,
              'paymentAttemptId': attempt,
              'checkoutSessionId': session,
              'status': attemptStatus,
            };
          case ('GET', '/api/orders/21'):
            json = {
              'orderId': wrongOrder ? 22 : 21,
              'status': orderStatus,
              'paymentStatus': paymentStatus,
            };
          case ('GET', '/api/orders/21/payments'):
            if (statusError == 0) throw http.ClientException('timeout');
            if (statusError != null) return http.Response('{}', statusError!);
            json = {
              'orderId': wrongOrder ? 22 : 21,
              'orderTotalMinor': partialSettlement ? 1350000 : 1900,
              'confirmedPaidMinor': partialSettlement
                  ? (snplSettlement
                        ? (secondSnplInstallment ? 877500 : 405000)
                        : 500000)
                  : 1900,
              'remainingMinor': partialSettlement
                  ? (snplSettlement
                        ? (secondSnplInstallment ? 472500 : 945000)
                        : 850000)
                  : 0,
              'currency': 'EGP',
              'paymentStatus': paymentStatus,
              'settlement': {
                'settlementStatus': partialSettlement
                    ? 'PartiallyPaid'
                    : paymentStatus == 'Paid'
                    ? 'Paid'
                    : paymentStatus == 'RequiresReview'
                    ? 'RequiresReview'
                    : orderStatus == 'Expired'
                    ? 'Expired'
                    : attemptStatus == 'Failed'
                    ? 'Failed'
                    : 'Processing',
                'requiresReview': paymentStatus == 'RequiresReview',
                'verificationSource': partialSettlement
                    ? 'Provider'
                    : paymentStatus == 'Paid'
                    ? (webhook
                          ? 'ProviderAndWebhook'
                          : 'ProviderReconciliation')
                    : 'None',
                'providerPaymentVerified':
                    paymentStatus == 'Paid' || partialSettlement,
                'canInitiatePayment': partialSettlement,
                if (!omitFulfillment)
                  'canFulfill': malformedFulfillment
                      ? 'true'
                      : webhook && fulfillment,
                'successWebhookProcessed': webhook,
                'paymentAttemptId': wrongReference ? 'other' : attempt,
                'checkoutSessionId': wrongSession ? 'cs_test_other' : session,
              },
              'transactions': [
                {
                  'type': 'Charge',
                  'status': 'Succeeded',
                  'amountMinor': partialSettlement
                      ? (snplSettlement
                            ? (secondSnplInstallment ? 472500 : 405000)
                            : 500000)
                      : 1900,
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
      loadDraft: (k) async {
        final completer = delayedDraftRead;
        if (completer != null) {
          capturedDraft = storage['draft:$k'];
          return completer.future;
        }
        return storage['draft:$k'];
      },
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
    'second Split installment works without prior tab session state',
    () async {
      final url = await repo.payPlanInstallment(
        owner,
        () => ownerMatches,
        88,
        'leg-2',
      );

      expect(url.host, 'checkout.stripe.com');
      expect(installmentPosts, 1);
      final saved = storage.values
          .where((value) => value.contains('plan-88'))
          .single;
      expect(jsonDecode(saved), containsPair('installmentId', 'leg-2'));
    },
  );

  test(
    'parses verified Split partial settlement and exact installment identity',
    () async {
      await submit();
      final key = storage.keys.singleWhere((k) => !k.startsWith('draft:'));
      final saved = jsonDecode(storage[key]!) as Map<String, dynamic>;
      storage[key] = jsonEncode({
        ...saved,
        'planId': 'split-plan-21',
        'planMode': 'Split',
      });
      partialSettlement = true;
      fulfillment = false;
      webhook = true;
      paymentStatus = 'PartiallyPaid';
      final result = await repo.status(owner, session: session, cancel: false);

      expect(result?.state, CheckoutState.partial);
      expect(result?.orderId, 21);
      expect(result?.orderTotalMinor, 1350000);
      expect(result?.confirmedPaidMinor, 500000);
      expect(result?.remainingMinor, 850000);
      expect(result?.installments.map((x) => x.installmentId), [
        'split-leg-1',
        'split-leg-2',
      ]);
      expect(result?.nextPayableInstallment?.installmentId, 'split-leg-2');
    },
  );

  for (final later in [false, true]) {
    test(
      'verifies SNPL partial settlement for installment ${later ? 2 : 1}',
      () async {
        await submit();
        final key = storage.keys.singleWhere((k) => !k.startsWith('draft:'));
        final saved = jsonDecode(storage[key]!) as Map<String, dynamic>;
        storage[key] = jsonEncode({
          ...saved,
          'planId': 'split-plan-21',
          'planMode': 'Snpl',
          'installmentId': later ? 'split-leg-2' : 'split-leg-1',
        });
        partialSettlement = true;
        snplSettlement = true;
        webhook = true;
        secondSnplInstallment = later;
        paymentStatus = 'PartiallyPaid';
        fulfillment = false;
        final result = await repo.status(
          owner,
          session: session,
          cancel: false,
        );
        expect(result?.state, CheckoutState.partial);
        expect(result?.installments, hasLength(3));
        expect(result?.confirmedPaidMinor, later ? 877500 : 405000);
        expect(result?.remainingMinor, later ? 472500 : 945000);
        expect(installmentPosts, 0);
      },
    );
  }

  test(
    'SNPL waits for the matching charge webhook without creating an attempt',
    () async {
      await submit();
      final key = storage.keys.singleWhere((k) => !k.startsWith('draft:'));
      final saved = jsonDecode(storage[key]!) as Map<String, dynamic>;
      storage[key] = jsonEncode({
        ...saved,
        'planId': 'split-plan-21',
        'planMode': 'Snpl',
        'installmentId': 'split-leg-1',
      });
      partialSettlement = true;
      snplSettlement = true;
      paymentStatus = 'PartiallyPaid';
      fulfillment = false;
      expect(
        (await repo.status(owner, session: session, cancel: false))?.state,
        CheckoutState.received,
      );
      webhook = true;
      expect(
        (await repo.status(owner, session: session, cancel: false))?.state,
        CheckoutState.partial,
      );
      expect(installmentPosts, 0);
      expect(paymentKeys, hasLength(1));
      expect(orderKeys, hasLength(1));
    },
  );

  test('rejects a partial settlement for a different plan mode', () async {
    await submit();
    final key = storage.keys.singleWhere((k) => !k.startsWith('draft:'));
    final saved = jsonDecode(storage[key]!) as Map<String, dynamic>;
    storage[key] = jsonEncode({
      ...saved,
      'planId': 'split-plan-21',
      'planMode': 'Split',
      'installmentId': 'split-leg-1',
    });
    partialSettlement = true;
    snplSettlement = true;
    paymentStatus = 'PartiallyPaid';
    fulfillment = false;
    await expectLater(
      repo.status(owner, session: session, cancel: false),
      throwsA(same(CheckoutRepository.invalid)),
    );
  });

  test('already settled or non-payable installment is not posted', () async {
    installmentCanPay = false;
    await expectLater(
      repo.payPlanInstallment(owner, () => ownerMatches, 88, 'leg-2'),
      throwsA(same(CheckoutRepository.invalid)),
    );
    expect(installmentPosts, 0);
  });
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
  test('K2_RedirectBoundary_StableQuoteErrorCodeRecoversDraft', () async {
    orderErrorCode = 'checkout_quote_expired';
    await expectLater(submit(), throwsA(isA<ApiHttpException>()));
    expect(
      storage.values.where((value) => value.contains('synthetic-quote')),
      isEmpty,
    );
    expect(await repo.pending(owner), isNull);
  });
  test(
    'K2_RedirectBoundary_UnknownConflictCodePreservesUnresolvedDraft',
    () async {
      orderErrorCode = 'unknown_conflict';
      await expectLater(submit(), throwsA(isA<ApiHttpException>()));
      expect(await repo.pending(owner), isNotNull);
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
      expect(
        (await repo.status(owner, cancel: true))?.state,
        CheckoutState.pending,
      );
      orderStatus = 'Confirmed';
      paymentStatus = 'Paid';
      final received = await repo.status(
        owner,
        session: session,
        cancel: false,
      );
      expect(received?.state, CheckoutState.received);
      expect(received?.settlement.providerPaymentVerified, isTrue);
      expect(received?.settlement.canFulfill, isFalse);
      await expectLater(submit(), throwsA(isA<ApiContractException>()));
      expect(paymentKeys, hasLength(1));
      webhook = true;
      final paid = await repo.status(owner, session: session, cancel: false);
      expect(paid?.state, CheckoutState.paid);
      expect(paid?.settlement.canFulfill, isTrue);
      await expectLater(submit(), throwsA(isA<ApiContractException>()));
      expect(orderKeys, hasLength(1));
    },
  );
  test('failed attempt cannot confirm or close the order', () async {
    await submit();
    attemptStatus = 'Failed';
    expect(
      (await repo.status(owner, cancel: true))?.state,
      CheckoutState.unsuccessful,
    );
  });
  test('expired order remains closed and unpaid', () async {
    await submit();
    orderStatus = 'Expired';
    expect(
      (await repo.status(owner, cancel: true))?.state,
      CheckoutState.closed,
    );
  });
  for (final stage in ['Processing', 'Shipped', 'Delivered']) {
    test('verified payment survives $stage', () async {
      await submit();
      orderStatus = stage;
      paymentStatus = 'Paid';
      webhook = true;
      expect(
        (await repo.status(owner, cancel: true))?.state,
        CheckoutState.paid,
      );
    });
  }
  test(
    'review, mismatched proof and unavailable history cannot clear cart',
    () async {
      await submit();
      paymentStatus = 'RequiresReview';
      expect(
        (await repo.status(owner, cancel: true))?.state,
        CheckoutState.review,
      );
      paymentStatus = 'Paid';
      webhook = true;
      wrongReference = true;
      await expectLater(
        repo.status(owner, cancel: true),
        throwsA(isA<ApiContractException>()),
      );
      wrongReference = false;
      for (final error in [401, 0]) {
        statusError = error;
        await expectLater(
          repo.status(owner, cancel: true),
          throwsA(isA<ApiException>()),
        );
      }
      expect(await repo.pending(owner), isNotNull);
    },
  );
  test('processed webhook does not promote a paid but blocked order', () async {
    await submit();
    paymentStatus = 'Paid';
    webhook = true;
    fulfillment = false;

    final result = await repo.status(owner, session: session, cancel: false);

    expect(result?.state, CheckoutState.paid);
    expect(result?.settlement.providerPaymentVerified, isTrue);
    expect(result?.settlement.successWebhookProcessed, isTrue);
    expect(result?.settlement.canFulfill, isFalse);
  });

  test('K4_DraftRecovery_CartFingerprintMismatchIsNotConsumed', () async {
    await submit();
    paymentStatus = 'Paid';
    webhook = true;
    expect(
      (await repo.status(owner, session: session, cancel: false))?.state,
      CheckoutState.paid,
    );

    expect(
      repo.consumePaidCart(owner, [
        {'productId': 999, 'quantity': 1},
      ]),
      isFalse,
    );
    expect(
      repo.consumePaidCart(owner, [
        {'productId': 8, 'quantity': 1},
      ]),
      isTrue,
    );
  });

  test('K4_DraftRecovery_RejectsStateChangedDuringAsyncDraftRead', () async {
    await submit();
    final stateKey = storage.keys.singleWhere(
      (key) => !key.startsWith('draft:'),
    );
    delayedDraftRead = Completer<String?>();
    final pending = repo.pending(owner);
    final state = jsonDecode(storage[stateKey]!) as Map<String, dynamic>;
    storage[stateKey] = jsonEncode({...state, 'attempt': 'switched-attempt'});
    delayedDraftRead!.complete(capturedDraft);
    await expectLater(pending, throwsA(same(CheckoutRepository.invalid)));
  });

  test(
    'missing canFulfill fails closed without clearing checkout draft',
    () async {
      await submit();
      paymentStatus = 'Paid';
      webhook = true;
      omitFulfillment = true;
      await expectLater(
        repo.status(owner, session: session, cancel: false),
        throwsA(same(CheckoutRepository.invalid)),
      );
      expect(await repo.pending(owner), isNotNull);
    },
  );

  test('malformed canFulfill fails closed', () async {
    await submit();
    paymentStatus = 'Paid';
    webhook = true;
    malformedFulfillment = true;
    await expectLater(
      repo.status(owner, session: session, cancel: false),
      throwsA(same(CheckoutRepository.invalid)),
    );
  });

  test('attempt and session identity mismatches are rejected', () async {
    await submit();
    paymentStatus = 'Paid';
    webhook = true;
    wrongOrder = true;
    await expectLater(
      repo.status(owner, session: session, cancel: false),
      throwsA(same(CheckoutRepository.invalid)),
    );
    wrongOrder = false;
    wrongReference = true;
    await expectLater(
      repo.status(owner, session: session, cancel: false),
      throwsA(same(CheckoutRepository.invalid)),
    );
    wrongReference = false;
    wrongSession = true;
    await expectLater(
      repo.status(owner, session: session, cancel: false),
      throwsA(same(CheckoutRepository.invalid)),
    );
  });
}
