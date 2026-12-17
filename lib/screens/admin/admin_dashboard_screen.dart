import 'package:material_ui/material_ui.dart';

import '../../core/network/api_exception.dart';
import '../../data/repositories/admin_dashboard_repository.dart';
import '../../data/repositories/refunds_repository.dart';
import '../../l10n/l10n.dart';
import '../../navigation/app_routes.dart';
import '../../state/app_store.dart';
import 'admin_order_detail_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({
    super.key,
    required this.store,
    this.initialTab = 0,
  });

  final AppStore store;
  final int initialTab;

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  late int _tab = widget.initialTab.clamp(0, 4);
  String? _ordersPaymentPreset;
  String? _ordersRefundPreset;

  void _jumpToOrders({String? paymentStatus, String? refundStatus}) {
    setState(() {
      _ordersPaymentPreset = paymentStatus;
      _ordersRefundPreset = refundStatus;
      _tab = 1;
    });
  }

  Future<void> _signOut() async {
    final nav = Navigator.of(context);
    await widget.store.logout();
    if (!mounted) return;
    nav.pushNamedAndRemoveUntil(AppRoutes.signIn, (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        if (!widget.store.isAuthenticated) {
          return _RestrictedState(
            title: l10n.adminDashboard,
            message: l10n.adminSignInRequired,
            actionLabel: l10n.authSignIn,
            onAction: () => Navigator.pushNamedAndRemoveUntil(
              context,
              AppRoutes.signIn,
              (_) => false,
            ),
          );
        }
        if (!widget.store.canAccessAdminDashboard ||
            widget.store.adminDashboard == null ||
            widget.store.refunds == null) {
          return _RestrictedState(
            title: l10n.adminDashboard,
            message: l10n.refundForbidden,
            actionLabel: l10n.adminStorefront,
            onAction: () => Navigator.pushNamedAndRemoveUntil(
              context,
              AppRoutes.home,
              (_) => false,
            ),
          );
        }

        final isWide = MediaQuery.sizeOf(context).width >= 860;
        final pages = <Widget>[
          _OverviewTab(
            repository: widget.store.adminDashboard!,
            onOpenOrders: _jumpToOrders,
          ),
          _OrdersTab(
            key: ValueKey('orders-$_ordersPaymentPreset-$_ordersRefundPreset'),
            refundsRepository: widget.store.refunds!,
            dashboardRepository: widget.store.adminDashboard!,
            initialPaymentStatus: _ordersPaymentPreset ?? 'All',
            initialRefundStatus: _ordersRefundPreset ?? 'All',
          ),
          _PermissionsTab(repository: widget.store.adminDashboard!),
          _AuditTab(repository: widget.store.adminDashboard!),
          _PaymentPlansTab(
            repository: widget.store.adminDashboard!,
            canWrite: widget.store.canWriteRefunds,
          ),
        ];

        final destinations = [
          (Icons.dashboard_outlined, l10n.adminOverview),
          (Icons.receipt_long_outlined, l10n.adminOrdersTab),
          (Icons.admin_panel_settings_outlined, l10n.adminPermissionsTab),
          (Icons.history_edu_outlined, l10n.adminAuditTab),
          (Icons.payments_outlined, l10n.adminPaymentPlansTab),
        ];

        return Scaffold(
          appBar: AppBar(
            title: Row(
              children: [
                Flexible(
                  child: Text(
                    l10n.adminDashboard,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (isWide) ...[
                  const SizedBox(width: 10),
                  Chip(
                    label: Text(
                      widget.store.canWriteRefunds
                          ? l10n.adminWriteEnabledBadge
                          : l10n.adminReadOnlyAuditBadge,
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton.icon(
                onPressed: () => Navigator.pushNamedAndRemoveUntil(
                  context,
                  AppRoutes.home,
                  (_) => false,
                ),
                icon: const Icon(Icons.storefront_outlined),
                label: Text(l10n.adminStorefront),
              ),
              IconButton(
                tooltip: l10n.acctSignOut,
                onPressed: _signOut,
                icon: const Icon(Icons.logout_rounded),
              ),
            ],
          ),
          body: Row(
            children: [
              if (isWide)
                NavigationRail(
                  selectedIndex: _tab,
                  onDestinationSelected: (i) => setState(() => _tab = i),
                  labelType: NavigationRailLabelType.all,
                  destinations: [
                    for (final d in destinations)
                      NavigationRailDestination(
                        icon: Icon(d.$1),
                        label: Text(d.$2),
                      ),
                  ],
                ),
              Expanded(child: pages[_tab]),
            ],
          ),
          bottomNavigationBar: isWide
              ? null
              : NavigationBar(
                  selectedIndex: _tab,
                  onDestinationSelected: (i) => setState(() => _tab = i),
                  destinations: [
                    for (final d in destinations)
                      NavigationDestination(icon: Icon(d.$1), label: d.$2),
                  ],
                ),
        );
      },
    );
  }
}

class _RestrictedState extends StatelessWidget {
  const _RestrictedState({
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lock_outline, size: 44),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: onAction, child: Text(actionLabel)),
          ],
        ),
      ),
    ),
  );
}

