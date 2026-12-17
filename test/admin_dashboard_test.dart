import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/core/network/api_client.dart';
import 'package:hardware_app/data/repositories/admin_dashboard_repository.dart';
import 'package:hardware_app/data/repositories/auth_repository.dart';
import 'package:hardware_app/data/repositories/refunds_repository.dart';
import 'package:hardware_app/l10n/generated/app_localizations.dart';
import 'package:hardware_app/navigation/app_routes.dart';
import 'package:hardware_app/screens/account/account_screen.dart';
import 'package:hardware_app/screens/admin/admin_dashboard_screen.dart';
import 'package:hardware_app/screens/admin/admin_order_detail_screen.dart';
import 'package:hardware_app/screens/auth/auth_screens.dart';
import 'package:hardware_app/state/app_store.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

class _InMemorySessionStorage implements SessionStorage {
  String? _value;
  @override
  Future<void> delete() async => _value = null;
  @override
  Future<String?> read() async => _value;
  @override
  Future<void> write(String value) async => _value = value;
}

String _jwtWithExp(DateTime expiryUtc, String email) {
  String b64(Map<String, Object?> data) =>
      base64Url.encode(utf8.encode(jsonEncode(data))).replaceAll('=', '');
  return '${b64({'alg': 'HS256', 'typ': 'JWT'})}.${b64({'exp': expiryUtc.millisecondsSinceEpoch ~/ 1000, 'email': email})}.sig';
}

