import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';

const _contractError = ApiContractException('Invalid refund API response.');
typedef _Json = Map<String, dynamic>;

_Json _map(Object? value) => value is _Json ? value : throw _contractError;
T _required<T>(_Json value, String key) =>
    value[key] is T ? value[key] as T : throw _contractError;
DateTime _date(_Json value, String key) {
  final parsed = DateTime.tryParse(_required<String>(value, key));
  return parsed == null ? throw _contractError : parsed.toUtc();
}

DateTime? _optionalDate(_Json value, String key) =>
    value[key] == null ? null : _date(value, key);

class AdminRefundOrder {
  const AdminRefundOrder({
    required this.id,
    required this.createdAtUtc,
    required this.fulfillmentStatus,
    required this.paymentStatus,
    required this.currency,
    required this.total,
    required this.refundStatus,
    this.customerName,
    this.customerEmail,
    this.paymentProvider,
  });
  final int id;
  final DateTime createdAtUtc;
  final String fulfillmentStatus;
  final String? paymentStatus;
  final String? currency;
  final num total;
  final String? refundStatus;
  final String? customerName;
  final String? customerEmail;
  final String? paymentProvider;

  factory AdminRefundOrder.fromJson(Object? value) {
    final o = _map(value);
    final id = _required<int>(o, 'orderId');
    final total = _required<num>(o, 'total');
    if (id <= 0 || !total.isFinite || total < 0) throw _contractError;
    return AdminRefundOrder(
      id: id,
      createdAtUtc: _date(o, 'createdAtUtc'),
      fulfillmentStatus: _required<String>(o, 'fulfillmentStatus'),
      paymentStatus: o['paymentStatus'] as String?,
      currency: o['currency'] as String?,
      total: total,
      refundStatus: o['refundStatus'] as String?,
      customerName: o['customerName'] as String?,
      customerEmail: o['customerEmail'] as String?,
      paymentProvider: o['paymentProvider'] as String?,
    );
  }
}

class AdminRefundOrdersPage {
  const AdminRefundOrdersPage(
    this.page,
    this.pageSize,
    this.totalCount,
    this.items,
    this.canWrite,
  );
  final int page, pageSize, totalCount;
  final List<AdminRefundOrder> items;
  final bool canWrite;
  factory AdminRefundOrdersPage.fromJson(Object? value) {
    final o = _map(value);
    final page = _required<int>(o, 'page'),
        size = _required<int>(o, 'pageSize');
    final total = _required<int>(o, 'totalCount'),
        raw = _required<List>(o, 'items');
    final canWrite = _required<bool>(o, 'canWrite');
    if (page < 1 || size < 1 || total < 0 || raw.length > size) {
      throw _contractError;
    }
    return AdminRefundOrdersPage(
      page,
      size,
      total,
      List.unmodifiable(raw.map(AdminRefundOrder.fromJson)),
      canWrite,
    );
  }
}

class RefundCharge {
  const RefundCharge(
    this.transactionId,
    this.amountMinor,
    this.currencyCode,
    this.collectedAtUtc,
  );
  final String transactionId, currencyCode;
  final int amountMinor;
  final DateTime? collectedAtUtc;
  factory RefundCharge.fromJson(Object? value) {
    final o = _map(value), amount = _required<int>(o, 'capturedAmountMinor');
    if (amount <= 0) throw _contractError;
    final timestamp = o['providerCollectedAtUtc'];
    return RefundCharge(
      _required<String>(o, 'transactionId'),
      amount,
      _required<String>(o, 'currencyCode'),
      timestamp == null ? null : _date(o, 'providerCollectedAtUtc'),
    );
  }
}

class RefundCapacity {
  const RefundCapacity({
    required this.originalTransactionId,
    required this.capturedAmountMinor,
    required this.availableRefundMinor,
    required this.canRefund,
    required this.requiresReview,
    required this.diagnosticCode,
  });
  final String originalTransactionId;
  final int capturedAmountMinor, availableRefundMinor;
  final bool canRefund, requiresReview;
  final String? diagnosticCode;
  factory RefundCapacity.fromJson(Object? value) {
    final o = _map(value);
    final captured = _required<int>(o, 'capturedAmountMinor');
    final available = _required<int>(o, 'availableRefundMinor');
    if (captured < 0) throw _contractError;
    return RefundCapacity(
      originalTransactionId: _required<String>(o, 'originalTransactionId'),
      capturedAmountMinor: captured,
      availableRefundMinor: available,
      canRefund: _required<bool>(o, 'canRefund'),
      requiresReview: _required<bool>(o, 'requiresReview'),
      diagnosticCode: o['diagnosticCode'] as String?,
    );
  }
}