class _OverviewTab extends StatefulWidget {
  const _OverviewTab({required this.repository, required this.onOpenOrders});
  final AdminDashboardRepository repository;
  final void Function({String? paymentStatus, String? refundStatus})
  onOpenOrders;

  @override
  State<_OverviewTab> createState() => _OverviewTabState();
}

class _OverviewTabState extends State<_OverviewTab> {
  late Future<AdminDashboardOverview> _load = widget.repository.getOverview();

  void _refresh() => setState(() => _load = widget.repository.getOverview());

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FutureBuilder<AdminDashboardOverview>(
      future: _load,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _ErrorRetry(error: snapshot.error, onRetry: _refresh);
        }
        final data = snapshot.requireData;
        final cards = [
          (
            l10n.adminTotalOrders,
            data.totalOrders,
            Icons.receipt_long,
            'All',
            'All',
          ),
          (
            l10n.adminPaidOrders,
            data.paidOrders,
            Icons.check_circle_outline,
            'Paid',
            'All',
          ),
          (
            l10n.adminUnpaidOrders,
            data.unpaidOrders,
            Icons.hourglass_empty,
            'Unpaid',
            'All',
          ),
          (
            l10n.adminPartiallyRefundedOrders,
            data.partiallyRefundedOrders,
            Icons.pie_chart_outline,
            'PartiallyRefunded',
            'All',
          ),
          (
            l10n.adminRefundedOrders,
            data.refundedOrders,
            Icons.currency_exchange,
            'Refunded',
            'All',
          ),
          (
            l10n.adminRequiresReviewOrders,
            data.requiresReviewOrders,
            Icons.warning_amber_outlined,
            'RequiresReview',
            'All',
          ),
          (
            l10n.adminPendingRefundRequests,
            data.pendingRefundRequests,
            Icons.pending_actions_outlined,
            'All',
            'Pending',
          ),
          (
            l10n.adminUnknownRefundRequests,
            data.unknownRefundRequests,
            Icons.help_outline,
            'All',
            'Unknown',
          ),
          (
            l10n.adminExternalNeedsReview,
            data.externalRefundsRequiringReview,
            Icons.report_problem_outlined,
            'All',
            'NeedsReview',
          ),
        ];

