import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../models/settlement_decision.dart';
import 'checkout_tab_stub.dart'
    if (dart.library.js_interop) 'checkout_tab_web.dart'
    as tab;

class CheckoutRepository {
  CheckoutRepository(
    this.api, {
    this.read = tab.read,
    this.write = tab.write,
    this.loadDraft = _readDraft,
    this.saveDraft = _writeDraft,
  });
  static const _secure = FlutterSecureStorage(
    webOptions: WebOptions(useSessionStorage: true),
  );
  static Future<String?> _readDraft(String key) =>
      _secure.read(key: '$key.draft');
  static Future<void> _writeDraft(String key, String? value) => value == null
      ? _secure.delete(key: '$key.draft')
      : _secure.write(key: '$key.draft', value: value);
  final Future<String?> Function(String) loadDraft;
  final Future<void> Function(String, String?) saveDraft;

  Future<Map<String, dynamic>?> pending(String owner) async {
    final state = _load(owner);
    if (state == null || state['finished'] == true) return null;
    final raw = await loadDraft(_slot(owner));
    final current = _load(owner);
    if (current == null ||
        current['fingerprint'] != state['fingerprint'] ||
        current['attempt'] != state['attempt'] ||
        current['finished'] == true) {
      throw invalid;
    }
    if (raw == null) return null;
    final draft = jsonDecode(raw) as Map<String, dynamic>;
    if (_digest(jsonEncode(draft['request'])) != state['fingerprint']) {
      throw invalid;
    }
    return {
      ...draft,
      'canDiscardSafely':
          current['orderRequestState'] == 'prepared' &&
          current['orderId'] == null &&
          current['attempt'] == null &&
          current['session'] == null,
    };
  }

  /// Discards only a draft proven to have been prepared but never dispatched.
  /// Legacy and ambiguous states remain locked to their original idempotency key.
  Future<bool> discardPreparedDraft(String owner) async {
    final state = _load(owner);
    if (state == null ||
        state['finished'] == true ||
        state['orderRequestState'] != 'prepared' ||
        state['orderId'] != null ||
        state['attempt'] != null ||
        state['session'] != null) {
      return false;
    }
    _save(owner, {...state, 'finished': true});
    await saveDraft(_slot(owner), null);
    return true;
  }

  final ApiClient api;
  final String? Function(String) read;
  final void Function(String, String) write;
  bool _submitting = false;

  static const invalid = ApiContractException(
    'Checkout response could not be verified.',
  );
  static String _digest(String value) =>
      sha256.convert(utf8.encode(value)).toString();
  String _slot(String owner) =>
      'gearix.checkout.v1.${_digest(owner.toLowerCase())}';
  Map<String, dynamic>? _load(String owner) {
    final value = read(_slot(owner));
    return value == null ? null : jsonDecode(value) as Map<String, dynamic>;
  }

  void _save(String owner, Map<String, dynamic> state) =>
      write(_slot(owner), jsonEncode(state));

  static const _retryableClosedAttemptStatuses = {
    'Expired',
    'Failed',
    'Canceled',
  };

  static String _key() {
    final rng = Random.secure();
    return base64UrlEncode(List.generate(24, (_) => rng.nextInt(256)));
  }

  static String _resolveInstallmentKey({
    String? existingKey,
    required bool rotate,
  }) => (!rotate && existingKey != null && existingKey.isNotEmpty)
      ? existingKey
      : _key();

  Future<String> _readAttemptStatus(int orderId, String attemptId) async {
    final value = await api.getJson(
      '/api/orders/$orderId/payment-attempts/$attemptId',
      authenticated: true,
    );
    if (value is! Map ||
        value['orderId'] != orderId ||
        value['paymentAttemptId'] is! String ||
        !_sameAttempt(value['paymentAttemptId'] as String, attemptId) ||
        value['status'] is! String) {
      throw invalid;
    }
    return value['status'] as String;
  }

