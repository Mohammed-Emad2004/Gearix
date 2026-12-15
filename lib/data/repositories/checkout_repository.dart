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
    return draft;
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

  static String _key() {
    final rng = Random.secure();
    return base64UrlEncode(List.generate(24, (_) => rng.nextInt(256)));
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
        // These rejections occur after the existing-key lookup and before reservation.
        if (state['orderId'] == null &&
            e.statusCode == 409 &&
            const {
              'checkout_quote_expired',
              'checkout_quote_changed',
              'inventory_unavailable',
            }.contains(e.code)) {
          await saveDraft(_slot(owner), null);
          _save(owner, {...state, 'finished': true});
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
      final a = await api.postJson(
        '/api/orders/$id/payment-attempts',
        {},
        authenticated: true,
        idempotencyKey: state['attemptKey'] as String,
      );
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
        s['attempt'] == null ||
        (!cancel && session != s['session'])) {
      return null;
    }
    final id = s['orderId'];
    final h = await api.getJson(
      '/api/orders/$id/payments',
      authenticated: true,
    );
    if (h is! Map<String, dynamic> ||
        h['orderId'] != id ||
        h['currency'] != 'EGP' ||
        _load(owner)?['attempt'] != s['attempt']) {
      throw invalid;
    }
    late final SettlementDecision decision;
    try {
      decision = SettlementDecision.parse(h['settlement']);
    } on FormatException {
      throw invalid;
    }
    if (!_sameAttempt(decision.paymentAttemptId, s['attempt']) ||
        decision.checkoutSessionId != s['session']) {
      throw invalid;
    }
    final status = decision.settlementStatus;
    if (status == 'Paid') {
      if (!decision.providerPaymentVerified ||
          h['paymentStatus'] != 'Paid' ||
          decision.canInitiatePayment) {
        throw invalid;
      }
      if (!decision.successWebhookProcessed) {
        if (decision.canFulfill) throw invalid;
        _save(owner, {...s, 'received': true});
        return CheckoutStatus(CheckoutState.received, settlement: decision);
      }
    } else if (decision.providerPaymentVerified ||
        h['paymentStatus'] == 'Paid' ||
        s['received'] == true) {
      throw invalid;
    }
    if (decision.requiresReview) {
      return CheckoutStatus(CheckoutState.review, settlement: decision);
    }
    final paid = status == 'Paid';
    final closed = status == 'Expired' || status == 'Cancelled';
    if (paid || closed) {
      if (s['finished'] != true) {
        await saveDraft(_slot(owner), null);
        if (_load(owner)?['attempt'] != s['attempt']) throw invalid;
        _save(owner, {...s, 'finished': true, 'paid': paid});
      }
      return CheckoutStatus(
        paid ? CheckoutState.paid : CheckoutState.closed,
        settlement: decision,
      );
    }
    final state = switch (status) {
      'Failed' || 'Canceled' => CheckoutState.unsuccessful,
      'Processing' ||
      'Created' ||
      'RequiresCustomerAction' ||
      'Unknown' ||
      'Unpaid' => CheckoutState.pending,
      _ => throw invalid,
    };
    return CheckoutStatus(state, settlement: decision);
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

enum CheckoutState { pending, received, paid, closed, unsuccessful, review }

final class CheckoutStatus {
  const CheckoutStatus(this.state, {required this.settlement});

  final CheckoutState state;
  final SettlementDecision settlement;

  /// Payment can be confirmed while the backend still blocks fulfillment.
  bool get canFulfill => settlement.canFulfill;
}

bool _sameAttempt(String? response, Object? expected) =>
    response != null &&
    expected is String &&
    response.toLowerCase() == expected.toLowerCase();