ApiClient _dashboardMockApi({
  bool canAccessDashboard = true,
  bool canWrite = false,
  List<Uri>? recordedUris,
}) {
  final expiry = DateTime.now().toUtc().add(const Duration(hours: 2));
  return ApiClient(
    baseUri: Uri.parse('https://gearix.invalid'),
    client: MockClient((req) async {
      recordedUris?.add(req.url);
      final path = req.url.path;
      if (path == '/api/Auth/Login') {
        return http.Response(
          jsonEncode({
            'token': _jwtWithExp(expiry, 'gearix.audit.admin@example.test'),
            'expiration': expiry.toIso8601String(),
          }),
          200,
        );
      }
      if (path == '/api/Auth/Me') {
        return http.Response(
          jsonEncode({
            'userId': 'audit-1',
            'email': 'gearix.audit.admin@example.test',
            'displayName': 'Gearix Audit Administrator',
            'roles': canAccessDashboard ? ['FinancialAudit'] : <String>[],
            'canAccessAdminDashboard': canAccessDashboard,
            'canWriteRefunds': canWrite,
            'canManageCatalog': false,
          }),
          200,
        );
      }
      if (path == '/api/admin/dashboard/overview') {
        return http.Response(
          jsonEncode({
            'totalOrders': 14,
            'paidOrders': 9,
            'unpaidOrders': 3,
            'partiallyRefundedOrders': 1,
            'refundedOrders': 0,
            'requiresReviewOrders': 1,
            'pendingRefundRequests': 0,
            'unknownRefundRequests': 0,
            'refundRequestsRequiringReview': 0,
            'externalRefundsRequiringReview': 1,
            'refundsEnabled': false,
            'generatedAtUtc': '2026-12-15T12:00:00Z',
          }),
          200,
        );
      }
      if (path == '/api/admin/orders') {
        return http.Response(
          jsonEncode({
            'page': 1,
            'pageSize': 20,
            'totalCount': 1,
            'canWrite': canWrite,
            'items': [
              {
                'orderId': 1342,
                'createdAtUtc': '2026-12-15T00:00:00Z',
                'fulfillmentStatus': 'Confirmed',
                'paymentStatus': 'Paid',
                'currency': 'EGP',
                'total': 3450,
                'refundStatus': null,
                'customerName': 'Nour Customer',
                'customerEmail': 'nour@example.test',
                'paymentProvider': 'Stripe',
              },
            ],
          }),
          200,
        );
      }
      if (path == '/api/admin/orders/1342') {
        return http.Response(
          jsonEncode({
            'orderId': 1342,
            'createdAtUtc': '2026-12-15T00:00:00Z',
            'fulfillmentStatus': 'Confirmed',
            'paymentStatus': 'RequiresReview',
            'currency': 'EGP',
            'subtotal': 3450,
            'discount': 0,
            'shipping': 0,
            'tax': 0,
            'total': 3450,
            'promotionCode': null,
            'customerUserId': 'cust-1',
            'customerName': 'Nour Customer',
            'customerEmail': 'nour@example.test',
            'customerPhone': '+201000000000',
            'shippingStreet': 'Tech St',
            'shippingBuilding': 'Bldg 1',
            'shippingCity': 'Cairo',
            'shippingGovernorate': 'Cairo',
            'items': [
              {
                'id': 1,
                'productId': 10,
                'productName': 'RTX 4080 Rig',
                'quantity': 1,
                'unitPrice': 3450,
                'lineTotal': 3450,
              },
            ],
            'attempts': [
              {
                'id': 'att-1',
                'provider': 'Stripe',
                'amountMinor': 345000,
                'currencyCode': 'EGP',
                'status': 'Succeeded',
                'providerCheckoutSessionReference': 'cs_test_1',
                'providerPaymentIntentReference': 'pi_test_1',
                'safeFailureCategory': null,
                'createdAtUtc': '2026-12-15T00:00:00Z',
                'updatedAtUtc': '2026-12-15T00:01:00Z',
              },
            ],
            'transactions': [
              {
                'id': 'tx-1',
                'paymentAttemptId': 'att-1',
                'relatedTransactionId': null,
                'provider': 'Stripe',
                'providerTransactionReference': 'pi_test_1',
                'providerChargeReference': 'ch_test_1',
                'type': 'Charge',
                'status': 'Succeeded',
                'amountMinor': 345000,
                'currencyCode': 'EGP',
                'providerTransactionAtUtc': '2026-12-15T00:01:00Z',
                'providerCreatedAtUtc': '2026-12-15T00:01:00Z',
                'providerCollectedAtUtc': '2026-12-15T00:01:00Z',
                'verifiedAtUtc': '2026-12-15T00:01:00Z',
              },
            ],
            'refundRequests': [],
            'externalRefunds': [
              {
                'providerRefundReference': 're_ext_1',
                'amountMinor': 5000,
                'currencyCode': 'EGP',
                'providerStatus': 'succeeded',
                'countsAgainstCapacity': true,
                'reconciliationStatus': 'NeedsReview',
                'linkedTransactionId': null,
                'discoveredAtUtc': '2026-12-15T00:05:00Z',
                'updatedAtUtc': '2026-12-15T00:05:00Z',
              },
            ],
            'chargeCapacities': [
              {
                'originalTransactionId': 'tx-1',
                'capturedAmountMinor': 345000,
                'availableRefundMinor': 340000,
                'canRefund': false,
                'requiresReview': true,
                'diagnosticCode': 'refunds_disabled',
              },
            ],
            'refundsEnabled': false,
            'canWrite': false,
            'capacityUnavailableReason': 'refunds_disabled',
          }),
          200,
        );
      }
      if (path == '/api/admin/permissions') {
        return http.Response(
          jsonEncode({
            'currentActor': {
              'userId': 'audit-1',
              'email': 'gearix.audit.admin@example.test',
              'displayName': 'Gearix Audit Administrator',
              'emailConfirmed': true,
              'isLockedOut': false,
              'roles': ['FinancialAudit'],
              'effectivePermissions': [
                'FinancialRefundRead',
                'AdminDashboardRead',
              ],
              'canReadDashboard': true,
              'canWriteRefunds': false,
            },
            'refundsEnabled': false,
            'isReadOnlyView': true,
            'users': [
              {
                'userId': 'audit-1',
                'email': 'gearix.audit.admin@example.test',
                'displayName': 'Gearix Audit Administrator',
                'emailConfirmed': true,
                'isLockedOut': false,
                'roles': ['FinancialAudit'],
                'effectivePermissions': [
                  'FinancialRefundRead',
                  'AdminDashboardRead',
                ],
                'canReadDashboard': true,
                'canWriteRefunds': false,
              },
            ],
            'roleMatrix': [
              {
                'roleName': 'FinancialAudit',
                'accessLevel': 'Read-Only',
                'allowedOperations': ['View orders'],
                'forbiddenOperations': ['Create refund'],
              },
            ],
            'endpointPolicies': [
              {
                'method': 'GET',
                'route': '/api/admin/dashboard/overview',
                'policy': 'FinancialRefundRead',
                'description': 'Read-only KPIs',
              },
            ],
          }),
          200,
        );
      }
      if (path == '/api/admin/audit') {
        return http.Response(
          jsonEncode({
            'page': 1,
            'pageSize': 25,
            'totalCount': 1,
            'items': [
              {
                'eventKind': 'ExternalRefundDiscovery',
                'orderId': 3,
                'referenceId': 're_ext_1',
                'actorType': 'Reconciliation',
                'actorUserId': null,
                'summary': 'External refund re_ext_1 (5000 EGP)',
                'statusFrom': 'succeeded',
                'statusTo': 'NeedsReview',
                'safeDiagnosticCode': 'external_refund_needs_review',
                'triggerSource': 'Stripe',
                'timestampUtc': '2026-12-15T00:05:00Z',
              },
            ],
          }),
          200,
        );
      }
      if (path == '/api/admin/payment-plans') {
        return http.Response(
          jsonEncode([
            {
              'paymentPlanId': 'ac74e14e-323e-4000-8d2d-697f6639cd19',
              'orderId': 91,
              'mode': 'Snpl',
              'status': 'Active',
              'totalAmountMinor': 100000,
              'currency': 'EGP',
              'expiresAtUtc': '2026-12-31T00:00:00Z',
              'installments': [
                {
                  'installmentId': 'a',
                  'sequenceNumber': 1,
                  'kind': 'DownPayment',
                  'amountMinor': 50000,
                  'currency': 'EGP',
                  'dueAtUtc': '2026-12-16T00:00:00Z',
                  'graceEndsAtUtc': null,
                  'status': 'Paid',
                  'displayStatus': 'Paid',
                  'canPay': false,
                },
              ],
            },
          ]),
          200,
        );
      }
      if (path.endsWith('/notifications')) {
        return http.Response(
          jsonEncode([
            {
              'id': 'c84e14e-323e-4000-8d2d-697f6639cd19',
              'orderId': 91,
              'paymentPlanId': 'ac74e14e-323e-4000-8d2d-697f6639cd19',
              'installmentId': null,
              'notificationType': 'InstallmentDue',
              'status': 'Pending',
              'attemptCount': 0,
              'scheduledForUtc': '2026-12-16T00:00:00Z',
              'createdAtUtc': '2026-12-16T00:00:00Z',
              'sentAtUtc': null,
              'safeErrorCode': null,
              'providerMessageId': 'sg-message-reference',
              'recipientEmailMasked': 'c***@example.test',
            },
          ]),
          200,
        );
      }
      if (path.contains('/payment-notifications/') &&
          path.endsWith('/resend')) {
        return http.Response('{"code":"payment_notification_queued"}', 202);
      }
      return http.Response('{}', 404);
    }),
  );
}

