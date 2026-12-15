/// The Backend-owned payment and fulfillment decision returned with payment
/// history. This model deliberately preserves payment confirmation separately
/// from fulfillment eligibility.
final class SettlementDecision {
  const SettlementDecision({
    required this.settlementStatus,
    required this.verificationSource,
    required this.providerPaymentVerified,
    required this.successWebhookProcessed,
    required this.requiresReview,
    required this.canInitiatePayment,
    required this.canFulfill,
    required this.paymentAttemptId,
    required this.checkoutSessionId,
  });

  final String settlementStatus;
  final String verificationSource;
  final bool providerPaymentVerified;
  final bool successWebhookProcessed;
  final bool requiresReview;
  final bool canInitiatePayment;
  final bool canFulfill;
  final String? paymentAttemptId;
  final String? checkoutSessionId;

  static SettlementDecision parse(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid settlement decision.');
    }
    String requiredString(String key) {
      final field = value[key];
      if (field is! String || field.isEmpty) {
        throw const FormatException('Invalid settlement decision.');
      }
      return field;
    }

    bool requiredBool(String key) {
      final field = value[key];
      if (field is! bool) {
        throw const FormatException('Invalid settlement decision.');
      }
      return field;
    }

    String? optionalString(String key) {
      final field = value[key];
      if (field == null) return null;
      if (field is! String || field.isEmpty) {
        throw const FormatException('Invalid settlement decision.');
      }
      return field;
    }

    final decision = SettlementDecision(
      settlementStatus: requiredString('settlementStatus'),
      verificationSource: requiredString('verificationSource'),
      providerPaymentVerified: requiredBool('providerPaymentVerified'),
      successWebhookProcessed: requiredBool('successWebhookProcessed'),
      requiresReview: requiredBool('requiresReview'),
      canInitiatePayment: requiredBool('canInitiatePayment'),
      canFulfill: requiredBool('canFulfill'),
      paymentAttemptId: optionalString('paymentAttemptId'),
      checkoutSessionId: optionalString('checkoutSessionId'),
    );
    decision.validateConsistency();
    return decision;
  }

  void validateConsistency() {
    const statuses = {
      'Paid',
      'RequiresReview',
      'Expired',
      'Cancelled',
      'Processing',
      'Created',
      'RequiresCustomerAction',
      'Unknown',
      'Failed',
      'Canceled',
      'Unpaid',
    };
    if (!statuses.contains(settlementStatus)) {
      throw const FormatException('Unknown settlement status.');
    }
    final sourceMatches = switch (verificationSource) {
      'None' => !providerPaymentVerified && !successWebhookProcessed,
      'ProviderReconciliation' =>
        providerPaymentVerified && !successWebhookProcessed,
      'ProviderAndWebhook' =>
        providerPaymentVerified && successWebhookProcessed,
      _ => false,
    };
    if (!sourceMatches ||
        requiresReview != (settlementStatus == 'RequiresReview') ||
        (canFulfill &&
            (settlementStatus != 'Paid' ||
                !providerPaymentVerified ||
                !successWebhookProcessed ||
                requiresReview)) ||
        (canInitiatePayment &&
            (settlementStatus == 'Paid' ||
                providerPaymentVerified ||
                requiresReview))) {
      throw const FormatException('Contradictory settlement decision.');
    }
  }
}
