import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/app.dart';
import 'package:hardware_app/core/network/api_client.dart';
import 'package:hardware_app/core/network/api_exception.dart';
import 'package:hardware_app/data/repositories/orders_repository.dart';
import 'package:hardware_app/models/order_summary.dart';
import 'package:hardware_app/navigation/app_routes.dart';
import 'package:hardware_app/state/app_store.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'auth_widgets_test.dart' show WidgetAuthRepository;

Map<String, dynamic> order(
  int id, {
  String status = 'Expired',
  String? payment = 'Unpaid',
}) => {
  'orderId': id,
  'createdAtUtc': '2026-04-20T12:00:00Z',
  'status': status,
  'paymentStatus': payment,
  'currency': 'EGP',
  'subtotal': 50.5,
  'discount': 1,
  'shipping': 5,
  'tax': 2,
  'total': 56.5,
  'confirmedPaidAmount': 0,
  'remainingAmount': 56.5,
  'reservationExpiresAtUtc': '2026-04-20T13:00:00Z',
  'customerName': 'Fixture',
  'customerEmail': 'fixture@example.invalid',
  'customerPhone': '000',
  'shippingStreet': 'Example Lane',
  'shippingBuilding': 'Unit 12',
  'shippingCity': 'Cairo',
  'shippingGovernorate': 'Cairo',
  'items': [
    {
      'productId': 98765,
      'productName': 'Original fan $id',
      'quantity': 2,
      'unitPrice': 25.25,
      'lineTotal': 50.5,
      'availableQuantity': null,
    },
  ],
};

