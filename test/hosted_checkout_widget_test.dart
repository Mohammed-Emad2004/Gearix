import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/app.dart';
import 'package:hardware_app/core/network/api_client.dart';
import 'package:hardware_app/data/repositories/checkout_repository.dart';
import 'package:hardware_app/models/product.dart';
import 'package:hardware_app/navigation/app_routes.dart';
import 'package:hardware_app/state/app_store.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'auth_widgets_test.dart' show WidgetAuthRepository;

class _BrowserCheckout extends CheckoutRepository {
  _BrowserCheckout(super.api, Map<String, String> tab)
    : super(
        read: (k) => tab[k],
        write: (k, v) => tab[k] = v,
        loadDraft: (k) async => tab['draft:$k'],
        saveDraft: (k, v) async {
          if (v == null) {
            tab.remove('draft:$k');
          } else {
            tab['draft:$k'] = v;
          }
        },
      );
  Uri? redirected;
  @override
  void open(Uri url) {
    redirected = url;
  }
}

void main() {
  testWidgets(
    'signed-in buyer reviews the server quote and sees paid only after verified webhook history',
    (tester) async {
      const session = 'cs_test_BrowserExample';
      const attempt = 'ce04168a-a8f0-45ff-97bd-14fdb335ac02';
      var eventProcessed = false;
      var fulfillmentAllowed = true;
      final posts = <String>[];
      final api = ApiClient(
        baseUri: Uri.parse('http://localhost'),
        client: MockClient((r) async {
          final path = r.url.path;
          if (r.method == 'POST') posts.add(path);
          expect(r.headers['Authorization'], 'Bearer synthetic');
          final result = switch (path) {
            '/api/orders/quote' => {
              'total': 44,
              'currency': 'EGP',
              'quoteToken': 'synthetic',
              'items': [
                {
                  'productName': 'Test keyboard',
                  'unitPrice': 39,
                  'quantity': 1,
                },
              ],
            },
            '/api/orders' => {'orderId': 1, 'total': 44, 'currency': 'EGP'},
            '/api/orders/1/payment-attempts' => {
              'orderId': 1,
              'paymentAttemptId': attempt,
              'checkoutSessionId': session,
              'hostedCheckoutUrl': 'https://checkout.stripe.com/c/pay/$session',
            },
            '/api/orders/1' => {
              'orderId': 1,
              'status': 'Confirmed',
              'paymentStatus': 'Paid',
            },
            '/api/orders/1/payments' => {
              'orderId': 1,
              'orderTotalMinor': 4400,
              'confirmedPaidMinor': 4400,
              'remainingMinor': 0,
              'currency': 'EGP',
              'paymentStatus': 'Paid',
              'settlement': {
                'paymentAttemptId': attempt,
                'checkoutSessionId': session,
                'settlementStatus': 'Paid',
                'verificationSource': eventProcessed
                    ? 'ProviderAndWebhook'
                    : 'ProviderReconciliation',
                'providerPaymentVerified': true,
                'successWebhookProcessed': eventProcessed,
                'canInitiatePayment': false,
                'canFulfill': eventProcessed && fulfillmentAllowed,
                'requiresReview': false,
              },
              'transactions': [
                {
                  'paymentAttemptId': attempt,
                  'checkoutSessionId': session,
                  'type': 'Charge',
                  'status': 'Succeeded',
                  'currency': 'EGP',
                  'amountMinor': 4400,
                  'successWebhookProcessed': eventProcessed,
                },
              ],
            },
            _ => throw StateError('Unexpected route'),
          };
          return http.Response(jsonEncode(result), 200);
        }),
      )..setBearerToken('synthetic');
      final repo = _BrowserCheckout(api, {});
      final auth = WidgetAuthRepository();
      await auth.login('buyer@example.invalid', 'synthetic');
      const product = Product(
        id: '9',
        name: 'Test keyboard',
        brand: 'Test',
        category: ProductCategory.accessories,
        price: 39,
        description: 'Synthetic',
        visual: ProductVisual.storage,
        stockCount: 2,
      );
      final store = AppStore(
        enablePersistence: false,
        products: const [product],
        checkout: repo,
        authRepository: auth,
      )..addToCart(product);
      await store.restoreAuthenticationSession();
      await tester.pumpWidget(
        GearixApp(store: store, initialRoute: AppRoutes.checkout),
      );
      await tester.pumpAndSettle();
      for (final label in [
        'Continue to Payment',
        'Review Order',
        'Continue to Stripe',
      ]) {
        final action = find.text(label);
        await tester.ensureVisible(action);
        await tester.pumpAndSettle();
        if (label == 'Continue to Stripe') {
          expect(find.text('44 EGP'), findsOneWidget);
        }
        await tester.tap(action);
        await tester.pumpAndSettle();
      }
      expect(posts, [
        '/api/orders/quote',
        '/api/orders',
        '/api/orders/1/payment-attempts',
      ]);
      expect(repo.redirected?.host, 'checkout.stripe.com');
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushNamed('/checkout/success?session_id=$session');
      await tester.pumpAndSettle();
      expect(
        find.text('Payment received. Fulfillment awaits confirmation.'),
        findsOneWidget,
      );
      expect(store.cartItemCount, 1);
      eventProcessed = true;
      fulfillmentAllowed = false;
      await tester.tap(find.text('Refresh payment status'));
      await tester.pumpAndSettle();
      expect(find.text('Payment confirmed'), findsOneWidget);
      expect(
        find.text('Payment received. Fulfillment awaits confirmation.'),
        findsOneWidget,
      );
      expect(store.cartItemCount, 0);
    },
  );
}