  Future<String> _prepareSubmitInstallmentKey(
    String owner,
    bool Function() sameOwner,
    Map<String, dynamic> state,
    int orderId,
    Map<String, dynamic> plan,
    String installmentId,
  ) async {
    final priorAttempt = state['attempt'];
    final existingKey = state['attemptKey'] is String
        ? state['attemptKey'] as String
        : null;
    final sameInstallment =
        state['installmentId'] == null ||
        state['installmentId'] == installmentId;
    var rotate = false;
    if (priorAttempt is String && priorAttempt.isNotEmpty && sameInstallment) {
      final status = await _readAttemptStatus(orderId, priorAttempt);
      if (!sameOwner()) throw invalid;
      if (status == 'Succeeded' || status == 'NeedsReview') {
        throw invalid;
      }
      rotate = _retryableClosedAttemptStatuses.contains(status);
    }
    final key = _resolveInstallmentKey(
      existingKey: existingKey,
      rotate: rotate,
    );
    if (rotate || key != existingKey) {
      state
        ..remove('attempt')
        ..remove('session')
        ..['attemptKey'] = key
        ..['planId'] = plan['paymentPlanId']
        ..['planMode'] = plan['mode']
        ..['installmentId'] = installmentId;
      _save(owner, state);
      if (!sameOwner()) throw invalid;
    }
    return key;
  }

  Future<Map<String, dynamic>> quote(Map<String, Object?> request) async {
    final q = await api.postJson(
      '/api/orders/quote',
      request,
      authenticated: true,
    );
    if (q is! Map<String, dynamic> ||
        q['quoteToken'] is! String ||
        q['total'] is! num ||
        q['items'] is! List ||
        q['currency'] != 'EGP') {
      throw invalid;
    }
    return q;
  }

  Future<List<Map<String, dynamic>>> egyptianBanks() async {
    final value = await api.getJson(
      '/api/payments/egyptian-banks',
      authenticated: true,
    );
    if (value is! Map<String, dynamic> ||
        value['isReferenceOnly'] != true ||
        value['banks'] is! List) {
      throw invalid;
    }
    return (value['banks'] as List).whereType<Map<String, dynamic>>().toList();
  }

  Future<Map<String, dynamic>?> paymentPlan(int orderId) async {
    final value = await api.getJson(
      '/api/orders/$orderId/payment-plan',
      authenticated: true,
    );
    if (value == null) return null;
    if (value is! Map<String, dynamic> ||
        value['orderId'] != orderId ||
        value['paymentPlanId'] is! String ||
        value['installments'] is! List) {
      throw invalid;
    }
    return value;
  }

  Future<Map<String, dynamic>> previewSnpl(
    Map<String, Object?> request, {
    required int installmentCount,
    required int downPaymentPercent,
    required int intervalDays,
  }) async {
    final value = await api.postJson('/api/orders/snpl-preview', {
      'items': request['items'],
      'shippingOptionId': request['shippingOptionId'],
      if (request['promotionCode'] != null)
        'promotionCode': request['promotionCode'],
      'installmentCount': installmentCount,
      'downPaymentPercent': downPaymentPercent,
      'intervalDays': intervalDays,
    }, authenticated: true);
    if (value is! Map<String, dynamic> ||
        value['currency'] != 'EGP' ||
        value['orderTotalMinor'] is! int ||
        value['installments'] is! List) {
      throw invalid;
    }
    return value;
  }