http.Response page(
  List<Object> items, {
  int? total,
  int number = 1,
  int size = 20,
}) => http.Response(
  jsonEncode({
    'page': number,
    'pageSize': size,
    'totalCount': total ?? items.length,
    'items': items,
  }),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

ApiClient client(MockClientHandler handler) => ApiClient(
  baseUri: Uri.parse('https://gearix.invalid'),
  client: MockClient(handler),
)..setBearerToken('synthetic');

Future<AppStore> showOrders(
  WidgetTester tester,
  MockClientHandler handler, {
  String route = AppRoutes.orders,
}) async {
  final api = client(handler);
  final store = AppStore(
    enablePersistence: false,
    products: const [],
    authRepository: WidgetAuthRepository(),
    orders: OrdersRepository(api),
  );
  addTearDown(store.dispose);
  api.onUnauthorized = () => unawaited(store.handleUnauthorizedSession());
  await store.login('test@example.invalid', 'fixture');
  await tester.pumpWidget(GearixApp(store: store, initialRoute: route));
  return store;
}

void main() {
  testWidgets('small Arabic dark history and details preserve the snapshot', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = await showOrders(
      tester,
      (_) async => page([order(23, status: 'PendingPayment')]),
    );
    await store.setLocale(const Locale('ar'));
    store.setThemeMode(ThemeMode.dark);
    await tester.pumpAndSettle();
    final name = find.text('Original fan 23');
    expect(Directionality.of(tester.element(name)), TextDirection.rtl);
    expect(find.text('بانتظار الدفع'), findsOneWidget);
    await tester.ensureVisible(name);
    await tester.pumpAndSettle();
    await tester.tap(name);
    await tester.pumpAndSettle();
    expect(find.text('#23'), findsOneWidget);
    expect(find.text('غير مدفوع'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
  test(
    'authenticated GET reads every page and preserves the snapshot contract',
    () async {
      final calls = <http.Request>[];
      final repo = OrdersRepository(
        client((r) async {
          calls.add(r);
          return calls.length == 1
              ? page(List.generate(20, (i) => order(i + 1)), total: 21)
              : page([order(21)], number: 2, total: 21);
        }),
      );
      final orders = await repo.loadAll(currentSession: () => true);
      expect(calls.map((r) => '${r.url.path}?${r.url.query}'), [
        '/api/orders?page=1&pageSize=20',
        '/api/orders?page=2&pageSize=20',
      ]);
      for (final r in calls) {
        expect(r.method, 'GET');
        expect(r.headers['Authorization'], 'Bearer synthetic');
      }
      expect(orders.length, 21);
      final o = orders.last;
      expect(o.id, 21);
      expect(o.createdAtUtc, DateTime.utc(2026, 4, 20, 12));
      expect(o.reservationExpiresAtUtc, DateTime.utc(2026, 4, 20, 13));
      expect(o.status, Fulfillment.expired);
      expect(o.paymentStatus, OrderPayment.unpaid);
      expect(
        [
          o.currency,
          o.subtotal,
          o.discount,
          o.shipping,
          o.tax,
          o.total,
          o.confirmedPaidAmount,
          o.remainingAmount,
        ],
        ['EGP', 50.5, 1, 5, 2, 56.5, 0, 56.5],
      );
      expect(
        [
          o.customerName,
          o.customerEmail,
          o.customerPhone,
          o.shippingStreet,
          o.shippingBuilding,
          o.shippingCity,
          o.shippingGovernorate,
        ],
        [
          'Fixture',
          'fixture@example.invalid',
          '000',
          'Example Lane',
          'Unit 12',
          'Cairo',
          'Cairo',
        ],
      );
      final i = o.items.single;
      expect(
        [
          i.productId,
          i.productName,
          i.quantity,
          i.availableQuantity,
          i.unitPrice,
          i.lineTotal,
        ],
        [98765, 'Original fan 21', 2, null, 25.25, 50.5],
      );
    },
  );

  test('maps fulfillment independently of payment including nullable legacy fields', () async {
    const statuses = [
      'PendingPayment',
      'Confirmed',
      'Processing',
      'Shipped',
      'Delivered',
      'Cancelled',
      'Expired',
    ];
    const payments = [
      'Unpaid',
      'PartiallyPaid',
      'Paid',
      'PartiallyRefunded',
      'Refunded',
      'RequiresReview',
      null,
    ];
    final result = await OrdersRepository(
      client(
        (_) async => page(
          List.generate(
            7,
            (i) => order(i + 1, status: statuses[i], payment: payments[i])
              ..addAll({
                'shippingBuilding': null,
                'reservationExpiresAtUtc': null,
                'currency': null,
                'discount': null,
              }),
          ),
        ),
      ),
    ).getPage();
    expect(result.page, 1);
    expect(result.pageSize, 20);
    expect(result.totalCount, 7);
    expect(result.items.map((o) => o.status.code), statuses);
    expect(result.items.map((o) => o.paymentStatus?.code), payments);
    expect(result.items.where((o) => o.status.active).map((o) => o.id), [
      1,
      2,
      3,
      4,
    ]);
    expect(result.items.last.address, 'Example Lane, Cairo, Cairo');
  });

  test(
    'rejects invalid totals, unknown status, duplicate IDs and truncated pages',
    () async {
      for (final bad in [
        page([order(1)..['total'] = '56']),
        page([order(1, status: 'Fake')]),
        page([order(1), order(1)]),
        page([], total: 3),
        page([order(1)..['items'] = null]),
      ]) {
        await expectLater(
          OrdersRepository(client((_) async => bad))
              .loadAll(currentSession: () => true),
          throwsA(isA<ApiContractException>()),
        );
      }
    },
  );

  testWidgets(
    'loading, successful empty history and refresh use API data only',
    (tester) async {
      final pending = Completer<http.Response>();
      var count = 0;
      await showOrders(
        tester,
        (_) async => ++count == 1 ? pending.future : page([order(8)]),
      );
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.textContaining('#GRX-'), findsNothing);
      expect(find.text('No orders here yet'), findsNothing);
      pending.complete(page([]));
      await tester.pumpAndSettle();
      expect(find.text('No orders here yet'), findsOneWidget);
      await tester.tap(find.byTooltip('Refresh orders'));
      await tester.pumpAndSettle();
      expect(find.text('#8'), findsOneWidget);
      expect(find.textContaining('#GRX-'), findsNothing);
    },
  );

  testWidgets('network error shows retry instead of empty history', (
    tester,
  ) async {
    var calls = 0;
    await showOrders(tester, (_) async {
      if (++calls == 1) throw http.ClientException('offline');
      return page([order(9)]);
    });
    await tester.pumpAndSettle();
    expect(find.text('No orders here yet'), findsNothing);
    expect(find.text('Could not load your orders.'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('#9'), findsOneWidget);
    expect(calls, 2);
  });

  testWidgets('401 uses existing session logout and never shows empty state', (
    tester,
  ) async {
    final store = await showOrders(tester, (_) async => http.Response('', 401));
    await tester.pumpAndSettle();
    expect(store.isAuthenticated, isFalse);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('No orders here yet'), findsNothing);
  });

  testWidgets('All, Active and Delivered reflect server status, not payment', (
    tester,
  ) async {
    await showOrders(
      tester,
      (_) async => page([
        order(1),
        order(2, status: 'Confirmed'),
        order(3, status: 'Delivered', payment: 'Paid'),
      ]),
    );
    await tester.pumpAndSettle();
    expect(find.text('3 orders'), findsOneWidget);
    expect(find.textContaining('1 active'), findsOneWidget);
    expect(find.text('#1'), findsOneWidget);
    await tester.tap(find.text('Active'));
    await tester.pumpAndSettle();
    expect(find.text('#2'), findsOneWidget);
    expect(find.text('#3'), findsNothing);
    expect(find.text('#1'), findsNothing);
    expect(find.text('Paid'), findsNothing);
    await tester.tap(find.text('Delivered'));
    await tester.pumpAndSettle();
    expect(find.text('#3'), findsOneWidget);
    expect(find.text('#2'), findsNothing);
    expect(find.text('Paid'), findsOneWidget);
    await tester.tap(find.text('All Orders'));
    await tester.pumpAndSettle();
    expect(find.text('#1'), findsOneWidget);
  });

  testWidgets(
    'details show historical amounts, address and unpaid state, hidden after logout',
    (tester) async {
      final store = await showOrders(tester, (_) async => page([order(42)]));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Original fan 42'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Original fan 42'));
      await tester.pumpAndSettle();
      expect(find.text('Order Details'), findsOneWidget);
      expect(find.text('#42'), findsOneWidget);
      expect(find.text('Original fan 42'), findsOneWidget);
      expect(find.textContaining('25.25'), findsOneWidget);
      expect(find.textContaining('50.50'), findsOneWidget);
      expect(find.textContaining('56.50'), findsWidgets);
      expect(find.text('Example Lane, Unit 12, Cairo, Cairo'), findsOneWidget);
      expect(find.text('Unpaid'), findsWidgets);
      expect(find.text('Expired'), findsWidgets);
      expect(find.text('Total paid'), findsNothing);
      expect(find.textContaining('4242'), findsNothing);
      await store.logout();
      await tester.pumpAndSettle();
      expect(find.text('Original fan 42'), findsNothing);
      expect(find.text('Sign in'), findsOneWidget);
    },
  );

  testWidgets('account switch discards an outstanding owner response', (
    tester,
  ) async {
    final first = Completer<http.Response>();
    var calls = 0;
    final store = await showOrders(
      tester,
      (_) async => ++calls == 1 ? first.future : page([order(22)]),
    );
    await tester.pump();
    await store.logout();
    await store.login('other@example.invalid', 'fixture');
    await tester.pumpAndSettle();
    first.complete(page([order(11)]));
    await tester.pumpAndSettle();
    expect(find.text('#11'), findsNothing);
    expect(find.text('#22'), findsOneWidget);
  });

  testWidgets('account counter uses server totalCount', (tester) async {
    late Uri uri;
    await showOrders(tester, (r) async {
      uri = r.url;
      return page([order(75)], total: 75, size: 1);
    }, route: AppRoutes.account);
    await tester.pumpAndSettle();
    expect(uri.query, 'page=1&pageSize=1');
    expect(find.text('75'), findsOneWidget);
  });
}