void main() {
  testWidgets(
    'admin login loads identity permissions, navigates to AdminDashboard, and clears on logout/401',
    (tester) async {
      final api = _dashboardMockApi(canAccessDashboard: true);
      final store = AppStore(
        enablePersistence: false,
        authRepository: ApiAuthRepository(api, _InMemorySessionStorage()),
        refunds: RefundsRepository(api),
        adminDashboard: AdminDashboardRepository(api),
      );
      api.onUnauthorized = () => store.handleUnauthorizedSession();

      await tester.pumpWidget(
        MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          routes: {
            AppRoutes.adminDashboard: (_) => AdminDashboardScreen(store: store),
            AppRoutes.home: (_) => const Scaffold(body: Text('CustomerHome')),
          },
          home: SignInScreen(store: store),
        ),
      );

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'gearix.audit.admin@example.test');
      await tester.enterText(fields.at(1), 'StrongTestPassword!2345678');
      final signInBtn = find.text('Sign in').last;
      await tester.ensureVisible(signInBtn);
      await tester.tap(signInBtn);
      await tester.pumpAndSettle();

      expect(store.canAccessAdminDashboard, isTrue);
      expect(store.canWriteRefunds, isFalse);
      expect(find.byType(AdminDashboardScreen), findsOneWidget);
      expect(find.text('14'), findsOneWidget);
      expect(find.textContaining('Refunds:Enabled = false'), findsOneWidget);

      await store.handleUnauthorizedSession();
      await tester.pumpAndSettle();
      expect(store.isAuthenticated, isFalse);
      expect(store.canAccessAdminDashboard, isFalse);
      api.close();
    },
  );

  testWidgets(
    'dashboard orders filtering, order details, permissions matrix, and audit tab work end-to-end',
    (tester) async {
      final uris = <Uri>[];
      final api = _dashboardMockApi(recordedUris: uris);
      final store = AppStore(
        enablePersistence: false,
        authRepository: ApiAuthRepository(api, _InMemorySessionStorage()),
        refunds: RefundsRepository(api),
        adminDashboard: AdminDashboardRepository(api),
      );
      await store.login('gearix.audit.admin@example.test', 'pw');

      await tester.pumpWidget(
        MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: AdminDashboardScreen(store: store, initialTab: 1),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Order #1342'), findsOneWidget);
      expect(find.textContaining('Nour Customer'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, '1342');
      await tester.tap(find.text('Search'));
      await tester.pumpAndSettle();
      expect(
        uris.any(
          (u) =>
              u.path == '/api/admin/orders' &&
              u.queryParameters['orderId'] == '1342',
        ),
        isTrue,
      );

      // Open Order Details
      await tester.tap(find.textContaining('Order #1342'));
      await tester.pumpAndSettle();
      expect(find.byType(AdminOrderDetailScreen), findsOneWidget);
      expect(find.textContaining('RTX 4080 Rig'), findsOneWidget);
      expect(find.textContaining('pi_test_1'), findsWidgets);
      expect(find.textContaining('ch_test_1'), findsWidgets);
      expect(find.textContaining('NeedsReview'), findsOneWidget);
      expect(find.textContaining('Refunds:Enabled is false'), findsOneWidget);

      // Back to Dashboard & inspect Permissions tab
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Permissions'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Gearix Audit Administrator'), findsWidgets);
      expect(find.textContaining('FinancialAudit'), findsWidgets);
      expect(find.textContaining('strictly read-only'), findsOneWidget);

      // Inspect Audit tab
      await tester.tap(find.text('Audit & Activity'));
      await tester.pumpAndSettle();
      expect(find.textContaining('ExternalRefundDiscovery'), findsOneWidget);
      api.close();
    },
  );

  testWidgets(
    'ordinary customers cannot access AdminDashboardScreen or see admin link in AccountScreen',
    (tester) async {
      final api = _dashboardMockApi(canAccessDashboard: false, canWrite: false);
      final store = AppStore(
        enablePersistence: false,
        authRepository: ApiAuthRepository(api, _InMemorySessionStorage()),
        refunds: RefundsRepository(api),
        adminDashboard: AdminDashboardRepository(api),
      );
      await store.login('customer@example.test', 'pw');
      expect(store.canAccessAdminDashboard, isFalse);

      await tester.pumpWidget(
        MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: AccountScreen(store: store),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Admin Dashboard'), findsNothing);

      await tester.pumpWidget(
        MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: AdminDashboardScreen(store: store),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('do not have financial refund access'),
        findsOneWidget,
      );
      api.close();
    },
  );

  testWidgets(
    'authorized financial admin monitors plans and queues notification resend',
    (tester) async {
      final api = _dashboardMockApi(canAccessDashboard: true, canWrite: true);
      final store = AppStore(
        enablePersistence: false,
        authRepository: ApiAuthRepository(api, _InMemorySessionStorage()),
        refunds: RefundsRepository(api),
        adminDashboard: AdminDashboardRepository(api),
      );
      await store.login('gearix.audit.admin@example.test', 'pw');
      await tester.pumpWidget(
        MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: AdminDashboardScreen(store: store, initialTab: 4),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Order #91'), findsOneWidget);
      await tester.tap(find.textContaining('Order #91'));
      await tester.pumpAndSettle();
      expect(find.textContaining('DownPayment'), findsOneWidget);
      expect(find.text('InstallmentDue · Pending'), findsOneWidget);
      expect(find.textContaining('sg-message-reference'), findsOneWidget);
      await tester.tap(find.byTooltip('Queue resend'));
      await tester.pumpAndSettle();
      expect(find.text('Notification queued for delivery.'), findsOneWidget);
      api.close();
    },
  );

  testWidgets(
    'read-only financial audit can monitor plans but cannot cancel or resend',
    (tester) async {
      final api = _dashboardMockApi(canAccessDashboard: true, canWrite: false);
      final store = AppStore(
        enablePersistence: false,
        authRepository: ApiAuthRepository(api, _InMemorySessionStorage()),
        refunds: RefundsRepository(api),
        adminDashboard: AdminDashboardRepository(api),
      );
      await store.login('gearix.audit.admin@example.test', 'pw');
      await tester.pumpWidget(
        MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: AdminDashboardScreen(store: store, initialTab: 4),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Order #91'));
      await tester.pumpAndSettle();
      expect(find.text('InstallmentDue · Pending'), findsOneWidget);
      expect(find.text('Queue resend'), findsNothing);
      expect(find.text('Cancel payment plan'), findsNothing);
      api.close();
    },
  );
}
