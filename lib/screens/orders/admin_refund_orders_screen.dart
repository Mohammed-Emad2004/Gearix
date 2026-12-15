import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../core/network/api_exception.dart';
import '../../data/repositories/refunds_repository.dart';
import '../../l10n/l10n.dart';

class AdminRefundOrdersScreen extends StatefulWidget {
  const AdminRefundOrdersScreen({super.key, required this.repository});
  final RefundsRepository? repository;
  @override
  State<AdminRefundOrdersScreen> createState() =>
      _AdminRefundOrdersScreenState();
}

class _AdminRefundOrdersScreenState extends State<AdminRefundOrdersScreen> {
  String _payment = 'All', _refund = 'All';
  int _page = 1;
  late Future<AdminRefundOrdersPage> _load = _fetch();
  Future<AdminRefundOrdersPage> _fetch() {
    final repo = widget.repository;
    return repo == null
        ? Future.error(const ApiContractException('API unavailable.'))
        : repo.getOrders(
            page: _page,
            paymentStatus: _payment,
            refundStatus: _refund,
          );
  }

  void _refresh() => setState(() => _load = _fetch());

  String _paymentLabel(BuildContext c, String v) => switch (v) {
    'All' => c.l10n.refundAll,
    'Paid' => c.l10n.refundPaid,
    'PartiallyRefunded' => c.l10n.refundPartiallyRefunded,
    'Refunded' => c.l10n.refundRefunded,
    'RequiresReview' => c.l10n.refundReview,
    _ => v,
  };
  String _refundLabel(BuildContext c, String v) => switch (v) {
    'All' => c.l10n.refundAll,
    'Pending' => c.l10n.refundPending,
    'Unknown' => c.l10n.refundUnknown,
    'NeedsReview' => c.l10n.refundNeedsReview,
    _ => v,
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(context.l10n.adminRefundOrders),
      actions: [
        IconButton(
          onPressed: _refresh,
          tooltip: context.l10n.ordersRefresh,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: FutureBuilder<AdminRefundOrdersPage>(
      future: _load,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) return _error(context, snapshot.error, _refresh);
        final data = snapshot.requireData;
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Wrap(
                spacing: 12,
                runSpacing: 10,
                children: [
                  SizedBox(
                    width: 320,
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _payment,
                      decoration: InputDecoration(
                        labelText: context.l10n.refundPaymentFilter,
                      ),
                      items:
                          [
                                'All',
                                'Paid',
                                'PartiallyRefunded',
                                'Refunded',
                                'RequiresReview',
                              ]
                              .map(
                                (v) => DropdownMenuItem(
                                  value: v,
                                  child: Text(_paymentLabel(context, v)),
                                ),
                              )
                              .toList(),
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() {
                          _payment = v;
                          _page = 1;
                          _load = _fetch();
                        });
                      },
                    ),
                  ),
                  SizedBox(
                    width: 320,
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _refund,
                      decoration: InputDecoration(
                        labelText: context.l10n.refundStateFilter,
                      ),
                      items: ['All', 'Pending', 'Unknown', 'NeedsReview']
                          .map(
                            (v) => DropdownMenuItem(
                              value: v,
                              child: Text(_refundLabel(context, v)),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() {
                          _refund = v;
                          _page = 1;
                          _load = _fetch();
                        });
                      },
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: data.items.isEmpty
                  ? Center(child: Text(context.l10n.refundNoOrders))
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      itemCount: data.items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final order = data.items[index];
                        return Card(
                          child: ListTile(
                            leading: const Icon(Icons.receipt_long_outlined),
                            title: Text('#${order.id}'),
                            subtitle: Text(
                              '${_paymentLabel(context, order.paymentStatus ?? 'All')} · ${_statusLabel(context, order.refundStatus)}\n${order.fulfillmentStatus}',
                            ),
                            isThreeLine: true,
                            trailing: Text(
                              '${order.total.toStringAsFixed(2)} ${order.currency ?? ''}',
                            ),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => AdminRefundOrderDetailScreen(
                                  repository: widget.repository,
                                  order: order,
                                  canWrite: data.canWrite,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
            if (data.totalCount > data.pageSize)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      onPressed: _page > 1
                          ? () => setState(() {
                              _page--;
                              _load = _fetch();
                            })
                          : null,
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Text(
                      '${data.page} / ${(data.totalCount / data.pageSize).ceil()}',
                    ),
                    IconButton(
                      onPressed: data.page * data.pageSize < data.totalCount
                          ? () => setState(() {
                              _page++;
                              _load = _fetch();
                            })
                          : null,
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    ),
  );
}

Widget _error(BuildContext context, Object? error, VoidCallback retry) {
  final status = error is ApiHttpException ? error.statusCode : 0;
  final message = status == 403
      ? context.l10n.refundForbidden
      : context.l10n.refundLoadError;
  return Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          if (status != 403)
            TextButton(
              onPressed: retry,
              child: Text(context.l10n.ordersRefresh),
            ),
        ],
      ),
    ),
  );
}

String _statusLabel(BuildContext context, String? status) => switch (status) {
  null => context.l10n.refundNoActivity,
  'Reserved' => context.l10n.refundStatusReserved,
  'Dispatching' => context.l10n.refundStatusDispatching,
  'Pending' => context.l10n.refundStatusPending,
  'Unknown' => context.l10n.refundStatusUnknown,
  'Succeeded' => context.l10n.refundStatusSucceeded,
  'Failed' => context.l10n.refundStatusFailed,
  'Canceled' => context.l10n.refundStatusCanceled,
  'NeedsReview' => context.l10n.refundStatusNeedsReview,
  _ => context.l10n.refundAll,
};

int? _parseMinorAmount(String raw) {
  final value = raw.trim();
  if (!RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(value)) return null;
  final parts = value.split('.');
  final major = int.tryParse(parts.first);
  final fractional = parts.length == 1
      ? 0
      : int.tryParse(parts.last.padRight(2, '0'));
  if (major == null || fractional == null) return null;
  final minor = major * 100 + fractional;
  return minor <= 99999999 ? minor : null;
}

class AdminRefundOrderDetailScreen extends StatefulWidget {
  const AdminRefundOrderDetailScreen({
    super.key,
    required this.repository,
    required this.order,
    this.canWrite = false,
  });
  final RefundsRepository? repository;
  final AdminRefundOrder order;
  final bool canWrite;
  @override
  State<AdminRefundOrderDetailScreen> createState() =>
      _AdminRefundOrderDetailScreenState();
}

class _AdminRefundOrderDetailScreenState
    extends State<AdminRefundOrderDetailScreen> {
  late Future<
    ({
      List<RefundCharge> charges,
      List<RefundRecord> refunds,
      List<ExternalRefundEvidence> external,
    })
  >
  _load = _fetch();
  Future<
    ({
      List<RefundCharge> charges,
      List<RefundRecord> refunds,
      List<ExternalRefundEvidence> external,
    })
  >
  _fetch() async {
    final repo = widget.repository;
    if (repo == null) throw const ApiContractException('API unavailable.');
    final values = await Future.wait([
      repo.getCharges(widget.order.id),
      repo.getHistory(widget.order.id),
      repo.getExternalRefunds(widget.order.id),
    ]);
    return (
      charges: values[0] as List<RefundCharge>,
      refunds: values[1] as List<RefundRecord>,
      external: values[2] as List<ExternalRefundEvidence>,
    );
  }

  void _refresh() => setState(() => _load = _fetch());

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('${context.l10n.refundDetails} #${widget.order.id}'),
      actions: [
        IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh)),
      ],
    ),
    body:
        FutureBuilder<
          ({
            List<RefundCharge> charges,
            List<RefundRecord> refunds,
            List<ExternalRefundEvidence> external,
          })
        >(
          future: _load,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return _error(context, snapshot.error, _refresh);
            }
            final data = snapshot.requireData;
            final active =
                data.refunds.any(
                  (r) => const [
                    'Reserved',
                    'Dispatching',
                    'Pending',
                    'Unknown',
                    'NeedsReview',
                  ].contains(r.status),
                ) ||
                data.external.any(
                  (r) =>
                      r.countsAgainstCapacity &&
                      (r.linkedTransactionId == null ||
                          r.reconciliationStatus == 'NeedsReview'),
                );
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: ListTile(
                    title: Text(context.l10n.refundPaymentFilter),
                    subtitle: Text(widget.order.paymentStatus ?? '—'),
                    trailing: Text(
                      '${widget.order.total.toStringAsFixed(2)} ${widget.order.currency ?? ''}',
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.l10n.refundHistory,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    if (widget.canWrite)
                      FilledButton.icon(
                        onPressed:
                            !active &&
                                widget.order.paymentStatus !=
                                    'RequiresReview' &&
                                data.charges.isNotEmpty
                            ? () => _create(data.charges)
                            : null,
                        icon: const Icon(Icons.add),
                        label: Text(context.l10n.refundRequestAction),
                      ),
                  ],
                ),
                if (active)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(context.l10n.refundActiveRequestBlocksNew),
                  ),
                if (widget.order.paymentStatus == 'RequiresReview')
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(context.l10n.refundNoCapacity),
                  ),
                if (data.refunds.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(context.l10n.refundNoHistory),
                  ),
                for (final refund in data.refunds) _refundCard(refund),
                for (final external in data.external)
                  Card(
                    color: Theme.of(context).colorScheme.errorContainer,
                    child: ListTile(
                      title: Text(context.l10n.refundExternal),
                      subtitle: Text(
                        '${(external.amountMinor / 100).toStringAsFixed(2)} ${external.currency} · ${external.providerStatus} · ${external.reconciliationStatus}\n${external.reference}',
                      ),
                      isThreeLine: true,
                    ),
                  ),
                const SizedBox(height: 16),
                Text(
                  context.l10n.refundCharge,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final charge in data.charges)
                  Card(
                    child: ListTile(
                      title: Text(
                        '${(charge.amountMinor / 100).toStringAsFixed(2)} ${charge.currencyCode}',
                      ),
                      subtitle: Text(charge.transactionId),
                      trailing: IconButton(
                        tooltip: context.l10n.refundCapacity,
                        onPressed: () => _showCapacity(charge),
                        icon: const Icon(Icons.info_outline),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
  );

  Widget _refundCard(RefundRecord refund) => Card(
    child: ExpansionTile(
      title: Text(_statusLabel(context, refund.status)),
      subtitle: Text(
        '${(refund.amountMinor / 100).toStringAsFixed(2)} ${refund.currency} · ${refund.reasonCategory}',
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('${context.l10n.refundReason}: ${refund.reasonDetail}'),
              if (refund.providerRefundReference != null)
                SelectableText(
                  'Stripe Refund: ${refund.providerRefundReference}',
                ),
              if (refund.createdAtUtc != null)
                Text(
                  '${context.l10n.refundCreated}: ${refund.createdAtUtc!.toLocal()}',
                ),
              if (refund.updatedAtUtc != null)
                Text(
                  '${context.l10n.refundUpdated}: ${refund.updatedAtUtc!.toLocal()}',
                ),
              if (refund.diagnosticCode != null)
                Text(
                  '${context.l10n.refundDiagnostic}: ${refund.diagnosticCode}',
                ),
              const SizedBox(height: 8),
              Text(
                context.l10n.refundTimeline,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              for (final event in refund.transitions)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '${_statusLabel(context, event.from)} → ${_statusLabel(context, event.to)}',
                  ),
                  subtitle: Text(
                    '${event.createdAtUtc.toLocal()} · ${event.reasonCode}',
                  ),
                ),
              Wrap(
                spacing: 8,
                children: [
                  if (widget.canWrite &&
                      const [
                        'Unknown',
                        'Pending',
                        'Dispatching',
                      ].contains(refund.status))
                    OutlinedButton(
                      onPressed: () => _run(
                        () => widget.repository!.reconcile(
                          widget.order.id,
                          refund.id,
                        ),
                      ),
                      child: Text(context.l10n.refundReconcile),
                    ),
                  if (widget.canWrite && refund.status == 'Reserved')
                    FilledButton(
                      onPressed: () => _confirmAction(
                        context.l10n.refundApproveDispatch,
                        context.l10n.refundSecondApproval,
                        () => _run(
                          () => widget.repository!.approveAndDispatch(
                            widget.order.id,
                            refund.id,
                          ),
                        ),
                      ),
                      child: Text(context.l10n.refundApproveDispatch),
                    ),
                  if (widget.canWrite && refund.status == 'NeedsReview')
                    OutlinedButton(
                      onPressed: () => _resolve(refund),
                      child: Text(context.l10n.refundResolveReview),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Future<void> _showCapacity(RefundCharge charge) async {
    try {
      final capacity = await widget.repository!.getCapacity(
        widget.order.id,
        charge.transactionId,
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(c.l10n.refundCapacity),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${c.l10n.refundCaptured}: ${(capacity.capturedAmountMinor / 100).toStringAsFixed(2)} ${charge.currencyCode}',
              ),
              Text(
                '${c.l10n.refundAvailable}: ${(capacity.availableRefundMinor / 100).toStringAsFixed(2)} ${charge.currencyCode}',
              ),
              if (capacity.diagnosticCode != null)
                Text('${c.l10n.refundDiagnostic}: ${capacity.diagnosticCode}'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: Text(c.l10n.refundCancel),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) _showError(e);
    }
  }

  Future<void> _create(List<RefundCharge> charges) async {
    late final List<RefundCapacity> capacities;
    try {
      capacities = await Future.wait(
        charges.map(
          (charge) => widget.repository!.getCapacity(
            widget.order.id,
            charge.transactionId,
          ),
        ),
      );
    } catch (error) {
      if (mounted) _showError(error);
      return;
    }
    if (!mounted) return;
    RefundCharge selected = charges.first;
    final amount = TextEditingController(), detail = TextEditingController();
    String category = 'CustomerCancellation';
    RefundCapacity selectedCapacity = capacities.first;
    final result =
        await showDialog<
          ({RefundCharge charge, int minor, String category, String detail})
        >(
          context: context,
          builder: (c) => StatefulBuilder(
            builder: (c, set) => AlertDialog(
              title: Text(c.l10n.refundConfirm),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<RefundCharge>(
                      isExpanded: true,
                      initialValue: selected,
                      decoration: InputDecoration(
                        labelText: c.l10n.refundCharge,
                      ),
                      items: charges
                          .asMap()
                          .entries
                          .map(
                            (entry) => DropdownMenuItem(
                              value: entry.value,
                              child: Text(
                                '${(entry.value.amountMinor / 100).toStringAsFixed(2)} ${entry.value.currencyCode}',
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (x) {
                        if (x != null) {
                          final i = charges.indexOf(x);
                          set(() {
                            selected = x;
                            selectedCapacity = capacities[i];
                          });
                        }
                      },
                    ),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        '${c.l10n.refundCaptured}: ${(selectedCapacity.capturedAmountMinor / 100).toStringAsFixed(2)} ${selected.currencyCode}\n${c.l10n.refundAvailable}: ${(selectedCapacity.availableRefundMinor / 100).toStringAsFixed(2)} ${selected.currencyCode}',
                      ),
                    ),
                    if (selectedCapacity.requiresReview ||
                        !selectedCapacity.canRefund)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          c.l10n.refundNoCapacity,
                          style: TextStyle(
                            color: Theme.of(c).colorScheme.error,
                          ),
                        ),
                      ),
                    TextField(
                      controller: amount,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: c.l10n.refundAmount,
                      ),
                    ),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: category,
                      decoration: InputDecoration(
                        labelText: c.l10n.refundReasonCategory,
                      ),
                      items:
                          [
                                (
                                  'CustomerCancellation',
                                  c.l10n.refundReasonCustomerCancellation,
                                ),
                                (
                                  'DamagedOrDefective',
                                  c.l10n.refundReasonDamaged,
                                ),
                                (
                                  'WrongItemDelivered',
                                  c.l10n.refundReasonWrongItem,
                                ),
                                (
                                  'FulfillmentShortage',
                                  c.l10n.refundReasonShortage,
                                ),
                                (
                                  'OverchargeOrDuplicate',
                                  c.l10n.refundReasonOvercharge,
                                ),
                                (
                                  'GoodwillAdjustment',
                                  c.l10n.refundReasonGoodwill,
                                ),
                              ]
                              .map(
                                (x) => DropdownMenuItem(
                                  value: x.$1,
                                  child: Text(x.$2),
                                ),
                              )
                              .toList(),
                      onChanged: (x) {
                        if (x != null) set(() => category = x);
                      },
                    ),
                    TextField(
                      controller: detail,
                      minLines: 2,
                      maxLines: 4,
                      decoration: InputDecoration(
                        labelText: c.l10n.refundReasonDetail,
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(c),
                  child: Text(c.l10n.refundCancel),
                ),
                FilledButton(
                  onPressed: () {
                    final minor = _parseMinorAmount(amount.text);
                    if (minor == null ||
                        minor <= 0 ||
                        minor > selectedCapacity.availableRefundMinor ||
                        !selectedCapacity.canRefund ||
                        selectedCapacity.requiresReview ||
                        detail.text.trim().length < 10) {
                      return;
                    }
                    Navigator.pop(c, (
                      charge: selected,
                      minor: minor,
                      category: category,
                      detail: detail.text.trim(),
                    ));
                  },
                  child: Text(c.l10n.refundSubmit),
                ),
              ],
            ),
          ),
        );
    amount.dispose();
    detail.dispose();
    if (result == null || !mounted) return;
    final confirmed = await _confirmAction(
      context.l10n.refundConfirm,
      context.l10n.refundSecondApproval,
      () async {
        final entropy =
            '${widget.order.id}:${result.charge.transactionId}:${DateTime.now().microsecondsSinceEpoch}:${Random.secure().nextInt(1 << 32)}';
        await _run(
          () => widget.repository!.create(
            orderId: widget.order.id,
            chargeId: result.charge.transactionId,
            amountMinor: result.minor,
            reasonCategory: result.category,
            reasonDetail: result.detail,
            idempotencyKey: RefundsRepository.newIdempotencyKey(entropy),
          ),
        );
      },
    );
    if (confirmed) _refresh();
  }

  Future<void> _resolve(RefundRecord refund) async {
    final note = TextEditingController();
    String action = 'VerifyProviderOutcome';
    final result = await showDialog<({String action, String note})>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(c.l10n.refundResolveReview),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: action,
                items: [
                  DropdownMenuItem(
                    value: 'VerifyProviderOutcome',
                    child: Text(c.l10n.refundReconcile),
                  ),
                  DropdownMenuItem(
                    value: 'ConfirmExternalAbsence',
                    child: Text(c.l10n.refundConfirmAbsence),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) set(() => action = v);
                },
              ),
              TextField(
                controller: note,
                minLines: 2,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: c.l10n.refundReasonDetail,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: Text(c.l10n.refundCancel),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(c, (action: action, note: note.text.trim())),
              child: Text(c.l10n.refundSubmit),
            ),
          ],
        ),
      ),
    );
    note.dispose();
    if (result == null || result.note.length < 10 || !mounted) return;
    await _confirmAction(
      context.l10n.refundResolveReview,
      result.note,
      () => _run(
        () => widget.repository!.resolveReview(
          widget.order.id,
          refund.id,
          result.action,
          result.note,
        ),
      ),
    );
  }

  Future<bool> _confirmAction(
    String title,
    String message,
    Future<void> Function() action,
  ) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(c.l10n.refundCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(c.l10n.refundConfirm),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return false;
    await action();
    return true;
  }

  Future<void> _run(Future<RefundRecord> Function() action) async {
    try {
      await action();
      if (mounted) {
        _refresh();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.refundActionCompleted)),
        );
      }
    } catch (e) {
      if (mounted) _showError(e);
    }
  }

  void _showError(Object error) {
    final status = error is ApiHttpException ? error.statusCode : 0;
    final msg = status == 409
        ? context.l10n.refundApprovalConflict
        : status == 403
        ? context.l10n.refundForbidden
        : context.l10n.refundLoadError;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}
