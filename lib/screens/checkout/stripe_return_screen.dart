import 'dart:async';

import '../../state/app_store.dart';
import '../../data/repositories/checkout_repository.dart';
import '../../models/settlement_decision.dart';

import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';
import '../../navigation/app_routes.dart';

enum _ReturnState { success, missingReference, interrupted }

class StripeReturnScreen extends StatelessWidget {
  const StripeReturnScreen._(this._state, this.store, this.session);
  const StripeReturnScreen.cancel({required AppStore store})
    : this._(_ReturnState.interrupted, store, null);

  factory StripeReturnScreen.success(String route, {required AppStore store}) {
    // The redirect is untrusted. Check its shape only; never display the ID
    // or use it to mark an order paid.
    try {
      final ids = Uri.parse(route).queryParametersAll['session_id'];
      if (ids != null &&
          ids.length == 1 &&
          RegExp(r'^cs_test_[a-zA-Z0-9]{1,247}$').hasMatch(ids.single)) {
        return StripeReturnScreen._(_ReturnState.success, store, ids.single);
      }
    } on FormatException {
      // Invalid percent encoding gets the same guidance as a missing ID.
    }
    return StripeReturnScreen._(_ReturnState.missingReference, store, null);
  }

  final _ReturnState _state;
  final AppStore store;
  final String? session;

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final theme = Theme.of(context);
    final interrupted = _state == _ReturnState.interrupted;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gearix'),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        interrupted
                            ? Icons.pause_circle_outline
                            : Icons.receipt_long,
                        size: 48,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(height: 20),
                      Semantics(
                        header: true,
                        child: Text(
                          interrupted
                              ? strings.stripeInterrupted
                              : strings.stripeReturned,
                          style: theme.textTheme.headlineSmall,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (_state == _ReturnState.missingReference)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            strings.stripeMissing,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      Text(
                        interrupted
                            ? strings.stripeCancelBody
                            : strings.stripeSuccessBody,
                        textAlign: TextAlign.center,
                      ),
                      if (_state != _ReturnState.missingReference &&
                          store.checkout != null)
                        ListenableBuilder(
                          listenable: store,
                          builder: (context, _) {
                            final owner = store.authenticatedEmail;
                            if (owner == null || !store.isAuthenticated) {
                              return TextButton(
                                onPressed: () => Navigator.pushNamed(
                                  context,
                                  AppRoutes.signIn,
                                ),
                                child: Text(strings.authSignIn),
                              );
                            }
                            return _PaymentStatus(
                              key: ValueKey((owner, session, interrupted)),
                              repo: store.checkout!,
                              owner: owner,
                              isCurrentSession: () =>
                                  store.isAuthenticated &&
                                  store.authenticatedEmail == owner,
                              onPaid: () {
                                if (store.authenticatedEmail != owner) return;
                                final items = [
                                  for (final line in store.cartItems)
                                    {
                                      'productId': int.tryParse(
                                        line.product.id,
                                      ),
                                      'quantity': line.quantity,
                                    },
                                ];
                                if (store.checkout!.consumePaidCart(
                                  owner,
                                  items,
                                )) {
                                  store.clearCart();
                                }
                              },
                              session: session,
                              cancel: interrupted,
                            );
                          },
                        ),
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: () => Navigator.of(context)
                            .pushNamedAndRemoveUntil(
                              AppRoutes.products,
                              (_) => false,
                            ),
                        child: Text(strings.stripeReturnStore),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PaymentStatus extends StatefulWidget {
  const _PaymentStatus({
    super.key,
    required this.repo,
    required this.owner,
    required this.isCurrentSession,
    required this.onPaid,
    required this.session,
    required this.cancel,
  });
  final CheckoutRepository repo;
  final String owner;
  final bool Function() isCurrentSession;
  final VoidCallback onPaid;
  final String? session;
  final bool cancel;
  @override
  State<_PaymentStatus> createState() => _PaymentStatusState();
}

class _PaymentStatusState extends State<_PaymentStatus> {
  CheckoutState? state;
  SettlementDecision? settlement;
  bool loading = true, failed = false;
  Timer? timer;
  int polls = 0;
  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> _read() async {
    if (!mounted || !widget.isCurrentSession()) return;
    timer?.cancel();
    setState(() {
      loading = true;
      failed = false;
    });
    try {
      final value = await widget.repo.status(
        widget.owner,
        session: widget.session,
        cancel: widget.cancel,
      );
      if (!mounted || !widget.isCurrentSession()) return;
      setState(() {
        state = value?.state;
        settlement = value?.settlement;
        loading = false;
      });
      if (value?.state == CheckoutState.paid) widget.onPaid();
      if ((value?.state == CheckoutState.pending ||
              value?.state == CheckoutState.received) &&
          ++polls < 12) {
        timer = Timer(const Duration(seconds: 5), _read);
      }
    } catch (_) {
      if (mounted && widget.isCurrentSession()) {
        setState(() {
          loading = false;
          failed = true;
          settlement = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    if (loading) return const LinearProgressIndicator();
    return Column(
      children: [
        Text(
          failed
              ? l.checkoutUnavailable
              : switch (state) {
                  CheckoutState.paid => l.checkoutPaid,
                  CheckoutState.received => l.checkoutReceived,
                  CheckoutState.unsuccessful => l.checkoutAttemptEnded,
                  CheckoutState.review => l.checkoutNeedsReview,
                  CheckoutState.closed => l.checkoutClosed,
                  CheckoutState.pending => l.checkoutPending,
                  null => l.stripeMissing,
                },
        ),
        // Keep payment confirmation visible while preserving the independent
        // backend fulfillment decision. This screen exposes no fulfillment
        // action; a false value must never be promoted to eligibility.
        if (state == CheckoutState.paid && settlement?.canFulfill == false)
          Text(l.checkoutReceived),
        if (failed ||
            state == CheckoutState.pending ||
            state == CheckoutState.received ||
            state == CheckoutState.review ||
            state == CheckoutState.unsuccessful)
          TextButton(onPressed: _read, child: Text(l.checkoutRefresh)),
      ],
    );
  }
}
