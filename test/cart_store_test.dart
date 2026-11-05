import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/models/product.dart';
import 'package:hardware_app/state/app_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const product = Product(
    id: 'test-gpu',
    name: 'Test GPU',
    brand: 'Gearix',
    category: ProductCategory.components,
    price: 2500,
    description: 'Test graphics card',
    visual: ProductVisual.graphicsCard,
    stockCount: 3,
  );
  const secondProduct = Product(
    id: 'test-keyboard',
    name: 'Test Keyboard',
    brand: 'Gearix',
    category: ProductCategory.accessories,
    price: 500,
    description: 'Test keyboard',
    visual: ProductVisual.keyboard,
    stockCount: 5,
  );
  const unavailable = Product(
    id: 'test-unavailable',
    name: 'Unavailable GPU',
    brand: 'Gearix',
    category: ProductCategory.components,
    price: 3000,
    description: 'Out of stock',
    visual: ProductVisual.graphicsCard,
  );
  const products = [product, secondProduct, unavailable];

  setUp(() => SharedPreferences.setMockInitialValues({}));

  AppStore createStore() {
    final store = AppStore(products: products, enablePersistence: false);
    addTearDown(store.dispose);
    return store;
  }

  test(
    'cart badge count represents total quantity across distinct products',
    () {
      final store = createStore();

      expect(store.addToCart(product, quantity: 2), isTrue);
      expect(store.addToCart(secondProduct), isTrue);

      expect(store.quantityFor(product), 2);
      expect(store.quantityFor(secondProduct), 1);
      expect(store.cartItems, hasLength(2));
      expect(store.cartItemCount, 3);
      expect(store.cartSubtotal, 5500);
      expect(store.cartItems.first.product.id, product.id);
      expect(store.cartItems.first.subtotal, 5000);
    },
  );

  test('adding excess quantity retains the existing stock clamp contract', () {
    final store = createStore();
    store.addToCart(product);

    expect(store.addToCart(product, quantity: 10), isTrue);
    expect(store.quantityFor(product), product.stockCount);
    expect(store.cartItemCount, product.stockCount);
    expect(store.addToCart(product), isFalse);
    expect(store.cartSubtotal, product.price * product.stockCount);
  });

  test(
    'rejected additions never change quantity or notify success observers',
    () {
      final store = createStore();
      var notifications = 0;
      store.addListener(() => notifications++);

      expect(store.addToCart(unavailable), isFalse);
      expect(store.addToCart(product, quantity: 0), isFalse);
      expect(store.addToCart(product, quantity: -1), isFalse);
      expect(store.cartItemCount, 0);
      expect(store.cartItems, isEmpty);
      expect(notifications, 0);

      expect(store.addToCart(product, quantity: product.stockCount), isTrue);
      expect(notifications, 1);
      expect(store.addToCart(product), isFalse);
      expect(notifications, 1);
      expect(store.cartItemCount, product.stockCount);
    },
  );

  test(
    'rapid additions cannot exceed stock or create duplicate cart lines',
    () {
      final store = createStore();
      var successes = 0;
      var notifications = 0;
      store.addListener(() => notifications++);

      for (var tap = 0; tap < 50; tap++) {
        if (store.addToCart(product)) successes++;
      }

      expect(successes, product.stockCount);
      expect(notifications, product.stockCount);
      expect(store.cartItemCount, product.stockCount);
      expect(store.cartItems, hasLength(1));
      expect(store.quantityFor(product), product.stockCount);
    },
  );

  test(
    'quantity edits, removal, and clearing keep the live badge count correct',
    () {
      final store = createStore();
      store.addToCart(product, quantity: 2);
      store.addToCart(secondProduct, quantity: 2);

      store.incrementCartItem(product);
      expect(store.cartItemCount, 5);
      store.decrementCartItem(product);
      expect(store.cartItemCount, 4);
      store.updateQuantity(secondProduct, 20);
      expect(store.cartItemCount, 7);
      store.removeFromCart(product);
      expect(store.cartItemCount, 5);
      expect(store.quantityFor(product), 0);
      store.updateQuantity(secondProduct, 1);
      store.decrementCartItem(secondProduct);
      expect(store.cartItemCount, 0);
      expect(store.cartItems, isEmpty);

      store.addToCart(product);
      expect(store.applyPromoCode('GEARIX10'), isTrue);
      store.clearCart();
      expect(store.cartItemCount, 0);
      expect(store.cartSubtotal, 0);
      expect(store.finalTotal, 0);
      expect(store.appliedPromoCode, isNull);
      expect(store.promoDiscountAmount, 0);
    },
  );

  test(
    'persisted cart hydrates using known product IDs and current stock',
    () async {
      SharedPreferences.setMockInitialValues({
        'gearix_cart_v1': jsonEncode({
          product.id: 20,
          secondProduct.id: '2',
          unavailable.id: 1,
          'deleted-product': 4,
        }),
      });
      final store = AppStore(products: products);
      addTearDown(store.dispose);
      await store.hydrated;

      expect(store.isHydrated, isTrue);
      expect(store.quantityFor(product), 3);
      expect(store.quantityFor(secondProduct), 2);
      expect(store.quantityFor(unavailable), 0);
      expect(store.cartItems, hasLength(2));
      expect(store.cartItemCount, 5);
      expect(store.cartSubtotal, 8500);
    },
  );

  test('successful additions and removals survive a store restart', () async {
    final store = AppStore(products: products);
    addTearDown(store.dispose);
    await store.hydrated;
    store.addToCart(product, quantity: 2);
    store.addToCart(secondProduct);
    store.removeFromCart(secondProduct);
    await Future<void>.delayed(Duration.zero);

    final restarted = AppStore(products: products);
    addTearDown(restarted.dispose);
    await restarted.hydrated;
    expect(restarted.cartItemCount, 2);
    expect(restarted.quantityFor(product), 2);
    expect(restarted.quantityFor(secondProduct), 0);
    expect(restarted.cartSubtotal, 5000);

    restarted.clearCart();
    await Future<void>.delayed(Duration.zero);
    final cleared = AppStore(products: products);
    addTearDown(cleared.dispose);
    await cleared.hydrated;
    expect(cleared.cartItemCount, 0);
    expect(cleared.cartItems, isEmpty);
  });
}