class ExternalRefundEvidence {
  const ExternalRefundEvidence({
    required this.reference,
    required this.amountMinor,
    required this.currency,
    required this.providerStatus,
    required this.countsAgainstCapacity,
    required this.reconciliationStatus,
    required this.linkedTransactionId,
    required this.discoveredAtUtc,
    required this.updatedAtUtc,
  });
  final String reference, currency, providerStatus, reconciliationStatus;
  final int amountMinor;
  final bool countsAgainstCapacity;
  final String? linkedTransactionId;
  final DateTime discoveredAtUtc, updatedAtUtc;
  factory ExternalRefundEvidence.fromJson(Object? value) {
    final o = _map(value), amount = _required<int>(o, 'amountMinor');
    if (amount <= 0) throw _contractError;
    return ExternalRefundEvidence(
      reference: _required<String>(o, 'providerRefundReference'),
      amountMinor: amount,
      currency: _required<String>(o, 'currencyCode'),
      providerStatus: _required<String>(o, 'providerStatus'),
      countsAgainstCapacity: _required<bool>(o, 'countsAgainstCapacity'),
      reconciliationStatus: _required<String>(o, 'reconciliationStatus'),
      linkedTransactionId: o['linkedTransactionId'] as String?,
      discoveredAtUtc: _date(o, 'discoveredAtUtc'),
      updatedAtUtc: _date(o, 'updatedAtUtc'),
    );
  }
}

class RefundTransition {
  const RefundTransition({
    required this.sequence,
    required this.from,
    required this.to,
    required this.actorType,
    required this.actorUserId,
    required this.trigger,
    required this.reasonCode,
    required this.createdAtUtc,
  });
  final int sequence;
  final String? from, actorUserId;
  final String to, actorType, trigger, reasonCode;
  final DateTime createdAtUtc;
  factory RefundTransition.fromJson(Object? value) {
    final o = _map(value);
    return RefundTransition(
      sequence: _required<int>(o, 'sequenceNumber'),
      from: o['fromStatus'] as String?,
      to: _required<String>(o, 'toStatus'),
      actorType: _required<String>(o, 'actorType'),
      actorUserId: o['actorUserId'] as String?,
      trigger: _required<String>(o, 'triggerSource'),
      reasonCode: _required<String>(o, 'safeReasonCode'),
      createdAtUtc: _date(o, 'createdAtUtc'),
    );
  }
}

class RefundRecord {
  const RefundRecord({
    required this.id,
    required this.orderId,
    required this.originalTransactionId,
    required this.amountMinor,
    required this.currency,
    required this.status,
    required this.requiresSecondApproval,
    required this.dispatchDeadlineUtc,
    required this.diagnosticCode,
    required this.providerRefundReference,
    required this.reasonCategory,
    required this.requestedBy,
    required this.approvedBy,
    required this.reasonDetail,
    required this.createdAtUtc,
    required this.updatedAtUtc,
    required this.transitions,
  });
  final String id,
      originalTransactionId,
      currency,
      status,
      reasonCategory,
      requestedBy;
  final String? diagnosticCode, providerRefundReference, approvedBy;
  final int orderId, amountMinor;
  final bool requiresSecondApproval;
  final DateTime dispatchDeadlineUtc;
  final DateTime? createdAtUtc, updatedAtUtc;
  final String reasonDetail;
  final List<RefundTransition> transitions;

  factory RefundRecord.fromJson(Object? value) {
    final root = _map(value),
        r = root['request'] == null ? root : _map(root['request']);
    final id = _required<String>(r, 'id');
    final orderId = _required<int>(r, 'orderId');
    final amount = _required<int>(r, 'amountMinor');
    if (orderId <= 0 || amount <= 0) throw _contractError;
    final transitions = root['transitions'] is List
        ? (root['transitions'] as List).map(RefundTransition.fromJson).toList()
        : <RefundTransition>[];
    return RefundRecord(
      id: id,
      orderId: orderId,
      originalTransactionId: _required<String>(r, 'originalTransactionId'),
      amountMinor: amount,
      currency: _required<String>(r, 'currencyCode'),
      status: _required<String>(r, 'status'),
      requiresSecondApproval: _required<bool>(r, 'requiresSecondApproval'),
      dispatchDeadlineUtc: _date(r, 'dispatchDeadlineUtc'),
      diagnosticCode: r['safeDiagnosticCode'] as String?,
      providerRefundReference:
          root['providerRefundReference'] as String? ??
          r['providerRefundReference'] as String?,
      reasonCategory:
          root['reasonCategory'] as String? ??
          r['reasonCategory'] as String? ??
          '',
      requestedBy: root['requestedByUserId'] as String? ?? '',
      approvedBy: root['approvedByUserId'] as String?,
      reasonDetail: root['reasonDetail'] as String? ?? '',
      createdAtUtc: _optionalDate(r, 'createdAtUtc'),
      updatedAtUtc: _optionalDate(r, 'updatedAtUtc'),
      transitions: List.unmodifiable(transitions),
    );
  }
}

