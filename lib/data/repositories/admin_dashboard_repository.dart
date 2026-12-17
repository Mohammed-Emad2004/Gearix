import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import 'refunds_repository.dart';

const _contractError = ApiContractException(
  'Invalid admin dashboard API response.',
);
typedef _Json = Map<String, dynamic>;

_Json _map(Object? value) => value is _Json ? value : throw _contractError;
T _req<T>(_Json value, String key) =>
    value[key] is T ? value[key] as T : throw _contractError;
DateTime _dt(_Json value, String key) {
  final parsed = DateTime.tryParse(_req<String>(value, key));
  return parsed == null ? throw _contractError : parsed.toUtc();
}

DateTime? _optDt(_Json value, String key) =>
    value[key] == null ? null : _dt(value, key);

class AdminDashboardOverview {
  const AdminDashboardOverview({
    required this.totalOrders,
    required this.paidOrders,
    required this.unpaidOrders,
    required this.partiallyRefundedOrders,
    required this.refundedOrders,
    required this.requiresReviewOrders,
    required this.pendingRefundRequests,
    required this.unknownRefundRequests,
    required this.refundRequestsRequiringReview,
    required this.externalRefundsRequiringReview,
    required this.refundsEnabled,
    required this.generatedAtUtc,
  });

  final int totalOrders;
  final int paidOrders;
  final int unpaidOrders;
  final int partiallyRefundedOrders;
  final int refundedOrders;
  final int requiresReviewOrders;
  final int pendingRefundRequests;
  final int unknownRefundRequests;
  final int refundRequestsRequiringReview;
  final int externalRefundsRequiringReview;
  final bool refundsEnabled;
  final DateTime generatedAtUtc;

  factory AdminDashboardOverview.fromJson(Object? value) {
    final o = _map(value);
    return AdminDashboardOverview(
      totalOrders: _req<int>(o, 'totalOrders'),
      paidOrders: _req<int>(o, 'paidOrders'),
      unpaidOrders: _req<int>(o, 'unpaidOrders'),
      partiallyRefundedOrders: _req<int>(o, 'partiallyRefundedOrders'),
      refundedOrders: _req<int>(o, 'refundedOrders'),
      requiresReviewOrders: _req<int>(o, 'requiresReviewOrders'),
      pendingRefundRequests: _req<int>(o, 'pendingRefundRequests'),
      unknownRefundRequests: _req<int>(o, 'unknownRefundRequests'),
      refundRequestsRequiringReview: _req<int>(
        o,
        'refundRequestsRequiringReview',
      ),
      externalRefundsRequiringReview: _req<int>(
        o,
        'externalRefundsRequiringReview',
      ),
      refundsEnabled: _req<bool>(o, 'refundsEnabled'),
      generatedAtUtc: _dt(o, 'generatedAtUtc'),
    );
  }
}

class AdminOrderItemDetail {
  const AdminOrderItemDetail({
    required this.id,
    required this.productId,
    required this.productName,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
  });

  final int id;
  final int productId;
  final String productName;
  final int quantity;
  final num unitPrice;
  final num lineTotal;

  factory AdminOrderItemDetail.fromJson(Object? value) {
    final o = _map(value);
    return AdminOrderItemDetail(
      id: _req<int>(o, 'id'),
      productId: _req<int>(o, 'productId'),
      productName: _req<String>(o, 'productName'),
      quantity: _req<int>(o, 'quantity'),
      unitPrice: _req<num>(o, 'unitPrice'),
      lineTotal: _req<num>(o, 'lineTotal'),
    );
  }
}

class AdminPaymentAttemptDetail {
  const AdminPaymentAttemptDetail({
    required this.id,
    required this.provider,
    required this.amountMinor,
    required this.currencyCode,
    required this.status,
    required this.checkoutSessionReference,
    required this.paymentIntentReference,
    required this.safeFailureCategory,
    required this.createdAtUtc,
    required this.updatedAtUtc,
  });

  final String id;
  final String provider;
  final int amountMinor;
  final String currencyCode;
  final String status;
  final String? checkoutSessionReference;
  final String? paymentIntentReference;
  final String? safeFailureCategory;
  final DateTime createdAtUtc;
  final DateTime updatedAtUtc;

