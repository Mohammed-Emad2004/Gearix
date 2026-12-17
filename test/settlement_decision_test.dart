import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/models/settlement_decision.dart';

void main() {
  SettlementDecision parse(
    Map<String, Object?> value, {
    int? total,
    int? confirmed,
    int? remaining,
    String? paymentStatus,
  }) {
    final status = value['settlementStatus'] as String;
    final isPartial =
        status == 'PartiallyPaid' || status == 'PartiallyRefunded';
    return SettlementDecision.parse(
      value,
      orderTotalMinor: total ?? 1000,
      confirmedPaidMinor:
          confirmed ??
          (isPartial
              ? 500
              : status == 'Paid'
              ? 1000
              : 0),
      remainingMinor:
          remaining ??
          (isPartial
              ? 500
              : status == 'Paid'
              ? 0
              : 1000),
      paymentStatus: paymentStatus ?? status,
    );
  }

  Map<String, Object?> paid({
    bool webhook = true,
    bool canFulfill = true,
    bool requiresReview = false,
    bool providerVerified = true,
    bool canInitiate = false,
    String status = 'Paid',
    String? source,
  }) => {
    'settlementStatus': status,
    'verificationSource':
        source ?? (webhook ? 'ProviderAndWebhook' : 'ProviderReconciliation'),
    'providerPaymentVerified': providerVerified,
    'successWebhookProcessed': webhook,
    'requiresReview': requiresReview,
    'canInitiatePayment': canInitiate,
    'canFulfill': canFulfill,
    'paymentAttemptId': 'b18b52a6-0ed9-4c08-9f53-c050d3b275ac',
    'checkoutSessionId': 'cs_test_fixture',
  };

  test('parses verified, webhook-processed and fulfillable decision', () {
    final result = parse(paid());
    expect(result.settlementStatus, 'Paid');
    expect(result.providerPaymentVerified, isTrue);
    expect(result.successWebhookProcessed, isTrue);
    expect(result.canFulfill, isTrue);
    expect(result.canInitiatePayment, isFalse);
  });

  test('preserves payment proof while webhook and fulfillment are pending', () {
    final result = parse(paid(webhook: false, canFulfill: false));
    expect(result.providerPaymentVerified, isTrue);
    expect(result.successWebhookProcessed, isFalse);
    expect(result.canFulfill, isFalse);
  });

  test('preserves processed webhook with fulfillment blocked', () {
    final result = parse(paid(canFulfill: false));
    expect(result.settlementStatus, 'Paid');
    expect(result.successWebhookProcessed, isTrue);
    expect(result.canFulfill, isFalse);
  });

  test('requires every decision field with exact types', () {
    final missing = paid()..remove('canFulfill');
    final malformed = paid()..['canFulfill'] = 'true';
    expect(() => parse(missing), throwsFormatException);
    expect(() => parse(malformed), throwsFormatException);
  });

  test('rejects review and paid-state contradictions', () {
    expect(
      () => parse(paid(status: 'RequiresReview', requiresReview: true)),
      throwsFormatException,
    );
    expect(
      () => parse(paid(webhook: false, canFulfill: true)),
      throwsFormatException,
    );
    expect(() => parse(paid(canInitiate: true)), throwsFormatException);
    expect(() => parse(paid(source: 'None')), throwsFormatException);
  });

  test('parses a backend review decision without treating it as paid', () {
    final result = parse({
      ...paid(
        status: 'RequiresReview',
        requiresReview: true,
        providerVerified: false,
        webhook: false,
        canFulfill: false,
        source: 'None',
      ),
    });
    expect(result.requiresReview, isTrue);
    expect(result.providerPaymentVerified, isFalse);
    expect(result.canFulfill, isFalse);
  });

  test(
    'accepts verified PartiallyPaid with the next payment explicitly allowed',
    () {
      final result = parse({
        ...paid(
          status: 'PartiallyPaid',
          providerVerified: true,
          webhook: false,
          canFulfill: false,
          canInitiate: true,
          source: 'Provider',
        ),
      });
      expect(result.providerPaymentVerified, isTrue);
      expect(result.canInitiatePayment, isTrue);
      expect(result.canFulfill, isFalse);
    },
  );

  test('accepts PartiallyPaid evidence verified by provider and webhook', () {
    final result = parse({
      ...paid(
        status: 'PartiallyPaid',
        providerVerified: true,
        webhook: true,
        canFulfill: false,
        canInitiate: true,
        source: 'ProviderAndWebhook',
      ),
    });
    expect(result.successWebhookProcessed, isTrue);
    expect(result.canFulfill, isFalse);
  });

  test('rejects PartiallyPaid with zero remaining balance', () {
    expect(
      () => parse(
        paid(
          status: 'PartiallyPaid',
          providerVerified: true,
          webhook: true,
          canFulfill: false,
          canInitiate: true,
          source: 'Provider',
        ),
        confirmed: 1000,
        remaining: 0,
      ),
      throwsFormatException,
    );
  });

  test('review decision can never initiate payment or fulfill', () {
    expect(
      () => parse({
        ...paid(
          status: 'RequiresReview',
          requiresReview: true,
          providerVerified: true,
          webhook: true,
          canFulfill: false,
          canInitiate: true,
          source: 'None',
        ),
      }),
      throwsFormatException,
    );
  });

  test(
    'pending and failed states are never interpreted as verified payment',
    () {
      for (final status in ['Processing', 'Failed']) {
        expect(
          () => parse(
            paid(
              status: status,
              providerVerified: true,
              webhook: false,
              canFulfill: false,
              source: 'ProviderReconciliation',
            ),
          ),
          throwsFormatException,
        );
      }
    },
  );

  test('unknown verification source is rejected', () {
    expect(
      () => parse(
        paid(
          status: 'PartiallyPaid',
          providerVerified: true,
          webhook: true,
          canFulfill: false,
          canInitiate: true,
          source: 'ExternalDashboard',
        ),
      ),
      throwsFormatException,
    );
  });
}
