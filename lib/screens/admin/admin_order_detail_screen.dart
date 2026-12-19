import 'package:material_ui/material_ui.dart';

import '../../core/network/api_exception.dart';
import '../../data/repositories/admin_dashboard_repository.dart';
import '../../data/repositories/refunds_repository.dart';
import '../../l10n/l10n.dart';

class AdminOrderDetailScreen extends StatefulWidget {
  const AdminOrderDetailScreen({
    super.key,
    required this.orderId,
    required this.dashboardRepository,
    this.refundsRepository,
  });

  final int orderId;
  final AdminDashboardRepository dashboardRepository;
  final RefundsRepository? refundsRepository;

  @override
  State<AdminOrderDetailScreen> createState() => _AdminOrderDetailScreenState();
}

class _AdminOrderDetailScreenState extends State<AdminOrderDetailScreen> {
  late Future<AdminOrderDetail> _load = widget.dashboardRepository
      .getOrderDetail(widget.orderId);

  void _refresh() => setState(() {
    _load = widget.dashboardRepository.getOrderDetail(widget.orderId);
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text('${l10n.refundDetails} #${widget.orderId}'),
        actions: [
          IconButton(
            onPressed: _refresh,
            tooltip: l10n.ordersRefresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: FutureBuilder<AdminOrderDetail>(
        future: _load,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            final err = snapshot.error;
            final status = err is ApiHttpException ? err.statusCode : 0;
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      status == 403
                          ? l10n.refundForbidden
                          : l10n.refundLoadError,
                      textAlign: TextAlign.center,
                    ),
                    if (status != 403)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: FilledButton(
                          onPressed: _refresh,
                          child: Text(l10n.coreRetry),
                        ),
                      ),
                  ],
                ),
              ),
            );
          }

          final d = snapshot.requireData;
          final currency = d.currency ?? 'EGP';
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!d.refundsEnabled)
                      Card(
                        color: theme.colorScheme.secondaryContainer,
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              const Icon(Icons.shield_outlined),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(l10n.adminRefundsDisabledNotice),
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 12),
                    _SectionCard(
                      title: l10n.adminOrderInfo,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              Chip(
                                label: Text(
                                  '${l10n.refundPaymentFilter}: ${d.paymentStatus ?? '—'}',
                                ),
                              ),
                              Chip(
                                label: Text(
                                  '${l10n.adminFulfillmentFilter}: ${d.fulfillmentStatus}',
                                ),
                              ),
                              Chip(
                                label: Text(
                                  d.canWrite
                                      ? l10n.adminWriteEnabledBadge
                                      : l10n.adminReadOnlyAuditBadge,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          _kv(
                            l10n.refundCreated,
                            '${d.createdAtUtc.toLocal()}',
                          ),
                          _kv(
                            l10n.adminCustomerInfo,
                            [d.customerName, d.customerEmail, d.customerPhone]
                                .where((e) => e != null && e.trim().isNotEmpty)
                                .join(' · '),
                          ),
                          if ([
                            d.shippingStreet,
                            d.shippingBuilding,
                            d.shippingCity,
                            d.shippingGovernorate,
                          ].any((e) => e != null && e.trim().isNotEmpty))
                            _kv(
                              l10n.adminShippingInfo,
                              [
                                    d.shippingStreet,
                                    d.shippingBuilding,
                                    d.shippingCity,
                                    d.shippingGovernorate,
                                  ]
                                  .where(
                                    (e) => e != null && e.trim().isNotEmpty,
                                  )
                                  .join(', '),
                            ),
                          const Divider(height: 20),
                          Text(
                            l10n.adminItems,
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: 6),
                          for (final item in d.items)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${item.productName} × ${item.quantity}',
                                    ),
                                  ),
                                  Text(
                                    '${item.lineTotal.toStringAsFixed(2)} $currency',
                                  ),
                                ],
                              ),
                            ),
                          const Divider(height: 20),
                          if (d.subtotal != null)
                            _kv(
                              l10n.shopSubtotal,
                              '${d.subtotal!.toStringAsFixed(2)} $currency',
                            ),
                          if (d.shipping != null)
                            _kv(
                              l10n.shopDeliveryFee,
                              '${d.shipping!.toStringAsFixed(2)} $currency',
                            ),
                          if (d.discount != null && d.discount != 0)
                            _kv(
                              l10n.shopPromoDiscount,
                              '-${d.discount!.toStringAsFixed(2)} $currency',
                            ),
                          _kv(
                            l10n.shopTotalEgp,
                            '${d.total.toStringAsFixed(2)} $currency',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    _SectionCard(
                      title: l10n.adminPaymentInfo,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.adminPaymentAttempts,
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: 6),
                          if (d.attempts.isEmpty) Text(l10n.adminNoAttempts),
                          for (final a in d.attempts)
                            Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                title: Text('${a.provider} · ${a.status}'),
                                subtitle: Text(
                                  [
                                    '${(a.amountMinor / 100).toStringAsFixed(2)} ${a.currencyCode}',
                                    if (a.paymentIntentReference != null)
                                      'PI: ${a.paymentIntentReference}',
                                    if (a.safeFailureCategory != null)
                                      'Diagnostic: ${a.safeFailureCategory}',
                                    '${a.createdAtUtc.toLocal()}',
                                  ].join('\n'),
                                ),
                                isThreeLine: true,
                              ),
                            ),
                          const SizedBox(height: 10),
                          Text(
                            l10n.adminPaymentTransactions,
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: 6),
                          if (d.transactions.isEmpty)
                            Text(l10n.adminNoTransactions),
                          for (final tx in d.transactions)
                            Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${tx.type} · ${tx.status} · ${(tx.amountMinor / 100).toStringAsFixed(2)} ${tx.currencyCode}',
                                      style: theme.textTheme.titleSmall,
                                    ),
                                    const SizedBox(height: 4),
                                    SelectableText(
                                      'Ref: ${tx.providerTransactionReference}',
                                    ),
                                    if (tx.providerChargeReference != null)
                                      SelectableText(
                                        'Charge: ${tx.providerChargeReference}',
                                      ),
                                    Text(
                                      'Verified: ${tx.verifiedAtUtc.toLocal()}',
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    _SectionCard(
                      title: l10n.adminRefundInfo,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final cap in d.chargeCapacities)
                            Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              child: ListTile(
                                leading: const Icon(
                                  Icons.account_balance_wallet_outlined,
                                ),
                                title: Text(l10n.refundCapacity),
                                subtitle: Text(
                                  '${l10n.refundCaptured}: ${(cap.capturedAmountMinor / 100).toStringAsFixed(2)} $currency · '
                                  '${l10n.refundAvailable}: ${(cap.availableRefundMinor / 100).toStringAsFixed(2)} $currency'
                                  '${cap.diagnosticCode != null ? '\n${l10n.refundDiagnostic}: ${cap.diagnosticCode}' : ''}',
                                ),
                              ),
                            ),
                          Text(
                            l10n.refundHistory,
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: 6),
                          if (d.refundRequests.isEmpty)
                            Text(l10n.refundNoHistory),
                          for (final r in d.refundRequests)
                            Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ExpansionTile(
                                title: Text(
                                  '${r.status} · ${(r.amountMinor / 100).toStringAsFixed(2)} ${r.currency}',
                                ),
                                subtitle: Text(
                                  '${r.reasonCategory} · Requested by: ${r.requestedBy}',
                                ),
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      0,
                                      16,
                                      12,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Text(
                                          '${l10n.refundReason}: ${r.reasonDetail}',
                                        ),
                                        if (r.approvedBy != null)
                                          Text('Approved by: ${r.approvedBy}'),
                                        if (r.providerRefundReference != null)
                                          SelectableText(
                                            'Stripe Refund: ${r.providerRefundReference}',
                                          ),
                                        if (r.diagnosticCode != null)
                                          Text(
                                            '${l10n.refundDiagnostic}: ${r.diagnosticCode}',
                                          ),
                                        const SizedBox(height: 6),
                                        Text(
                                          l10n.refundTimeline,
                                          style: theme.textTheme.labelLarge,
                                        ),
                                        for (final tr in r.transitions)
                                          ListTile(
                                            dense: true,
                                            contentPadding: EdgeInsets.zero,
                                            title: Text(
                                              '#${tr.sequence}: ${tr.from ?? '—'} → ${tr.to}',
                                            ),
                                            subtitle: Text(
                                              '${tr.reasonCode} · ${tr.createdAtUtc.toLocal()}',
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          const SizedBox(height: 10),
                          Text(
                            l10n.adminExternalRefunds,
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: 6),
                          if (d.externalRefunds.isEmpty)
                            Text(l10n.adminNoExternalRefunds),
                          for (final ext in d.externalRefunds)
                            Card(
                              color: ext.reconciliationStatus == 'NeedsReview'
                                  ? theme.colorScheme.errorContainer
                                  : null,
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                leading: Icon(
                                  ext.reconciliationStatus == 'NeedsReview'
                                      ? Icons.warning_amber_rounded
                                      : Icons.receipt_outlined,
                                ),
                                title: Text(
                                  '${ext.reconciliationStatus} · ${(ext.amountMinor / 100).toStringAsFixed(2)} ${ext.currency}',
                                ),
                                subtitle: Text(
                                  '${l10n.refundExternal}\nProvider status: ${ext.providerStatus} · Ref: ${ext.reference}',
                                ),
                                isThreeLine: true,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _kv(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 170,
          child: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        Expanded(child: SelectableText(value.isEmpty ? '—' : value)),
      ],
    ),
  );
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          child,
        ],
      ),
    ),
  );
}