  factory AdminPaymentAttemptDetail.fromJson(Object? value) {
    final o = _map(value);
    return AdminPaymentAttemptDetail(
      id: _req<String>(o, 'id'),
      provider: _req<String>(o, 'provider'),
      amountMinor: _req<int>(o, 'amountMinor'),
      currencyCode: _req<String>(o, 'currencyCode'),
      status: _req<String>(o, 'status'),
      checkoutSessionReference:
          o['providerCheckoutSessionReference'] as String?,
      paymentIntentReference: o['providerPaymentIntentReference'] as String?,
      safeFailureCategory: o['safeFailureCategory'] as String?,
      createdAtUtc: _dt(o, 'createdAtUtc'),
      updatedAtUtc: _dt(o, 'updatedAtUtc'),
    );
  }
}

class AdminPaymentTransactionDetail {
  const AdminPaymentTransactionDetail({
    required this.id,
    required this.paymentAttemptId,
    required this.relatedTransactionId,
    required this.provider,
    required this.providerTransactionReference,
    required this.providerChargeReference,
    required this.type,
    required this.status,
    required this.amountMinor,
    required this.currencyCode,
    required this.providerTransactionAtUtc,
    required this.providerCreatedAtUtc,
    required this.providerCollectedAtUtc,
    required this.verifiedAtUtc,
  });

  final String id;
  final String paymentAttemptId;
  final String? relatedTransactionId;
  final String provider;
  final String providerTransactionReference;
  final String? providerChargeReference;
  final String type;
  final String status;
  final int amountMinor;
  final String currencyCode;
  final DateTime providerTransactionAtUtc;
  final DateTime? providerCreatedAtUtc;
  final DateTime? providerCollectedAtUtc;
  final DateTime verifiedAtUtc;

  factory AdminPaymentTransactionDetail.fromJson(Object? value) {
    final o = _map(value);
    return AdminPaymentTransactionDetail(
      id: _req<String>(o, 'id'),
      paymentAttemptId: _req<String>(o, 'paymentAttemptId'),
      relatedTransactionId: o['relatedTransactionId'] as String?,
      provider: _req<String>(o, 'provider'),
      providerTransactionReference: _req<String>(
        o,
        'providerTransactionReference',
      ),
      providerChargeReference: o['providerChargeReference'] as String?,
      type: _req<String>(o, 'type'),
      status: _req<String>(o, 'status'),
      amountMinor: _req<int>(o, 'amountMinor'),
      currencyCode: _req<String>(o, 'currencyCode'),
      providerTransactionAtUtc: _dt(o, 'providerTransactionAtUtc'),
      providerCreatedAtUtc: _optDt(o, 'providerCreatedAtUtc'),
      providerCollectedAtUtc: _optDt(o, 'providerCollectedAtUtc'),
      verifiedAtUtc: _dt(o, 'verifiedAtUtc'),
    );
  }
}

class AdminOrderDetail {
  const AdminOrderDetail({
    required this.orderId,
    required this.createdAtUtc,
    required this.fulfillmentStatus,
    required this.paymentStatus,
    required this.currency,
    required this.subtotal,
    required this.discount,
    required this.shipping,
    required this.tax,
    required this.total,
    required this.promotionCode,
    required this.customerUserId,
    required this.customerName,
    required this.customerEmail,
    required this.customerPhone,
    required this.shippingStreet,
    required this.shippingBuilding,
    required this.shippingCity,
    required this.shippingGovernorate,
    required this.items,
    required this.attempts,
    required this.transactions,
    required this.refundRequests,
    required this.externalRefunds,
    required this.chargeCapacities,
    required this.refundsEnabled,
    required this.canWrite,
    required this.capacityUnavailableReason,
  });

  final int orderId;
  final DateTime createdAtUtc;
  final String fulfillmentStatus;
  final String? paymentStatus;
  final String? currency;
  final num? subtotal;
  final num? discount;
  final num? shipping;
  final num? tax;
  final num total;
  final String? promotionCode;
  final String customerUserId;
  final String? customerName;
  final String? customerEmail;
  final String? customerPhone;
  final String? shippingStreet;
  final String? shippingBuilding;
  final String? shippingCity;
  final String? shippingGovernorate;
  final List<AdminOrderItemDetail> items;
  final List<AdminPaymentAttemptDetail> attempts;
  final List<AdminPaymentTransactionDetail> transactions;
  final List<RefundRecord> refundRequests;
  final List<ExternalRefundEvidence> externalRefunds;
  final List<RefundCapacity> chargeCapacities;
  final bool refundsEnabled;
  final bool canWrite;
  final String? capacityUnavailableReason;