  Future<InstallmentCheckout> payInstallment(
    int orderId,
    String installmentId,
    String key,
  ) async {
    final value = await api.postJson(
      '/api/orders/$orderId/installments/$installmentId/payment-attempts',
      const {},
      authenticated: true,
      idempotencyKey: key,
    );
    if (value is! Map ||
        value['orderId'] != orderId ||
        value['paymentAttemptId'] is! String ||
        value['checkoutSessionId'] is! String ||
        !RegExp(r'^cs_test_[a-zA-Z0-9]+$')
            .hasMatch(value['checkoutSessionId'] as String)) {
      throw invalid;
    }
    final uri = Uri.tryParse(value['hostedCheckoutUrl'] as String? ?? '');
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'checkout.stripe.com' ||
        uri.userInfo.isNotEmpty ||
        uri.port != 443 ||
        uri.pathSegments.length != 3 ||
        !const {'c', 'g'}.contains(uri.pathSegments[0]) ||
        uri.pathSegments[1] != 'pay' ||
        uri.pathSegments.last != value['checkoutSessionId']) {
      throw invalid;
    }
    return InstallmentCheckout(
      uri,
      value['paymentAttemptId'] as String,
      value['checkoutSessionId'] as String,
    );
  }

  Future<Uri> payPlanInstallment(
    String owner,
    bool Function() sameOwner,
    int orderId,
    String installmentId,
  ) async {
    if (!sameOwner()) throw invalid;
    final rawPlan = await paymentPlan(orderId);
    if (!sameOwner()) throw invalid;
    final plan = _requireActivePlan(rawPlan, orderId);
    final current = _load(owner);
    if (current != null &&
        current['finished'] != true &&
        current['orderId'] != null &&
        current['orderId'] != orderId) {
      throw invalid;
    }
    if (current?['planId'] is String &&
        current!['planId'] != plan['paymentPlanId']) {
      throw invalid;
    }
    final installments = _validatedInstallments(plan);
    final matches = installments
        .where((x) => x.installmentId == installmentId)
        .toList();
    if (matches.length != 1 || !matches.single.canPay) throw invalid;
    final selected = matches.single;
    if (plan['mode'] == 'Split' &&
        selected.sequenceNumber == 2 &&
        !installments.any((x) => x.sequenceNumber == 1 && x.status == 'Paid')) {
      throw invalid;
    }

    // Keep idempotency per owner/order/installment so Order Details works in a
    // fresh tab. A response-lost retry reuses its key. A known closed attempt
    // can rotate to a new key only after the server again reports canPay=true.
    final keySlot =
        'gearix.installment.v1.${_digest(owner.toLowerCase())}.$orderId.$installmentId';
    String? existingKey;
    String? knownAttempt;
    final stored = read(keySlot);
    if (stored != null) {
      try {
        final record = jsonDecode(stored);
        if (record is Map<String, dynamic> && record['key'] is String) {
          existingKey = record['key'] as String;
          knownAttempt = record['attemptId'] as String?;
        } else {
          existingKey = stored;
        }
      } on FormatException {
        existingKey = stored;
      }
    }
    final key = _resolveInstallmentKey(
      existingKey: existingKey,
      rotate: knownAttempt != null,
    );
    write(keySlot, jsonEncode({'key': key}));
    if (!sameOwner()) throw invalid;
    final result = await payInstallment(orderId, installmentId, key);
    write(
      keySlot,
      jsonEncode({'key': key, 'attemptId': result.paymentAttemptId}),
    );
    if (!sameOwner()) throw invalid;
    final latest = _load(owner);
    if (latest != null &&
        latest['finished'] != true &&
        latest['orderId'] != null &&
        latest['orderId'] != orderId) {
      throw invalid;
    }
    _save(owner, {
      ...?latest,
      'orderId': orderId,
      'planId': plan['paymentPlanId'],
      'planMode': plan['mode'],
      'attempt': result.paymentAttemptId,
      'session': result.checkoutSessionId,
      'installmentId': installmentId,
      'received': false,
      'paid': false,
      'finished': false,
    });
    return result.uri;
  }

  Map<String, dynamic> _requireActivePlan(
    Map<String, dynamic>? plan,
    int orderId,
  ) {
    if (plan == null ||
        plan['orderId'] != orderId ||
        plan['paymentPlanId'] is! String ||
        !const {'Split', 'Snpl'}.contains(plan['mode']) ||
        plan['status'] != 'Active' ||
        plan['currency'] != 'EGP' ||
        plan['totalAmountMinor'] is! int) {
      throw invalid;
    }
    _validatedInstallments(plan);
    return plan;
  }

  List<CheckoutPlanInstallment> _validatedInstallments(
    Map<String, dynamic> plan,
  ) {
    final raw = plan['installments'];
    if (raw is! List || raw.isEmpty) throw invalid;
    final installments = <CheckoutPlanInstallment>[];
    for (final value in raw) {
      if (value is! Map<String, dynamic> ||
          value['installmentId'] is! String ||
          value['sequenceNumber'] is! int ||
          value['amountMinor'] is! int ||
          value['currency'] != plan['currency'] ||
          value['status'] is! String ||
          value['canPay'] is! bool) {
        throw invalid;
      }
      installments.add(
        CheckoutPlanInstallment(
          installmentId: value['installmentId'] as String,
          sequenceNumber: value['sequenceNumber'] as int,
          amountMinor: value['amountMinor'] as int,
          currency: value['currency'] as String,
          status: value['status'] as String,
          displayStatus:
              value['displayStatus'] as String? ?? value['status'] as String,
          canPay: value['canPay'] as bool,
        ),
      );
    }
    final sequences = installments.map((x) => x.sequenceNumber).toSet();
    if (sequences.length != installments.length ||
        installments.any((x) => x.amountMinor <= 0) ||
        installments.fold<int>(0, (sum, x) => sum + x.amountMinor) !=
            plan['totalAmountMinor']) {
      throw invalid;
    }
    if (plan['mode'] == 'Split' &&
        (installments.length != 2 || !sequences.containsAll({1, 2}))) {
      throw invalid;
    }
    return installments;
  }

  Future<Uri> submit(
    String owner,
    bool Function() sameOwner,
    Map<String, Object?> request,
    Map<String, dynamic> quote,
  ) async {
    if (_submitting) throw invalid;
    _submitting = true;
    try {
      final fingerprint = _digest(jsonEncode(request));
      var state = _load(owner);
      if (state?['paid'] == true &&
          state?['submittedQuote'] == _digest(quote['quoteToken'] as String)) {
        throw invalid;
      }
      if (state?['received'] == true && state?['finished'] != true) {
        throw invalid;
      }
      if (state == null || state['finished'] == true) {
        state = {
          'fingerprint': fingerprint,
          'submittedQuote': _digest(quote['quoteToken'] as String),
          'cart': _digest(jsonEncode(request['items'])),
          'orderKey': _key(),
          'attemptKey': _key(),
          'orderRequestState': 'prepared',
        };
        _save(owner, state);
      }
      if (state['fingerprint'] != fingerprint) {
        throw const ApiContractException(
          'An earlier checkout is unresolved. Resume it with its original items and shipping details.',
        );
      }
      if (!sameOwner()) throw invalid;
      await saveDraft(
        _slot(owner),
        jsonEncode({'request': request, 'quote': quote}),
      );
      if (!sameOwner()) throw invalid;
      state = {...state, 'orderRequestState': 'sent'};
      _save(owner, state);
      late final Object? order;
      try {
        order = await api.postJson(
          '/api/orders',
          {...request, 'quoteToken': quote['quoteToken']},
          authenticated: true,
          idempotencyKey: state['orderKey'] as String,
        );
      } on ApiHttpException catch (e) {
        if (!sameOwner()) throw invalid;
        // HTTP validation/availability rejections are definitive. Keep the same
        // idempotency state for transport failures and other ambiguous outcomes.
        final knownDefinitiveConflict =
            e.statusCode == 409 &&
            const {
              'checkout_quote_expired',
              'checkout_quote_changed',
              'inventory_unavailable',
            }.contains(e.code);
        final definitiveRejection =
            (e.statusCode >= 400 &&
                e.statusCode < 500 &&
                (e.statusCode != 409 || knownDefinitiveConflict)) ||
            e.statusCode == 503;
        if (state['orderId'] == null && definitiveRejection) {
          _save(owner, {...state, 'finished': true});
          await saveDraft(_slot(owner), null);
        }
        rethrow;
      }
      if (!sameOwner()) throw invalid;
      if (order is! Map ||
          order['orderId'] is! int ||
          (order['orderId'] as int) <= 0 ||
          order['total'] != quote['total'] ||
          order['currency'] != quote['currency'] ||
          (state['orderId'] != null && state['orderId'] != order['orderId'])) {
        throw invalid;
      }
      final id = order['orderId'];
      state['orderId'] = id;
      _save(owner, state);
      if (!sameOwner()) throw invalid;
      if (order['paymentStatus'] == 'Paid' ||
          order['paymentStatus'] == 'RequiresReview') {
        throw invalid;
      }
      late final Object? a;
      final serverMode = order['paymentMode'];
      if (serverMode == 'Split' || serverMode == 'Snpl') {
        final plan = await paymentPlan(id);
        if (!sameOwner() ||
            plan == null ||
            plan['orderId'] != id ||
            plan['paymentPlanId'] is! String ||
            plan['totalAmountMinor'] !=
                ((order['total'] as num) * 100).round() ||
            plan['currency'] != order['currency'] ||
            plan['mode'] != serverMode) {
          throw invalid;
        }
        final installments = (plan['installments'] as List)
            .whereType<Map<String, dynamic>>();
        final first = installments
            .where(
              (x) =>
                  x['sequenceNumber'] == 1 &&
                  x['status'] == 'Unpaid' &&
                  x['canPay'] == true,
            )
            .toList();
        if (first.length != 1 ||
            first.single['installmentId'] is! String ||
            installments.fold<int>(
                  0,
                  (sum, item) =>
                      sum +
                      (item['amountMinor'] is int
                          ? item['amountMinor'] as int
                          : -1),
                ) !=
                plan['totalAmountMinor']) {
          throw invalid;
        }
        final installmentId = first.single['installmentId'] as String;
        final attemptKey = await _prepareSubmitInstallmentKey(
          owner,
          sameOwner,
          state,
          id,
          plan,
          installmentId,
        );
        final checkout = await payInstallment(
          id,
          installmentId,
          attemptKey,
        );
        if (!sameOwner()) throw invalid;
        state.addAll({
          'planId': plan['paymentPlanId'],
          'planMode': plan['mode'],
          'installmentId': first.single['installmentId'],
          'attempt': checkout.paymentAttemptId,
          'session': checkout.checkoutSessionId,
        });
        _save(owner, state);
        return checkout.uri;
      } else {
        // A client-requested plan must never be silently downgraded by an
        // inconsistent server response into a full-order charge.
        if (request['paymentPlan'] != null ||
            (serverMode != null && serverMode != 'Single')) {
          throw invalid;
        }
        a = await api.postJson(
          '/api/orders/$id/payment-attempts',
          {},
          authenticated: true,
          idempotencyKey: state['attemptKey'] as String,
        );
      }
      if (!sameOwner()) throw invalid;
      if (a is! Map ||
          a['orderId'] != id ||
          a['paymentAttemptId'] is! String ||
          a['checkoutSessionId'] is! String ||
          !RegExp(r'^cs_test_[a-zA-Z0-9]+$').hasMatch(a['checkoutSessionId']) ||
          (state['attempt'] != null &&
              state['attempt'] != a['paymentAttemptId'])) {
        throw invalid;
      }
      state.addAll({
        'attempt': a['paymentAttemptId'],
        'session': a['checkoutSessionId'],
      });
      _save(owner, state);
      final uri = Uri.tryParse(a['hostedCheckoutUrl'] as String? ?? '');
      if (!sameOwner() ||
          uri == null ||
          uri.scheme != 'https' ||
          uri.host != 'checkout.stripe.com' ||
          uri.userInfo.isNotEmpty ||
          uri.port != 443 ||
          uri.pathSegments.length != 3 ||
          !const {'c', 'g'}.contains(uri.pathSegments[0]) ||
          uri.pathSegments[1] != 'pay' ||
          uri.pathSegments.last != a['checkoutSessionId']) {
        throw invalid;
      }
      return uri;
    } finally {
      _submitting = false;
    }
  }

  Future<CheckoutStatus?> status(
    String owner, {
    String? session,
    required bool cancel,
  }) async {
    final s = _load(owner);
    if (s == null ||
        s['orderId'] is! int ||
        s['attempt'] == null ||
        (!cancel && session != s['session'])) {
      return null;
    }
    final id = s['orderId'] as int;
    final h = await api.getJson(
      '/api/orders/$id/payments',
      authenticated: true,
    );
    if (h is! Map<String, dynamic> ||
        h['orderId'] != id ||
        h['currency'] != 'EGP' ||
        h['orderTotalMinor'] is! int ||
        h['confirmedPaidMinor'] is! int ||
        h['remainingMinor'] is! int ||
        h['paymentStatus'] is! String ||
        _load(owner)?['attempt'] != s['attempt']) {
      throw invalid;
    }
    final orderTotalMinor = h['orderTotalMinor'] as int;
    final confirmedPaidMinor = h['confirmedPaidMinor'] as int;
    final remainingMinor = h['remainingMinor'] as int;
    final paymentStatus = h['paymentStatus'] as String;
    late final SettlementDecision decision;
    try {
      decision = SettlementDecision.parse(
        h['settlement'],
        orderTotalMinor: orderTotalMinor,
        confirmedPaidMinor: confirmedPaidMinor,
        remainingMinor: remainingMinor,
        paymentStatus: paymentStatus,
      );
    } on FormatException {
      throw invalid;
    }
    final planAttempt = s['planId'] is String;
    final matchingTransaction =
        planAttempt &&
        (h['transactions'] as List?)?.whereType<Map<String, dynamic>>().any(
              (tx) =>
                  tx['paymentAttemptId'] == s['attempt'] &&
                  tx['checkoutSessionId'] == s['session'] &&
                  tx['status'] == 'Succeeded' &&
                  tx['type'] == 'Charge',
            ) ==
            true;
    if ((!_sameAttempt(decision.paymentAttemptId, s['attempt']) ||
            decision.checkoutSessionId != s['session']) &&
        !(planAttempt && matchingTransaction)) {
      throw invalid;
    }
    final status = decision.settlementStatus;
    CheckoutStatus result(
      CheckoutState state, {
      List<CheckoutPlanInstallment> installments = const [],
    }) => CheckoutStatus(
      state,
      settlement: decision,
      orderId: id,
      orderTotalMinor: orderTotalMinor,
      confirmedPaidMinor: confirmedPaidMinor,
      remainingMinor: remainingMinor,
      currency: h['currency'] as String,
      installments: installments,
    );
    if (status == 'PartiallyPaid') {
      if (!planAttempt ||
          !matchingTransaction ||
          !decision.providerPaymentVerified ||
          paymentStatus != 'PartiallyPaid' ||
          orderTotalMinor != confirmedPaidMinor + remainingMinor ||
          remainingMinor <= 0 ||
          decision.canFulfill) {
        throw invalid;
      }
      final plan = _requireActivePlan(await paymentPlan(id), id);
      if (!samePlanId(plan['paymentPlanId'], s['planId']) ||
          plan['mode'] != s['planMode'] ||
          plan['totalAmountMinor'] != orderTotalMinor ||
          plan['currency'] != h['currency']) {
        throw invalid;
      }
      final installments = _validatedInstallments(plan);
      // Older initial checkout drafts may lack the first installment ID.
      final selected = installments
          .where(
            (x) => s['installmentId'] is String
                ? x.installmentId == s['installmentId']
                : x.sequenceNumber == 1,
          )
          .toList();
      final paid = installments.where((x) => x.status == 'Paid');
      final matchedCharge = (h['transactions'] as List?)
          ?.whereType<Map<String, dynamic>>()
          .where(
            (tx) =>
                tx['paymentAttemptId'] == s['attempt'] &&
                tx['checkoutSessionId'] == s['session'] &&
                tx['status'] == 'Succeeded' &&
                tx['type'] == 'Charge',
          )
          .toList();
      if (selected.length != 1 ||
          selected.single.status != 'Paid' ||
          installments.any((x) => x.status != 'Paid' && x.status != 'Unpaid') ||
          paid.fold<int>(0, (sum, x) => sum + x.amountMinor) !=
              confirmedPaidMinor ||
          matchedCharge == null ||
          matchedCharge.length != 1 ||
          matchedCharge.single['currency'] != 'EGP' ||
          matchedCharge.single['amountMinor'] != selected.single.amountMinor) {
        throw invalid;
      }
      if (matchedCharge.single['successWebhookProcessed'] != true) {
        return result(CheckoutState.received);
      }
      _save(owner, {...s, 'partial': true});
      return result(CheckoutState.partial, installments: installments);
    }
    if (status == 'Paid') {
      if (!decision.providerPaymentVerified ||
          paymentStatus != 'Paid' ||
          orderTotalMinor != confirmedPaidMinor ||
          remainingMinor != 0 ||
          decision.canInitiatePayment) {
        throw invalid;
      }
      if (!decision.successWebhookProcessed) {
        if (decision.canFulfill) throw invalid;
        _save(owner, {...s, 'received': true});
        return result(CheckoutState.received);
      }
    } else if ((decision.providerPaymentVerified && !decision.requiresReview) ||
        paymentStatus == 'Paid' ||
        s['received'] == true) {
      throw invalid;
    }
    if (decision.requiresReview) {
      return result(CheckoutState.review);
    }
    final paid = status == 'Paid';
    final closed = status == 'Expired' || status == 'Cancelled';
    if (paid || closed) {
      if (s['finished'] != true) {
        await saveDraft(_slot(owner), null);
        if (_load(owner)?['attempt'] != s['attempt']) throw invalid;
        _save(owner, {...s, 'finished': true, 'paid': paid});
      }
      return result(paid ? CheckoutState.paid : CheckoutState.closed);
    }
    final state = switch (status) {
      'PartiallyRefunded' || 'Refunded' => CheckoutState.review,
      'Failed' || 'Canceled' => CheckoutState.unsuccessful,
      'Processing' ||
      'Created' ||
      'RequiresCustomerAction' ||
      'Unknown' ||
      'Unpaid' => CheckoutState.pending,
      _ => throw invalid,
    };
    return result(state);
  }

  bool consumePaidCart(String owner, List<Map<String, int?>> items) {
    final s = _load(owner);
    if (s == null || s['paid'] != true || s['cartHandled'] == true) {
      return false;
    }
    if (_digest(jsonEncode(items)) != s['cart']) return false;
    _save(owner, {...s, 'cartHandled': true});
    return true;
  }

  void open(Uri url) => tab.open(url.toString());
}

