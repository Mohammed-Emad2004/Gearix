import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/models/settlement_decision.dart';

void main() {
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
    final result = SettlementDecision.parse(paid());
    expect(result.settlementStatus, 'Paid');
    expect(result.providerPaymentVerified, isTrue);
    expect(result.successWebhookProcessed, isTrue);
    expect(result.canFulfill, isTrue);
    expect(result.canInitiatePayment, isFalse);
  });

  test('preserves payment proof while webhook and fulfillment are pending', () {
    final result = SettlementDecision.parse(
      paid(webhook: false, canFulfill: false),
    );
    expect(result.providerPaymentVerified, isTrue);
    expect(result.successWebhookProcessed, isFalse);
    expect(result.canFulfill, isFalse);
  });

  test('preserves processed webhook with fulfillment blocked', () {
    final result = SettlementDecision.parse(paid(canFulfill: false));
    expect(result.settlementStatus, 'Paid');
    expect(result.successWebhookProcessed, isTrue);
    expect(result.canFulfill, isFalse);
  });

  test('requires every decision field with exact types', () {
    final missing = paid()..remove('canFulfill');
    final malformed = paid()..['canFulfill'] = 'true';
    expect(() => SettlementDecision.parse(missing), throwsFormatException);
    expect(() => SettlementDecision.parse(malformed), throwsFormatException);
  });

  test('rejects review and paid-state contradictions', () {
    expect(
      () => SettlementDecision.parse(
        paid(status: 'RequiresReview', requiresReview: true),
      ),
      throwsFormatException,
    );
    expect(
      () => SettlementDecision.parse(paid(webhook: false, canFulfill: true)),
      throwsFormatException,
    );
    expect(
      () => SettlementDecision.parse(paid(canInitiate: true)),
      throwsFormatException,
    );
    expect(
      () => SettlementDecision.parse(paid(source: 'None')),
      throwsFormatException,
    );
  });

  test('parses a backend review decision without treating it as paid', () {
    final result = SettlementDecision.parse({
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
}