  factory AdminOrderDetail.fromJson(Object? value) {
    final o = _map(value);
    final items = _req<List>(o, 'items');
    final attempts = _req<List>(o, 'attempts');
    final transactions = _req<List>(o, 'transactions');
    final refunds = _req<List>(o, 'refundRequests');
    final external = _req<List>(o, 'externalRefunds');
    final capacities = _req<List>(o, 'chargeCapacities');
    return AdminOrderDetail(
      orderId: _req<int>(o, 'orderId'),
      createdAtUtc: _dt(o, 'createdAtUtc'),
      fulfillmentStatus: _req<String>(o, 'fulfillmentStatus'),
      paymentStatus: o['paymentStatus'] as String?,
      currency: o['currency'] as String?,
      subtotal: o['subtotal'] as num?,
      discount: o['discount'] as num?,
      shipping: o['shipping'] as num?,
      tax: o['tax'] as num?,
      total: _req<num>(o, 'total'),
      promotionCode: o['promotionCode'] as String?,
      customerUserId: _req<String>(o, 'customerUserId'),
      customerName: o['customerName'] as String?,
      customerEmail: o['customerEmail'] as String?,
      customerPhone: o['customerPhone'] as String?,
      shippingStreet: o['shippingStreet'] as String?,
      shippingBuilding: o['shippingBuilding'] as String?,
      shippingCity: o['shippingCity'] as String?,
      shippingGovernorate: o['shippingGovernorate'] as String?,
      items: List.unmodifiable(items.map(AdminOrderItemDetail.fromJson)),
      attempts: List.unmodifiable(
        attempts.map(AdminPaymentAttemptDetail.fromJson),
      ),
      transactions: List.unmodifiable(
        transactions.map(AdminPaymentTransactionDetail.fromJson),
      ),
      refundRequests: List.unmodifiable(refunds.map(RefundRecord.fromJson)),
      externalRefunds: List.unmodifiable(
        external.map(ExternalRefundEvidence.fromJson),
      ),
      chargeCapacities: List.unmodifiable(
        capacities.map(RefundCapacity.fromJson),
      ),
      refundsEnabled: _req<bool>(o, 'refundsEnabled'),
      canWrite: _req<bool>(o, 'canWrite'),
      capacityUnavailableReason: o['capacityUnavailableReason'] as String?,
    );
  }
}

class AdminUserAccess {
  const AdminUserAccess({
    required this.userId,
    required this.email,
    required this.displayName,
    required this.emailConfirmed,
    required this.isLockedOut,
    required this.roles,
    required this.effectivePermissions,
    required this.canReadDashboard,
    required this.canWriteRefunds,
  });

  final String userId;
  final String email;
  final String displayName;
  final bool emailConfirmed;
  final bool isLockedOut;
  final List<String> roles;
  final List<String> effectivePermissions;
  final bool canReadDashboard;
  final bool canWriteRefunds;

  factory AdminUserAccess.fromJson(Object? value) {
    final o = _map(value);
    return AdminUserAccess(
      userId: _req<String>(o, 'userId'),
      email: _req<String>(o, 'email'),
      displayName: _req<String>(o, 'displayName'),
      emailConfirmed: _req<bool>(o, 'emailConfirmed'),
      isLockedOut: _req<bool>(o, 'isLockedOut'),
      roles: List.unmodifiable(_req<List>(o, 'roles').whereType<String>()),
      effectivePermissions: List.unmodifiable(
        _req<List>(o, 'effectivePermissions').whereType<String>(),
      ),
      canReadDashboard: _req<bool>(o, 'canReadDashboard'),
      canWriteRefunds: _req<bool>(o, 'canWriteRefunds'),
    );
  }
}

class RoleMatrixEntry {
  const RoleMatrixEntry({
    required this.roleName,
    required this.accessLevel,
    required this.allowedOperations,
    required this.forbiddenOperations,
  });

  final String roleName;
  final String accessLevel;
  final List<String> allowedOperations;
  final List<String> forbiddenOperations;

  factory RoleMatrixEntry.fromJson(Object? value) {
    final o = _map(value);
    return RoleMatrixEntry(
      roleName: _req<String>(o, 'roleName'),
      accessLevel: _req<String>(o, 'accessLevel'),
      allowedOperations: List.unmodifiable(
        _req<List>(o, 'allowedOperations').whereType<String>(),
      ),
      forbiddenOperations: List.unmodifiable(
        _req<List>(o, 'forbiddenOperations').whereType<String>(),
      ),
    );
  }
}

class EndpointPolicyEntry {
  const EndpointPolicyEntry({
    required this.method,
    required this.route,
    required this.policy,
    required this.description,
  });

  final String method;
  final String route;
  final String policy;
  final String description;