class RefundsRepository {
  const RefundsRepository(this._api);
  final ApiClient _api;

  Future<AdminRefundOrdersPage> getOrders({
    int page = 1,
    int pageSize = 25,
    String paymentStatus = 'All',
    String refundStatus = 'All',
    int? orderId,
    String? customer,
    DateTime? dateFromUtc,
    DateTime? dateToUtc,
    String? fulfillmentStatus,
    String? paymentProvider,
  }) async {
    final params = <String, String>{
      'page': '$page',
      'pageSize': '$pageSize',
      'paymentStatus': paymentStatus,
      'refundStatus': refundStatus,
      if (orderId != null) 'orderId': '$orderId',
      if (customer != null && customer.trim().isNotEmpty)
        'customer': customer.trim(),
      if (dateFromUtc != null)
        'dateFrom': dateFromUtc.toUtc().toIso8601String(),
      if (dateToUtc != null) 'dateTo': dateToUtc.toUtc().toIso8601String(),
      if (fulfillmentStatus != null && fulfillmentStatus != 'All')
        'fulfillmentStatus': fulfillmentStatus,
      if (paymentProvider != null && paymentProvider != 'All')
        'paymentProvider': paymentProvider,
    };
    final query = Uri(queryParameters: params).query;
    return AdminRefundOrdersPage.fromJson(
      await _api.getJson('/api/admin/orders?$query', authenticated: true),
    );
  }

  Future<List<RefundCharge>> getCharges(int orderId) async {
    final result = await _api.getJson(
      '/api/admin/orders/$orderId/refund-charges',
      authenticated: true,
    );
    if (result is! List) throw _contractError;
    return List.unmodifiable(result.map(RefundCharge.fromJson));
  }

  Future<List<RefundRecord>> getHistory(int orderId) async {
    final result = await _api.getJson(
      '/api/admin/orders/$orderId/refunds',
      authenticated: true,
    );
    if (result is! List) throw _contractError;
    return List.unmodifiable(result.map(RefundRecord.fromJson));
  }

  Future<List<ExternalRefundEvidence>> getExternalRefunds(int orderId) async {
    final result = await _api.getJson(
      '/api/admin/orders/$orderId/external-refunds',
      authenticated: true,
    );
    if (result is! List) throw _contractError;
    return List.unmodifiable(result.map(ExternalRefundEvidence.fromJson));
  }

  Future<RefundRecord> getDetail(int orderId, String requestId) async =>
      RefundRecord.fromJson(
        await _api.getJson(
          '/api/admin/orders/$orderId/refunds/$requestId',
          authenticated: true,
        ),
      );
  Future<RefundCapacity> getCapacity(
    int orderId,
    String chargeId,
  ) async => RefundCapacity.fromJson(
    await _api.getJson(
      '/api/admin/orders/$orderId/refund-capacity?originalTransactionId=$chargeId',
      authenticated: true,
    ),
  );

  Future<RefundRecord> create({
    required int orderId,
    required String chargeId,
    required int amountMinor,
    required String reasonCategory,
    required String reasonDetail,
    required String idempotencyKey,
  }) async => RefundRecord.fromJson(
    await _api.postJson(
      '/api/admin/orders/$orderId/refunds',
      {
        'originalTransactionId': chargeId,
        'amountMinor': amountMinor,
        'reasonCategory': reasonCategory,
        'reasonDetail': reasonDetail,
      },
      authenticated: true,
      idempotencyKey: idempotencyKey,
    ),
  );

  Future<RefundRecord> approveAndDispatch(
    int orderId,
    String requestId,
  ) async => RefundRecord.fromJson(
    await _api.postJson(
      '/api/admin/orders/$orderId/refunds/$requestId/approve-and-dispatch',
      {},
      authenticated: true,
    ),
  );
  Future<RefundRecord> reconcile(int orderId, String requestId) async =>
      RefundRecord.fromJson(
        await _api.postJson(
          '/api/admin/orders/$orderId/refunds/$requestId/reconcile',
          {},
          authenticated: true,
        ),
      );
  Future<RefundRecord> resolveReview(
    int orderId,
    String requestId,
    String action,
    String note,
  ) async => RefundRecord.fromJson(
    await _api.postJson(
      '/api/admin/orders/$orderId/refunds/$requestId/resolve-review',
      {'action': action, 'reviewNote': note},
      authenticated: true,
    ),
  );

  static String newIdempotencyKey(String entropy) =>
      'gearix-ui-${sha256.convert(utf8.encode(entropy)).toString()}';
}
