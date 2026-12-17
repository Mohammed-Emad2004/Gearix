import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/app.dart';
import 'package:hardware_app/core/network/api_client.dart';
import 'package:hardware_app/core/network/api_exception.dart';
import 'package:hardware_app/data/repositories/checkout_repository.dart';
import 'package:hardware_app/models/product.dart';
import 'package:hardware_app/navigation/app_routes.dart';
import 'package:hardware_app/state/app_store.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'auth_widgets_test.dart' show WidgetAuthRepository;

class _DraftCheckoutRepository extends CheckoutRepository {
  _DraftCheckoutRepository(super.api, this.storage)
    : super(
        read: (key) => storage[key],
        write: (key, value) => storage[key] = value,
        loadDraft: (key) async => storage['draft:$key'],
        saveDraft: (key, value) async {
          if (value == null) {
            storage.remove('draft:$key');
          } else {
            storage['draft:$key'] = value;
          }
        },
      );

  final Map<String, String> storage;
}

String _digest(String value) => sha256.convert(utf8.encode(value)).toString();

void _seedDraft(
  Map<String, String> storage,
  String owner,
  Map<String, Object?> request, {
  required bool prepared,
}) {
  final slot = 'gearix.checkout.v1.${_digest(owner.toLowerCase())}';
  const quote = {
    'total': 13500,
    'currency': 'EGP',
    'quoteToken': 'saved-quote',
    'items': [
      {'productName': 'Test keyboard', 'unitPrice': 13500, 'quantity': 1},
    ],
  };
  storage['draft:$slot'] = jsonEncode({'request': request, 'quote': quote});
  storage[slot] = jsonEncode({
    'fingerprint': _digest(jsonEncode(request)),
    'attempt': null,
    'finished': false,
    'orderRequestState': prepared ? 'prepared' : 'sent',
  });
}

const _testProduct = Product(
  id: '9',
  name: 'Test keyboard',
  brand: 'Test',
  category: ProductCategory.accessories,
  price: 13500,
  description: 'Synthetic',
  visual: ProductVisual.storage,
  stockCount: 2,
);