  factory EndpointPolicyEntry.fromJson(Object? value) {
    final o = _map(value);
    return EndpointPolicyEntry(
      method: _req<String>(o, 'method'),
      route: _req<String>(o, 'route'),
      policy: _req<String>(o, 'policy'),
      description: _req<String>(o, 'description'),
    );
  }
}

class AdminPermissions {
  const AdminPermissions({
    required this.currentActor,
    required this.refundsEnabled,
    required this.isReadOnlyView,
    required this.users,
    required this.roleMatrix,
    required this.endpointPolicies,
  });

  final AdminUserAccess currentActor;
  final bool refundsEnabled;
  final bool isReadOnlyView;
  final List<AdminUserAccess> users;
  final List<RoleMatrixEntry> roleMatrix;
  final List<EndpointPolicyEntry> endpointPolicies;

  factory AdminPermissions.fromJson(Object? value) {
    final o = _map(value);
    return AdminPermissions(
      currentActor: AdminUserAccess.fromJson(_req<Object>(o, 'currentActor')),
      refundsEnabled: _req<bool>(o, 'refundsEnabled'),
      isReadOnlyView: _req<bool>(o, 'isReadOnlyView'),
      users: List.unmodifiable(
        _req<List>(o, 'users').map(AdminUserAccess.fromJson),
      ),
      roleMatrix: List.unmodifiable(
        _req<List>(o, 'roleMatrix').map(RoleMatrixEntry.fromJson),
      ),
      endpointPolicies: List.unmodifiable(
        _req<List>(o, 'endpointPolicies').map(EndpointPolicyEntry.fromJson),
      ),
    );
  }
}

class AdminAuditEvent {
  const AdminAuditEvent({
    required this.eventKind,
    required this.orderId,
    required this.referenceId,
    required this.actorType,
    required this.actorUserId,
    required this.summary,
    required this.statusFrom,
    required this.statusTo,
    required this.safeDiagnosticCode,
    required this.triggerSource,
    required this.timestampUtc,
  });

  final String eventKind;
  final int? orderId;
  final String? referenceId;
  final String actorType;
  final String? actorUserId;
  final String summary;
  final String? statusFrom;
  final String? statusTo;
  final String? safeDiagnosticCode;
  final String triggerSource;
  final DateTime timestampUtc;

  factory AdminAuditEvent.fromJson(Object? value) {
    final o = _map(value);
    return AdminAuditEvent(
      eventKind: _req<String>(o, 'eventKind'),
      orderId: o['orderId'] as int?,
      referenceId: o['referenceId'] as String?,
      actorType: _req<String>(o, 'actorType'),
      actorUserId: o['actorUserId'] as String?,
      summary: _req<String>(o, 'summary'),
      statusFrom: o['statusFrom'] as String?,
      statusTo: o['statusTo'] as String?,
      safeDiagnosticCode: o['safeDiagnosticCode'] as String?,
      triggerSource: _req<String>(o, 'triggerSource'),
      timestampUtc: _dt(o, 'timestampUtc'),
    );
  }
}

class AdminAuditPage {
  const AdminAuditPage({
    required this.page,
    required this.pageSize,
    required this.totalCount,
    required this.items,
  });

  final int page;
  final int pageSize;
  final int totalCount;
  final List<AdminAuditEvent> items;

  factory AdminAuditPage.fromJson(Object? value) {
    final o = _map(value);
    return AdminAuditPage(
      page: _req<int>(o, 'page'),
      pageSize: _req<int>(o, 'pageSize'),
      totalCount: _req<int>(o, 'totalCount'),
      items: List.unmodifiable(
        _req<List>(o, 'items').map(AdminAuditEvent.fromJson),
      ),
    );
  }
}

class AdminPaymentPlan {
  const AdminPaymentPlan({
    required this.id,
    required this.orderId,
    required this.mode,
    required this.status,
    required this.totalAmountMinor,
    required this.currency,
    required this.expiresAtUtc,
    required this.installments,
  });
  final String id;
  final int orderId;
  final String mode;
  final String status;
  final int totalAmountMinor;
  final String currency;
  final DateTime expiresAtUtc;
  final List<AdminPlanInstallment> installments;
  factory AdminPaymentPlan.fromJson(Object? value) {
    final o = _map(value);
    return AdminPaymentPlan(
      id: _req<String>(o, 'paymentPlanId'),
      orderId: _req<int>(o, 'orderId'),
      mode: _req<String>(o, 'mode'),
      status: _req<String>(o, 'status'),
      totalAmountMinor: _req<int>(o, 'totalAmountMinor'),
      currency: _req<String>(o, 'currency'),
      expiresAtUtc: _dt(o, 'expiresAtUtc'),
      installments: List.unmodifiable(
        _req<List>(o, 'installments').map(AdminPlanInstallment.fromJson),
      ),
    );
  }
}

