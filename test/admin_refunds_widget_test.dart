import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/core/network/api_client.dart';
import 'package:hardware_app/data/repositories/refunds_repository.dart';
import 'package:hardware_app/l10n/generated/app_localizations.dart';
import 'package:hardware_app/screens/orders/admin_refund_orders_screen.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

http.Response _orders() => http.Response(
  jsonEncode({
    'page': 1,
    'pageSize': 25,
    'totalCount': 1,
    'canWrite': true,
    'items': [
      {
        'orderId': 1342,
        'createdAtUtc': '2026-12-15T00:00:00Z',
        'fulfillmentStatus': 'Delivered',
        'paymentStatus': 'Paid',
        'currency': 'EGP',
        'total': 3450,
        'refundStatus': 'NeedsReview',
      },
    ],
  }),
  200,
  headers: {'content-type': 'application/json'},
);

Widget _app(RefundsRepository repository, Locale locale) => MaterialApp(
  locale: locale,
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  home: AdminRefundOrdersScreen(repository: repository),
);

void main() {
  testWidgets(
    'admin list keeps fulfillment and refund state distinct in English',
    (tester) async {
      final api = ApiClient(
        baseUri: Uri.parse('https://gearix.invalid'),
        client: MockClient((_) async => _orders()),
      );
      await tester.pumpWidget(_app(RefundsRepository(api), const Locale('en')));
      await tester.pumpAndSettle();
      expect(find.text('#1342'), findsOneWidget);
      expect(find.textContaining('Delivered'), findsOneWidget);
      expect(find.textContaining('Paid'), findsOneWidget);
      expect(find.textContaining('Needs financial review'), findsOneWidget);
      api.close();
    },
  );

  testWidgets('admin refund screen localizes to Arabic', (tester) async {
    final api = ApiClient(
      baseUri: Uri.parse('https://gearix.invalid'),
      client: MockClient((_) async => _orders()),
    );
    await tester.pumpWidget(_app(RefundsRepository(api), const Locale('ar')));
    await tester.pumpAndSettle();
    expect(find.text('إدارة الاستردادات'), findsOneWidget);
    expect(find.textContaining('يحتاج مراجعة مالية'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('إدارة الاستردادات'))),
      TextDirection.rtl,
    );
    api.close();
  });

  testWidgets('financial read access fails closed on backend 403', (
    tester,
  ) async {
    final api = ApiClient(
      baseUri: Uri.parse('https://gearix.invalid'),
      client: MockClient(
        (_) async => http.Response(
          '{"code":"forbidden"}',
          403,
          headers: {'content-type': 'application/json'},
        ),
      ),
    );
    await tester.pumpWidget(_app(RefundsRepository(api), const Locale('en')));
    await tester.pumpAndSettle();
    expect(
      find.text('You do not have financial refund access.'),
      findsOneWidget,
    );
    expect(find.text('Request refund'), findsNothing);
    api.close();
  });

  testWidgets('read-only financial role cannot see refund write controls', (
    tester,
  ) async {
    final api = ApiClient(
      baseUri: Uri.parse('https://gearix.invalid'),
      client: MockClient((request) async {
        if (request.url.path == '/api/admin/orders') {
          final body = jsonDecode(_orders().body) as Map<String, dynamic>;
          body['canWrite'] = false;
          return http.Response(
            jsonEncode(body),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          '[]',
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    await tester.pumpWidget(_app(RefundsRepository(api), const Locale('en')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('#1342'));
    await tester.pumpAndSettle();
    expect(find.text('Request refund'), findsNothing);
    api.close();
  });

  testWidgets(
    'order detail displays request timeline and unlinked external refund as review-only',
    (tester) async {
      final api = ApiClient(
        baseUri: Uri.parse('https://gearix.invalid'),
        client: MockClient((request) async {
          if (request.url.path == '/api/admin/orders') {
            return _orders();
          }
          if (request.url.path.endsWith('/refund-charges')) {
            return http.Response(
              jsonEncode([
                {
                  'transactionId': 'charge-row',
                  'capturedAmountMinor': 345000,
                  'currencyCode': 'EGP',
                  'providerCollectedAtUtc': null,
                },
              ]),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.url.path.endsWith('/external-refunds')) {
            return http.Response(
              jsonEncode([
                {
                  'providerRefundReference': 're_external',
                  'amountMinor': 1000,
                  'currencyCode': 'EGP',
                  'providerStatus': 'succeeded',
                  'countsAgainstCapacity': true,
                  'reconciliationStatus': 'NeedsReview',
                  'linkedTransactionId': null,
                  'discoveredAtUtc': '2026-12-15T00:00:00Z',
                  'updatedAtUtc': '2026-12-15T00:00:00Z',
                },
              ]),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.url.path.endsWith('/refunds')) {
            return http.Response(
              jsonEncode([
                {
                  'request': {
                    'id': 'refund-1',
                    'orderId': 1342,
                    'originalTransactionId': 'charge-row',
                    'amountMinor': 2000,
                    'currencyCode': 'EGP',
                    'status': 'Unknown',
                    'requiresSecondApproval': false,
                    'dispatchDeadlineUtc': '2026-12-15T00:00:00Z',
                    'safeDiagnosticCode': 'provider_outcome_unknown',
                    'providerRefundReference': null,
                    'reasonCategory': 'CustomerCancellation',
                    'createdAtUtc': '2026-12-15T00:00:00Z',
                    'updatedAtUtc': '2026-12-15T00:00:00Z',
                  },
                  'requestedByUserId': 'finance-a',
                  'approvedByUserId': 'finance-b',
                  'reasonCategory': 'CustomerCancellation',
                  'reasonDetail': 'Customer approved cancellation request',
                  'providerRefundReference': null,
                  'resultTransactionId': null,
                  'transitions': [
                    {
                      'sequenceNumber': 1,
                      'fromStatus': 'Dispatching',
                      'toStatus': 'Unknown',
                      'actorType': 'ReconciliationWorker',
                      'actorUserId': null,
                      'triggerSource': 'ProviderPoll',
                      'safeReasonCode': 'provider_outcome_unknown',
                      'createdAtUtc': '2026-12-15T00:01:00Z',
                    },
                  ],
                },
              ]),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('', 404);
        }),
      );
      await tester.pumpWidget(_app(RefundsRepository(api), const Locale('en')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('#1342'));
      await tester.pumpAndSettle();
      expect(find.text('Unknown'), findsOneWidget);
      await tester.tap(find.text('Unknown'));
      await tester.pumpAndSettle();
      expect(find.textContaining('provider_outcome_unknown'), findsWidgets);
      expect(find.textContaining('External provider refund'), findsOneWidget);
      expect(find.textContaining('re_external'), findsOneWidget);
      api.close();
    },
  );
}