Future<void> _showCheckout(
  WidgetTester tester,
  String owner,
  _DraftCheckoutRepository repo, {
  bool selectSplit = false,
}) async {
  final auth = WidgetAuthRepository();
  await auth.login(owner, 'synthetic');
  final store = AppStore(
    enablePersistence: false,
    products: const [_testProduct],
    checkout: repo,
    authRepository: auth,
  )..addToCart(_testProduct);
  await store.restoreAuthenticationSession();
  await tester.pumpWidget(
    GearixApp(store: store, initialRoute: AppRoutes.checkout),
  );
  await tester.pumpAndSettle();
  Future<void> tapVisible(Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  await tapVisible(find.text('Continue to Payment'));
  if (selectSplit) await tapVisible(find.text('Split across 2 cards'));
}

Future<void> _openReview(WidgetTester tester) async {
  final button = find.text('Review Order');
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

_DraftCheckoutRepository _newRepo(
  Map<String, String> storage,
  List<String> posts,
) {
  final api = ApiClient(
    baseUri: Uri.parse('http://localhost'),
    client: MockClient((request) async {
      if (request.method == 'POST') posts.add(request.url.path);
      final result = switch ((request.method, request.url.path)) {
        ('GET', '/api/payments/egyptian-banks') => {
          'isReferenceOnly': true,
          'banks': [
            {
              'id': 1,
              'bankNameEnglish': 'Bank One',
              'bankNameArabic': 'البنك الأول',
              'cardProducts': [
                {'id': 11, 'cardProductNameEn': 'Visa'},
              ],
            },
            {
              'id': 2,
              'bankNameEnglish': 'Bank Two',
              'bankNameArabic': 'البنك الثاني',
              'cardProducts': [
                {'id': 22, 'cardProductNameEn': 'Visa'},
              ],
            },
          ],
        },
        ('POST', '/api/orders/quote') => {
          'total': 13500,
          'currency': 'EGP',
          'quoteToken': 'current-quote',
          'items': [
            {'productName': 'Test keyboard', 'unitPrice': 13500, 'quantity': 1},
          ],
        },
        _ => throw StateError(
          'Unexpected request ${request.method} ${request.url.path}',
        ),
      };
      return http.Response(jsonEncode(result), 200);
    }),
  )..setBearerToken('synthetic');
  return _DraftCheckoutRepository(api, storage);
}

void main() {
  testWidgets(
    'an old Split draft requires explicit resume and review shows both legs',
    (tester) async {
      const owner = 'split-buyer@example.invalid';
      final storage = <String, String>{};
      var failFirstOrder = true;
      final posts = <String>[];
      final api = ApiClient(
        baseUri: Uri.parse('http://localhost'),
        client: MockClient((request) async {
          if (request.method == 'POST') posts.add(request.url.path);
          final result = switch ((request.method, request.url.path)) {
            ('POST', '/api/orders') when failFirstOrder => () {
              failFirstOrder = false;
              throw http.ClientException('synthetic interrupted response');
            }(),
            ('GET', '/api/payments/egyptian-banks') => {
              'isReferenceOnly': true,
              'banks': [
                {
                  'id': 1,
                  'bankNameEnglish': 'Bank One',
                  'bankNameArabic': 'البنك الأول',
                  'cardProducts': [
                    {
                      'id': 11,
                      'cardProductNameEn': 'Bank One Visa',
                      'cardProductNameAr': 'فيزا البنك الأول',
                    },
                  ],
                },
                {
                  'id': 2,
                  'bankNameEnglish': 'Bank Two',
                  'bankNameArabic': 'البنك الثاني',
                  'cardProducts': [
                    {
                      'id': 22,
                      'cardProductNameEn': 'Bank Two Visa',
                      'cardProductNameAr': 'فيزا البنك الثاني',
                    },
                  ],
                },
              ],
            },
            ('POST', '/api/orders/quote') => {
              'total': 13500,
              'currency': 'EGP',
              'quoteToken': 'saved-quote',
              'items': [
                {
                  'productName': 'Test keyboard',
                  'unitPrice': 13500,
                  'quantity': 1,
                },
              ],
            },
            _ => throw StateError(
              'Unexpected request ${request.method} ${request.url.path}',
            ),
          };
          return http.Response(
            jsonEncode(result),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      )..setBearerToken('synthetic');
      final repo = _DraftCheckoutRepository(api, storage);
      final request = <String, Object?>{
        'items': [
          {'productId': 9, 'quantity': 1},
        ],
        'shippingOptionId': 'standard',
        'customerName': 'Synthetic Buyer',
        'customerEmail': owner,
        'customerPhone': '+201000000000',
        'shippingStreet': 'Test Street',
        'shippingCity': 'Cairo',
        'shippingGovernorate': 'Cairo',
        'paymentPlan': {
          'mode': 'Split',
          'leg1': {
            'amountMinor': 500000,
            'declaredBankId': 1,
            'declaredBankProductId': 11,
          },
          'leg2': {
            'amountMinor': 850000,
            'declaredBankId': 2,
            'declaredBankProductId': 22,
          },
        },
      };
      final quote = {
        'total': 13500,
        'currency': 'EGP',
        'quoteToken': 'saved-quote',
        'items': [
          {'productName': 'Test keyboard', 'unitPrice': 13500, 'quantity': 1},
        ],
      };
      await expectLater(
        repo.submit(owner, () => true, request, quote),
        throwsA(isA<ApiNetworkException>()),
      );
      expect(posts, ['/api/orders']);

      const product = Product(
        id: '9',
        name: 'Test keyboard',
        brand: 'Test',
        category: ProductCategory.accessories,
        price: 13500,
        description: 'Synthetic',
        visual: ProductVisual.storage,
        stockCount: 2,
      );
      final auth = WidgetAuthRepository();
      await auth.login(owner, 'synthetic');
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
      Future<void> tapVisible(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tapVisible(find.text('Continue to Payment'));
      await tapVisible(find.text('Split across 2 cards'));
      Future<void> openResumePrompt() async {
        final button = find.text('Review Order');
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      }

      await openResumePrompt();

      expect(find.text('Resume saved checkout?'), findsOneWidget);
      await tester.tap(find.text('Not now'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Split across 2 cards'), findsOneWidget);
      expect(find.text('Resume saved checkout?'), findsNothing);
      expect(posts, ['/api/orders']); // no silent replacement/submission

      await openResumePrompt();
      await tester.tap(find.text('Resume saved').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Split across 2 cards'), findsOneWidget);
      expect(find.text('5000.00 EGP'), findsOneWidget);
      expect(find.text('8500.00 EGP'), findsOneWidget);
      expect(find.text('Bank One · Bank One Visa'), findsOneWidget);
      expect(find.text('Bank Two · Bank Two Visa'), findsOneWidget);
      expect(find.text('13500 EGP'), findsNWidgets(2));
      expect(posts, ['/api/orders']);
    },
  );

  for (final scenario in [
    (
      savedMode: 'Single',
      currentSplit: true,
      name: 'current Split / saved Single',
    ),
    (
      savedMode: 'Split',
      currentSplit: false,
      name: 'current Single / saved Split',
    ),
  ]) {
    testWidgets('${scenario.name} requires an explicit draft decision', (
      tester,
    ) async {
      const owner = 'mode-conflict@example.invalid';
      final storage = <String, String>{};
      final posts = <String>[];
      final request = <String, Object?>{
        'items': [
          {'productId': 9, 'quantity': 1},
        ],
        'shippingOptionId': 'standard',
        if (scenario.savedMode == 'Split')
          'paymentPlan': {
            'mode': 'Split',
            'leg1': {
              'amountMinor': 500000,
              'declaredBankId': 1,
              'declaredBankProductId': 11,
            },
            'leg2': {
              'amountMinor': 850000,
              'declaredBankId': 2,
              'declaredBankProductId': 22,
            },
          },
      };
      _seedDraft(storage, owner, request, prepared: false);
      await _showCheckout(
        tester,
        owner,
        _newRepo(storage, posts),
        selectSplit: scenario.currentSplit,
      );
      await _openReview(tester);
      expect(find.text('Payment selection differs'), findsOneWidget);
      expect(find.text('Resume saved'), findsOneWidget);
      expect(find.text('Keep current choice'), findsOneWidget);
      await tester.tap(find.text('Keep current choice'));
      await tester.pumpAndSettle();
      if (scenario.currentSplit) {
        expect(find.text('Split across 2 cards'), findsOneWidget);
      } else {
        expect(find.text('Pay full now'), findsOneWidget);
      }
      expect(posts, isEmpty);
      expect(posts.where((x) => x.endsWith('/payment-attempts')), isEmpty);
    });
  }

  testWidgets('discarding a proven unsent stale draft continues with Split', (
    tester,
  ) async {
    const owner = 'discard-prepared@example.invalid';
    final storage = <String, String>{};
    final posts = <String>[];
    _seedDraft(storage, owner, {
      'items': [
        {'productId': 9, 'quantity': 1},
      ],
      'shippingOptionId': 'standard',
    }, prepared: true);
    await _showCheckout(
      tester,
      owner,
      _newRepo(storage, posts),
      selectSplit: true,
    );
    await _openReview(tester);
    expect(find.text('Payment selection differs'), findsOneWidget);
    await tester.tap(find.text('Discard unsent and continue'));
    await tester.pumpAndSettle();
    expect(posts, ['/api/orders/quote']);
    expect(find.text('Split across 2 cards'), findsOneWidget);
    expect(posts.where((x) => x.endsWith('/payment-attempts')), isEmpty);
  });
}