class AdminPlanInstallment {
  const AdminPlanInstallment({
    required this.sequence,
    required this.kind,
    required this.amountMinor,
    required this.currency,
    required this.dueAtUtc,
    required this.status,
    required this.displayStatus,
  });
  final int sequence;
  final String kind;
  final int amountMinor;
  final String currency;
  final DateTime dueAtUtc;
  final String status;
  final String displayStatus;
  factory AdminPlanInstallment.fromJson(Object? value) {
    final o = _map(value);
    return AdminPlanInstallment(
      sequence: _req<int>(o, 'sequenceNumber'),
      kind: _req<String>(o, 'kind'),
      amountMinor: _req<int>(o, 'amountMinor'),
      currency: _req<String>(o, 'currency'),
      dueAtUtc: _dt(o, 'dueAtUtc'),
      status: _req<String>(o, 'status'),
      displayStatus: _req<String>(o, 'displayStatus'),
    );
  }
}

class AdminPaymentNotification {
  const AdminPaymentNotification({
    required this.id,
    required this.type,
    required this.status,
    required this.attemptCount,
    required this.scheduledAtUtc,
    required this.createdAtUtc,
    required this.sentAtUtc,
    required this.safeErrorCode,
    required this.providerMessageId,
    required this.maskedEmail,
  });
  final String id;
  final String type;
  final String status;
  final int attemptCount;
  final DateTime scheduledAtUtc;
  final DateTime createdAtUtc;
  final DateTime? sentAtUtc;
  final String? safeErrorCode;
  final String? providerMessageId;
  final String maskedEmail;
  factory AdminPaymentNotification.fromJson(Object? value) {
    final o = _map(value);
    return AdminPaymentNotification(
      id: _req<String>(o, 'id'),
      type: _req<String>(o, 'notificationType'),
      status: _req<String>(o, 'status'),
      attemptCount: _req<int>(o, 'attemptCount'),
      scheduledAtUtc: _dt(o, 'scheduledForUtc'),
      createdAtUtc: _dt(o, 'createdAtUtc'),
      sentAtUtc: _optDt(o, 'sentAtUtc'),
      safeErrorCode: o['safeErrorCode'] as String?,
      providerMessageId: o['providerMessageId'] as String?,
      maskedEmail: _req<String>(o, 'recipientEmailMasked'),
    );
  }
}

class AdminDashboardRepository {
  const AdminDashboardRepository(this._api);
  final ApiClient _api;

  Future<AdminDashboardOverview> getOverview() async =>
      AdminDashboardOverview.fromJson(
        await _api.getJson(
          '/api/admin/dashboard/overview',
          authenticated: true,
        ),
      );

  Future<AdminOrderDetail> getOrderDetail(int orderId) async =>
      AdminOrderDetail.fromJson(
        await _api.getJson('/api/admin/orders/$orderId', authenticated: true),
      );

  Future<AdminPermissions> getPermissions() async => AdminPermissions.fromJson(
    await _api.getJson('/api/admin/permissions', authenticated: true),
  );

  Future<AdminAuditPage> getAuditEvents({
    int page = 1,
    int pageSize = 25,
  }) async => AdminAuditPage.fromJson(
    await _api.getJson(
      '/api/admin/audit?page=$page&pageSize=$pageSize',
      authenticated: true,
    ),
  );

  Future<List<AdminPaymentPlan>> getPaymentPlans() async {
    final value = await _api.getJson(
      '/api/admin/payment-plans?limit=100',
      authenticated: true,
    );
    if (value is! List) throw _contractError;
    return List.unmodifiable(value.map(AdminPaymentPlan.fromJson));
  }

  Future<List<AdminPaymentNotification>> getPaymentNotifications(
    String planId,
  ) async {
    final value = await _api.getJson(
      '/api/admin/payment-plans/$planId/notifications?limit=100',
      authenticated: true,
    );
    if (value is! List) throw _contractError;
    return List.unmodifiable(value.map(AdminPaymentNotification.fromJson));
  }

  Future<void> resendPaymentNotification(String notificationId) async {
    await _api.postJson(
      '/api/admin/payment-notifications/$notificationId/resend',
      const {},
      authenticated: true,
    );
  }

  Future<void> cancelPaymentPlan(int orderId, String reason) async {
    await _api.postJson('/api/admin/orders/$orderId/payment-plan/cancel', {
      'reason': reason,
    }, authenticated: true);
  }
}
