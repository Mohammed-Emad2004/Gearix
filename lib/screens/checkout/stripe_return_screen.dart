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
      final normalized = AppRoutes.normalizeBrowserRoute(route);
      final parsed = Uri.parse(normalized);
      final ids = parsed.path == AppRoutes.checkoutSuccess
          ? parsed.queryParametersAll['session_id']
          : null;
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
  CheckoutStatus? currentStatus;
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
    if (!mounted) return;
    timer?.cancel();
    setState(() {
      loading = true;
      failed = false;
    });
    try {
      if (!widget.isCurrentSession()) {
        if (mounted) {
          setState(() {
            loading = false;
            failed = true;
            state = null;
            settlement = null;
            currentStatus = null;
          });
        }
        return;
      }
      final value = await widget.repo.status(
        widget.owner,
        session: widget.session,
        cancel: widget.cancel,
      );
      if (!mounted || !widget.isCurrentSession()) return;
      setState(() {
        state = value?.state;
        settlement = value?.settlement;
        currentStatus = value;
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
          currentStatus = null;
        });
      }
    } finally {
      // Keep the return UI from remaining in a loading state for any early
      // return or future transport implementation that does not throw.
      if (mounted && loading) setState(() => loading = false);
    }
  }

  Future<void> _continueInstallment() async {
    final status = currentStatus;
    final next = status?.nextPayableInstallment;
    if (state != CheckoutState.partial ||
        settlement?.canInitiatePayment != true ||
        next == null ||
        !widget.isCurrentSession()) {
      return;
    }
    setState(() {
      loading = true;
      failed = false;
    });
    try {
      final url = await widget.repo.payPlanInstallment(
        widget.owner,
        widget.isCurrentSession,
        status!.orderId,
        next.installmentId,
      );
      if (!mounted || !widget.isCurrentSession()) return;
      widget.repo.open(url);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      if (mounted) setState(() => loading = false);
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
                  CheckoutState.partial =>
                    Localizations.localeOf(context).languageCode == 'ar'
                        ? 'تم تأكيد هذا القسط. يمكنك متابعة باقي الخطة من تفاصيل الطلب.'
                        : 'This installment is confirmed. Continue the remaining plan from order details.',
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
        if (state == CheckoutState.partial && currentStatus != null) ...[
          const SizedBox(height: 12),
          _PartialSettlementDetails(status: currentStatus!),
          if (settlement?.canInitiatePayment == true &&
              currentStatus!.nextPayableInstallment?.canPay == true)
            FilledButton(
              onPressed: loading ? null : _continueInstallment,
              child: Text(
                Localizations.localeOf(context).languageCode == 'ar'
                    ? 'متابعة دفع القسط المتبقي'
                    : 'Continue with remaining installment',
              ),
            ),
        ],
        if (failed ||
            state == null ||
            state == CheckoutState.pending ||
            state == CheckoutState.received ||
            state == CheckoutState.partial ||
            state == CheckoutState.review ||
            state == CheckoutState.unsuccessful ||
            state == CheckoutState.closed)
          TextButton(onPressed: _read, child: Text(l.checkoutRefresh)),
      ],
    );
  }
}

class _PartialSettlementDetails extends StatelessWidget {
  const _PartialSettlementDetails({required this.status});
  final CheckoutStatus status;

  String money(int minor) =>
      '${status.currency} ${(minor / 100).toStringAsFixed(2)}';

  @override
  Widget build(BuildContext context) {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    final first = status.installments
        .where((x) => x.sequenceNumber == 1)
        .firstOrNull;
    final second = status.installments
        .where((x) => x.sequenceNumber == 2)
        .firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${ar ? 'رقم الطلب' : 'Order'} #${status.orderId}'),
        Text(
          '${ar ? 'الإجمالي' : 'Order total'}: ${money(status.orderTotalMinor)}',
        ),
        Text(
          '${ar ? 'المؤكد' : 'Confirmed paid'}: ${money(status.confirmedPaidMinor)}',
        ),
        Text(
          '${ar ? 'المتبقي' : 'Remaining'}: ${money(status.remainingMinor)}',
        ),
        Text(
          ar
              ? 'تم التحقق من الدفعة الأولى بواسطة Gearix.'
              : 'The first installment was verified by Gearix.',
        ),
        if (first != null)
          Text(
            '${ar ? 'القسط الأول' : 'Installment 1'}: ${first.displayStatus}',
          ),
        if (second != null)
          Text(
            '${ar ? 'القسط الثاني' : 'Installment 2'}: ${second.displayStatus}',
          ),
        Text(
          ar
              ? 'الطلب غير مؤهل للتنفيذ بعد.'
              : 'Fulfillment is not eligible yet.',
        ),
      ],
    );
  }
}