        return RefreshIndicator(
          onRefresh: () async => _refresh(),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (!data.refundsEnabled)
                Card(
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        const Icon(Icons.shield_outlined),
                        const SizedBox(width: 12),
                        Expanded(child: Text(l10n.adminRefundsDisabledBanner)),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final card in cards)
                    SizedBox(
                      width: 240,
                      child: Card(
                        child: InkWell(
                          onTap: () => widget.onOpenOrders(
                            paymentStatus: card.$4,
                            refundStatus: card.$5,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(card.$3),
                                const SizedBox(height: 10),
                                Text(
                                  '${card.$2}',
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineMedium,
                                ),
                                const SizedBox(height: 4),
                                Text(card.$1),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _OrdersTab extends StatefulWidget {
  const _OrdersTab({
    super.key,
    required this.refundsRepository,
    required this.dashboardRepository,
    required this.initialPaymentStatus,
    required this.initialRefundStatus,
  });

  final RefundsRepository refundsRepository;
  final AdminDashboardRepository dashboardRepository;
  final String initialPaymentStatus;
  final String initialRefundStatus;

  @override
  State<_OrdersTab> createState() => _OrdersTabState();
}

class _OrdersTabState extends State<_OrdersTab> {
  final _orderIdController = TextEditingController();
  final _customerController = TextEditingController();
  late String _payment = widget.initialPaymentStatus;
  late String _refund = widget.initialRefundStatus;
  String _fulfillment = 'All';
  String _provider = 'All';
  DateTime? _dateFrom;
  DateTime? _dateTo;
  int _page = 1;
  late Future<AdminRefundOrdersPage> _load = _fetch();

  @override
  void dispose() {
    _orderIdController.dispose();
    _customerController.dispose();
    super.dispose();
  }

  Future<AdminRefundOrdersPage> _fetch() {
    final parsedId = int.tryParse(_orderIdController.text.trim());
    return widget.refundsRepository.getOrders(
      page: _page,
      pageSize: 20,
      paymentStatus: _payment,
      refundStatus: _refund,
      orderId: parsedId != null && parsedId > 0 ? parsedId : null,
      customer: _customerController.text.trim(),
      fulfillmentStatus: _fulfillment,
      paymentProvider: _provider,
      dateFromUtc: _dateFrom,
      dateToUtc: _dateTo,
    );
  }

  void _apply() => setState(() {
    _page = 1;
    _load = _fetch();
  });

  void _clear() {
    _orderIdController.clear();
    _customerController.clear();
    setState(() {
      _payment = 'All';
      _refund = 'All';
      _fulfillment = 'All';
      _provider = 'All';
      _dateFrom = null;
      _dateTo = null;
      _page = 1;
      _load = _fetch();
    });
  }

  Future<void> _pickDate(bool isStart) async {
    final initial = (isStart ? _dateFrom : _dateTo) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        _dateFrom = DateTime.utc(picked.year, picked.month, picked.day);
      } else {
        _dateTo = DateTime.utc(
          picked.year,
          picked.month,
          picked.day,
          23,
          59,
          59,
        );
      }
      _page = 1;
      _load = _fetch();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 130,
                child: TextField(
                  controller: _orderIdController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: l10n.adminOrderIdFilter,
                    isDense: true,
                  ),
                  onSubmitted: (_) => _apply(),
                ),
              ),
              SizedBox(
                width: 220,
                child: TextField(
                  controller: _customerController,
                  decoration: InputDecoration(
                    labelText: l10n.adminCustomerFilter,
                    isDense: true,
                  ),
                  onSubmitted: (_) => _apply(),
                ),
              ),
              SizedBox(
                width: 180,
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _payment,
                  decoration: InputDecoration(
                    labelText: l10n.refundPaymentFilter,
                    isDense: true,
                  ),
                  items:
                      const [
                            'All',
                            'Unpaid',
                            'PartiallyPaid',
                            'Paid',
                            'PartiallyRefunded',
                            'Refunded',
                            'RequiresReview',
                          ]
                          .map(
                            (v) => DropdownMenuItem(value: v, child: Text(v)),
                          )
                          .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      _payment = v;
                      _apply();
                    }
                  },
                ),
              ),
              SizedBox(
                width: 180,
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _refund,
                  decoration: InputDecoration(
                    labelText: l10n.refundStateFilter,
                    isDense: true,
                  ),
                  items:
                      const [
                            'All',
                            'Pending',
                            'Reserved',
                            'Dispatching',
                            'Unknown',
                            'Succeeded',
                            'Failed',
                            'Canceled',
                            'NeedsReview',
                          ]
                          .map(
                            (v) => DropdownMenuItem(value: v, child: Text(v)),
                          )
                          .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      _refund = v;
                      _apply();
                    }
                  },
                ),
              ),
              SizedBox(
                width: 170,
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _fulfillment,
                  decoration: InputDecoration(
                    labelText: l10n.adminFulfillmentFilter,
                    isDense: true,
                  ),
                  items:
                      const [
                            'All',
                            'PendingPayment',
                            'Confirmed',
                            'Processing',
                            'Shipped',
                            'Delivered',
                            'Cancelled',
                            'Expired',
                          ]
                          .map(
                            (v) => DropdownMenuItem(value: v, child: Text(v)),
                          )
                          .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      _fulfillment = v;
                      _apply();
                    }
                  },
                ),
              ),
              SizedBox(
                width: 150,
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _provider,
                  decoration: InputDecoration(
                    labelText: l10n.adminProviderFilter,
                    isDense: true,
                  ),
                  items: const ['All', 'Stripe', 'Mock']
                      .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      _provider = v;
                      _apply();
                    }
                  },
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => _pickDate(true),
                icon: const Icon(Icons.date_range, size: 16),
                label: Text(
                  _dateFrom == null
                      ? l10n.adminDateFrom
                      : '${_dateFrom!.year}-${_dateFrom!.month}-${_dateFrom!.day}',
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => _pickDate(false),
                icon: const Icon(Icons.date_range, size: 16),
                label: Text(
                  _dateTo == null
                      ? l10n.adminDateTo
                      : '${_dateTo!.year}-${_dateTo!.month}-${_dateTo!.day}',
                ),
              ),
              FilledButton.icon(
                onPressed: _apply,
                icon: const Icon(Icons.search, size: 16),
                label: Text(l10n.adminApplyFilters),
              ),
              TextButton(
                onPressed: _clear,
                child: Text(l10n.adminClearFilters),
              ),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder<AdminRefundOrdersPage>(
            future: _load,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return _ErrorRetry(error: snapshot.error, onRetry: _apply);
              }
              final data = snapshot.requireData;
              if (data.items.isEmpty) {
                return Center(child: Text(l10n.refundNoOrders));
              }
              return Column(
                children: [
                  Expanded(
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      itemCount: data.items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, i) {
                        final o = data.items[i];
                        return Card(
                          child: ListTile(
                            leading: CircleAvatar(child: Text('#${o.id}')),
                            title: Text(
                              'Order #${o.id} · ${o.customerName ?? o.customerEmail ?? '—'}',
                            ),
                            subtitle: Text(
                              '${o.paymentStatus ?? '—'} · ${o.fulfillmentStatus} · '
                              'Refund: ${o.refundStatus ?? l10n.refundNoActivity}'
                              '${o.paymentProvider != null ? ' · ${o.paymentProvider}' : ''}\n'
                              '${o.createdAtUtc.toLocal()}',
                            ),
                            isThreeLine: true,
                            trailing: Text(
                              '${o.total.toStringAsFixed(2)} ${o.currency ?? ''}',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => AdminOrderDetailScreen(
                                  orderId: o.id,
                                  dashboardRepository:
                                      widget.dashboardRepository,
                                  refundsRepository: widget.refundsRepository,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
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
                          '${data.page} / ${(data.totalCount / data.pageSize).ceil().clamp(1, 9999)} (${data.totalCount})',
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
        ),
      ],
    );
  }
}

class _PaymentPlansTab extends StatefulWidget {
  const _PaymentPlansTab({required this.repository, required this.canWrite});
  final AdminDashboardRepository repository;
  final bool canWrite;
  @override
  State<_PaymentPlansTab> createState() => _PaymentPlansTabState();
}

class _PaymentPlansTabState extends State<_PaymentPlansTab> {
  late Future<List<AdminPaymentPlan>> _load = widget.repository
      .getPaymentPlans();
  final Set<String> _expanded = {};
  final Map<String, Future<List<AdminPaymentNotification>>> _notifications = {};
  void _refresh() =>
      setState(() => _load = widget.repository.getPaymentPlans());

  Future<void> _cancel(AdminPaymentPlan plan) async {
    final controller = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.adminCancelPlan),
        content: TextField(
          controller: controller,
          minLines: 2,
          maxLines: 4,
          decoration: InputDecoration(
            labelText: context.l10n.adminCancelReason,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.refundCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: Text(context.l10n.adminCancelPlan),
          ),
        ],
      ),
    );
    controller.dispose();
    if (reason == null || reason.length < 10) {
      return;
    }
    try {
      await widget.repository.cancelPaymentPlan(plan.orderId, reason);
      if (!mounted) {
        return;
      }
      _refresh();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$error')));
      }
    }
  }

  Future<void> _resend(AdminPaymentNotification notice) async {
    try {
      await widget.repository.resendPaymentNotification(notice.id);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.adminNotificationQueued)),
      );
      _notifications.clear();
      setState(() {});
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$error')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FutureBuilder<List<AdminPaymentPlan>>(
      future: _load,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _ErrorRetry(error: snapshot.error, onRetry: _refresh);
        }
        final plans = snapshot.data ?? const <AdminPaymentPlan>[];
        if (plans.isEmpty) return Center(child: Text(l10n.adminNoPaymentPlans));
        return RefreshIndicator(
          onRefresh: () async => _refresh(),
          child: ListView(
            padding: const EdgeInsets.all(14),
            children: [
              for (final plan in plans)
                Card(
                  child: ExpansionTile(
                    key: PageStorageKey(plan.id),
                    title: Text(
                      'Order #${plan.orderId} · ${plan.mode} · ${plan.status}',
                    ),
                    subtitle: Text(
                      '${(plan.totalAmountMinor / 100).toStringAsFixed(2)} ${plan.currency} · ${plan.installments.length} ${l10n.adminInstallments} · ${plan.expiresAtUtc.toLocal()}',
                    ),
                    onExpansionChanged: (open) => setState(() {
                      if (open) {
                        _expanded.add(plan.id);
                        _notifications.putIfAbsent(
                          plan.id,
                          () => widget.repository.getPaymentNotifications(
                            plan.id,
                          ),
                        );
                      } else {
                        _expanded.remove(plan.id);
                      }
                    }),
                    children: [
                      for (final installment in plan.installments)
                        ListTile(
                          dense: true,
                          title: Text(
                            '#${installment.sequence} ${installment.kind} · ${installment.displayStatus}',
                          ),
                          subtitle: Text(
                            '${(installment.amountMinor / 100).toStringAsFixed(2)} ${installment.currency} · ${installment.dueAtUtc.toLocal()} · ${installment.status}',
                          ),
                        ),
                      if (_expanded.contains(plan.id))
                        _NotificationHistory(
                          future:
                              _notifications[plan.id] ??
                              Future.value(const <AdminPaymentNotification>[]),
                          canWrite: widget.canWrite,
                          onResend: _resend,
                        ),
                      if (widget.canWrite && plan.status == 'Active')
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: () => _cancel(plan),
                            icon: const Icon(Icons.cancel_outlined),
                            label: Text(l10n.adminCancelPlan),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _NotificationHistory extends StatelessWidget {
  const _NotificationHistory({
    required this.future,
    required this.canWrite,
    required this.onResend,
  });
  final Future<List<AdminPaymentNotification>> future;
  final bool canWrite;
  final ValueChanged<AdminPaymentNotification> onResend;
  @override
  Widget build(
    BuildContext context,
  ) => FutureBuilder<List<AdminPaymentNotification>>(
    future: future,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const LinearProgressIndicator();
      }
      if (snapshot.hasError) {
        return ListTile(title: Text(context.l10n.refundLoadError));
      }
      final rows = snapshot.data ?? const <AdminPaymentNotification>[];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(context.l10n.adminNotificationHistory),
          ),
          if (rows.isEmpty)
            ListTile(title: Text(context.l10n.adminNoNotifications)),
          for (final row in rows)
            ListTile(
              dense: true,
              title: Text('${row.type} · ${row.status}'),
              subtitle: Text(
                '${row.maskedEmail} · ${context.l10n.adminNotificationAttempts}: ${row.attemptCount} · ${row.sentAtUtc?.toLocal() ?? row.scheduledAtUtc.toLocal()}${row.providerMessageId == null ? '' : ' · ${row.providerMessageId}'}${row.safeErrorCode == null ? '' : ' · ${row.safeErrorCode}'}',
              ),
              trailing:
                  canWrite && row.status != 'Sent' && row.status != 'Canceled'
                  ? IconButton(
                      tooltip: context.l10n.adminResendNotification,
                      onPressed: () => onResend(row),
                      icon: const Icon(Icons.replay),
                    )
                  : null,
            ),
        ],
      );
    },
  );
}

class _PermissionsTab extends StatefulWidget {
  const _PermissionsTab({required this.repository});
  final AdminDashboardRepository repository;

  @override
  State<_PermissionsTab> createState() => _PermissionsTabState();
}

class _PermissionsTabState extends State<_PermissionsTab> {
  late Future<AdminPermissions> _load = widget.repository.getPermissions();

  void _refresh() => setState(() => _load = widget.repository.getPermissions());

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return FutureBuilder<AdminPermissions>(
      future: _load,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _ErrorRetry(error: snapshot.error, onRetry: _refresh);
        }
        final data = snapshot.requireData;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              color: theme.colorScheme.secondaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    const Icon(Icons.verified_user_outlined),
                    const SizedBox(width: 12),
                    Expanded(child: Text(l10n.adminPermissionsReadOnlyNotice)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.badge_outlined),
                title: Text(
                  '${l10n.adminCurrentActor}: ${data.currentActor.displayName}',
                ),
                subtitle: Text(
                  '${data.currentActor.email} · Roles: ${data.currentActor.roles.join(', ')}\n'
                  '${data.currentActor.canWriteRefunds ? l10n.adminWriteEnabledBadge : l10n.adminReadOnlyAuditBadge}',
                ),
                isThreeLine: true,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              l10n.adminRegisteredAdmins,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            for (final user in data.users)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text('${user.displayName} (${user.email})'),
                  subtitle: Text(
                    'Roles: ${user.roles.join(', ')}\n'
                    '${user.isLockedOut ? l10n.adminLockedOut : l10n.adminActive} · '
                    '${user.effectivePermissions.join(' · ')}',
                  ),
                  isThreeLine: true,
                  trailing: Chip(
                    label: Text(
                      user.canWriteRefunds
                          ? l10n.adminWriteEnabledBadge
                          : l10n.adminReadOnlyAuditBadge,
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 16),
            Text(l10n.adminRoleMatrix, style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final role in data.roleMatrix)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${role.roleName} — ${role.accessLevel}',
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${l10n.adminAllowed}: ${role.allowedOperations.join(' · ')}',
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${l10n.adminForbidden}: ${role.forbiddenOperations.join(' · ')}',
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 16),
            Text(
              l10n.adminEndpointPolicies,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            for (final ep in data.endpointPolicies)
              Card(
                margin: const EdgeInsets.only(bottom: 6),
                child: ListTile(
                  dense: true,
                  title: Text('${ep.method} ${ep.route}'),
                  subtitle: Text(ep.description),
                  trailing: Chip(label: Text(ep.policy)),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _AuditTab extends StatefulWidget {
  const _AuditTab({required this.repository});
  final AdminDashboardRepository repository;

  @override
  State<_AuditTab> createState() => _AuditTabState();
}

class _AuditTabState extends State<_AuditTab> {
  int _page = 1;
  late Future<AdminAuditPage> _load = widget.repository.getAuditEvents(
    page: _page,
  );

  void _refresh() => setState(() {
    _load = widget.repository.getAuditEvents(page: _page);
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FutureBuilder<AdminAuditPage>(
      future: _load,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _ErrorRetry(error: snapshot.error, onRetry: _refresh);
        }
        final data = snapshot.requireData;
        if (data.items.isEmpty) {
          return Center(child: Text(l10n.adminAuditEmpty));
        }
        return Column(
          children: [
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: data.items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  final ev = data.items[i];
                  return Card(
                    child: ListTile(
                      leading: const Icon(Icons.fact_check_outlined),
                      title: Text(
                        '${ev.eventKind}${ev.orderId != null ? ' · Order #${ev.orderId}' : ''} · ${ev.summary}',
                      ),
                      subtitle: Text(
                        '${ev.statusFrom ?? '—'} → ${ev.statusTo ?? '—'} · '
                        '${ev.actorType}${ev.actorUserId != null ? ' (${ev.actorUserId})' : ''} · '
                        '${ev.triggerSource}'
                        '${ev.safeDiagnosticCode != null ? ' · ${ev.safeDiagnosticCode}' : ''}\n'
                        '${ev.timestampUtc.toLocal()}',
                      ),
                      isThreeLine: true,
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    onPressed: _page > 1
                        ? () => setState(() {
                            _page--;
                            _refresh();
                          })
                        : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Text(
                    '${data.page} / ${(data.totalCount / data.pageSize).ceil().clamp(1, 9999)} (${data.totalCount})',
                  ),
                  IconButton(
                    onPressed: data.page * data.pageSize < data.totalCount
                        ? () => setState(() {
                            _page++;
                            _refresh();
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
    );
  }
}

class _ErrorRetry extends StatelessWidget {
  const _ErrorRetry({required this.error, required this.onRetry});
  final Object? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final err = error;
    final status = err is ApiHttpException ? err.statusCode : 0;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              status == 403
                  ? context.l10n.refundForbidden
                  : context.l10n.refundLoadError,
              textAlign: TextAlign.center,
            ),
            if (status != 403)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: FilledButton(
                  onPressed: onRetry,
                  child: Text(context.l10n.coreRetry),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