enum CheckoutState {
  pending,
  received,
  partial,
  paid,
  closed,
  unsuccessful,
  review,
}

final class CheckoutStatus {
  const CheckoutStatus(
    this.state, {
    required this.settlement,
    required this.orderId,
    required this.orderTotalMinor,
    required this.confirmedPaidMinor,
    required this.remainingMinor,
    required this.currency,
    this.installments = const [],
  });

  final CheckoutState state;
  final SettlementDecision settlement;
  final int orderId;
  final int orderTotalMinor;
  final int confirmedPaidMinor;
  final int remainingMinor;
  final String currency;
  final List<CheckoutPlanInstallment> installments;

  CheckoutPlanInstallment? get nextPayableInstallment =>
      installments.where((x) => x.sequenceNumber > 1 && x.canPay).firstOrNull;

  /// Payment can be confirmed while the backend still blocks fulfillment.
  bool get canFulfill => settlement.canFulfill;
}

final class CheckoutPlanInstallment {
  const CheckoutPlanInstallment({
    required this.installmentId,
    required this.sequenceNumber,
    required this.amountMinor,
    required this.currency,
    required this.status,
    required this.displayStatus,
    required this.canPay,
  });

  final String installmentId;
  final int sequenceNumber;
  final int amountMinor;
  final String currency;
  final String status;
  final String displayStatus;
  final bool canPay;
}

final class InstallmentCheckout {
  const InstallmentCheckout(
    this.uri,
    this.paymentAttemptId,
    this.checkoutSessionId,
  );
  final Uri uri;
  final String paymentAttemptId;
  final String checkoutSessionId;
}

bool _sameAttempt(String? response, Object? expected) =>
    response != null &&
    expected is String &&
    response.toLowerCase() == expected.toLowerCase();

bool samePlanId(Object? response, Object? expected) =>
    response is String &&
    expected is String &&
    response.toLowerCase() == expected.toLowerCase();
