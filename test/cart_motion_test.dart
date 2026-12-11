import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/data/mock_products.dart';
import 'package:hardware_app/state/app_store.dart';
import 'package:hardware_app/theme/app_theme.dart';
import 'package:hardware_app/widgets/cart_motion.dart';
import 'package:hardware_app/widgets/catalog/product_artwork.dart';
import 'package:hardware_app/widgets/catalog/product_card.dart';

const flightKey = ValueKey('cart-flight');
const impactKey = ValueKey('cart-impact');
const targetKey = ValueKey('test-cart-target');
const priorityTargetKey = ValueKey('test-priority-cart-target');

void main() {
  for (final size in const [Size(320, 568), Size(1440, 900)]) {
    for (final direction in TextDirection.values) {
      testWidgets('measured curved flight and arrival at $size $direction', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final store = AppStore(enablePersistence: false);
        addTearDown(store.dispose);
        final source = GlobalKey();
        await tester.pumpWidget(
          app(Harness(store, source), direction: direction),
        );
        await tester.pumpAndSettle();
        final start = tester.getCenter(find.byKey(source));
        final end = tester.getCenter(find.byKey(targetKey));
        await tester.tap(find.text('Add'));
        await tester.pump();
        expect(store.cartItemCount, 1);
        expect(find.byKey(flightKey), findsOneWidget);
        expect(tester.getCenter(find.byKey(flightKey)), start);
        final artwork = tester.widget<ProductArtwork>(
          find.descendant(
            of: find.byKey(flightKey),
            matching: find.byType(ProductArtwork),
          ),
        );
        expect(artwork.product.id, mockProducts.first.id);
        final width = tester.getRect(find.byKey(flightKey)).width;
        await tester.pump(const Duration(milliseconds: 320));
        expect(
          tester.getCenter(find.byKey(flightKey)).dy,
          lessThan(Offset.lerp(start, end, .5)!.dy - 10),
        );
        expect(tester.getRect(find.byKey(flightKey)).width, lessThan(width));
        await tester.pump(const Duration(milliseconds: 280));
        expect(
          (tester.getCenter(find.byKey(flightKey)) - end).distance,
          lessThan(12),
        );
        expect(impact(tester), 1);
        await tester.pump(const Duration(milliseconds: 60));
        await tester.pump();
        expect(find.byKey(flightKey), findsNothing);
        await tester.pump(const Duration(milliseconds: 80));
        expect(impact(tester), greaterThan(1));
        await tester.pumpAndSettle();
        expect(impact(tester), 1);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets(
    'rapid additions bound flights and preserve every accepted quantity',
    (tester) async {
      final store = AppStore(enablePersistence: false);
      addTearDown(store.dispose);
      await tester.pumpWidget(app(Harness(store, GlobalKey())));
      await tester.pumpAndSettle();
      final taps = mockProducts.first.stockCount.clamp(1, 8);
      for (var index = 0; index < taps; index++) {
        await tester.tap(find.text('Add'));
        await tester.pump(const Duration(milliseconds: 8));
      }
      expect(store.cartItemCount, taps);
      expect(store.cartItems, hasLength(1));
      expect(find.byKey(flightKey), findsNWidgets(taps.clamp(1, 6)));
      await tester.pumpAndSettle();
      expect(find.byKey(flightKey), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  for (final mode in ['missing target', 'offscreen target', 'reduced motion']) {
    testWidgets('$mode preserves successful operation without flight', (
      tester,
    ) async {
      final store = AppStore(enablePersistence: false);
      addTearDown(store.dispose);
      await tester.pumpWidget(
        app(
          Harness(
            store,
            GlobalKey(),
            targetVisible: mode != 'missing target',
            targetOffset: mode == 'offscreen target'
                ? const Offset(2000, 0)
                : Offset.zero,
          ),
          reducedMotion: mode == 'reduced motion',
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add'));
      await tester.pump();
      expect(store.cartItemCount, 1);
      expect(find.byKey(flightKey), findsNothing);
      if (mode == 'reduced motion') expect(impact(tester), 1);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('navigation and disposal clean up active overlays', (
    tester,
  ) async {
    final store = AppStore(enablePersistence: false);
    addTearDown(store.dispose);
    await tester.pumpWidget(app(Harness(store, GlobalKey())));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pump();
    expect(find.byKey(flightKey), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.byKey(flightKey), findsNothing);
    expect(find.text('Another page'), findsOneWidget);
    expect(store.cartItemCount, 1);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'disposing the scope during an active flight removes its overlay',
    (tester) async {
      final store = AppStore(enablePersistence: false);
      addTearDown(store.dispose);
      await tester.pumpWidget(app(Harness(store, GlobalKey())));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add'));
      await tester.pump();
      expect(find.byKey(flightKey), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(find.byKey(flightKey), findsNothing);
      expect(store.cartItemCount, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('viewport resize cancels the flight without an arrival impact', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = AppStore(enablePersistence: false);
    addTearDown(store.dispose);
    await tester.pumpWidget(app(Harness(store, GlobalKey())));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(flightKey), findsOneWidget);
    tester.view.physicalSize = const Size(600, 800);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pumpAndSettle();
    expect(find.byKey(flightKey), findsNothing);
    expect(impact(tester), 1);
    expect(store.cartItemCount, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'enabling reduced motion during a flight cancels without impact',
    (tester) async {
      final store = AppStore(enablePersistence: false);
      addTearDown(store.dispose);
      final source = GlobalKey();
      await tester.pumpWidget(app(Harness(store, source)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(flightKey), findsOneWidget);
      await tester.pumpWidget(app(Harness(store, source), reducedMotion: true));
      await tester.pumpAndSettle();
      expect(find.byKey(flightKey), findsNothing);
      expect(impact(tester), 1);
      expect(store.cartItemCount, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'the highest priority visible cart receives the flight and impact',
    (tester) async {
      final store = AppStore(enablePersistence: false);
      addTearDown(store.dispose);
      await tester.pumpWidget(
        app(Harness(store, GlobalKey(), showPriorityTarget: true)),
      );
      await tester.pumpAndSettle();
      final destination = tester.getCenter(find.byKey(priorityTargetKey));
      await tester.tap(find.text('Add'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(
        (tester.getCenter(find.byKey(flightKey)) - destination).distance,
        lessThan(12),
      );
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      double targetImpact(Key iconKey) {
        final target = find.ancestor(
          of: find.byKey(iconKey),
          matching: find.byType(CartMotionTarget),
        );
        return tester
            .widget<Transform>(
              find.descendant(of: target, matching: find.byKey(impactKey)),
            )
            .transform
            .entry(0, 0);
      }

      expect(targetImpact(priorityTargetKey), greaterThan(1));
      expect(targetImpact(targetKey), 1);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a clipped scrolled image uses the visible button as flight source',
    (tester) async {
      final store = AppStore(enablePersistence: false);
      addTearDown(store.dispose);
      final fallback = GlobalKey();
      await tester.pumpWidget(
        app(
          Harness(
            store,
            GlobalKey(),
            sourceInScrolledViewport: true,
            fallbackKey: fallback,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final start = tester.getCenter(find.byKey(fallback));
      await tester.tap(find.text('Add'));
      await tester.pump();
      expect(find.byKey(flightKey), findsOneWidget);
      expect(tester.getCenter(find.byKey(flightKey)), start);
      expect(store.cartItemCount, 1);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('badge animates real state and follows remove and clear', (
    tester,
  ) async {
    final store = AppStore(enablePersistence: false);
    addTearDown(store.dispose);
    store.addToCart(mockProducts.first);
    await tester.pumpWidget(app(Harness(store, GlobalKey())));
    await tester.pumpAndSettle();
    store.addToCart(mockProducts.first);
    await tester.pump();
    final target = find.byType(CartMotionTarget);
    expect(
      find.descendant(of: target, matching: find.text('1')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: target, matching: find.text('2')),
      findsOneWidget,
    );
    await tester.pumpAndSettle();
    expect(find.descendant(of: target, matching: find.text('1')), findsNothing);
    store.decrementCartItem(mockProducts.first);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: target, matching: find.text('1')),
      findsOneWidget,
    );
    store.removeFromCart(mockProducts.first);
    await tester.pumpAndSettle();
    expect(badge(tester).isLabelVisible, isFalse);
    store.addToCart(mockProducts.first);
    await tester.pumpAndSettle();
    store.clearCart();
    await tester.pumpAndSettle();
    expect(badge(tester).isLabelVisible, isFalse);
    expect(store.cartItemCount, 0);
  });

  testWidgets('rejected card addition shows no success or flight', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      app(
        Scaffold(
          body: Center(
            child: SizedBox(
              width: 260,
              height: 320,
              child: ProductCard(
                product: mockProducts.first,
                isFavorite: false,
                onFavoritePressed: () {},
                onAddToCart: () {
                  attempts++;
                  return false;
                },
                onPressed: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.shopping_bag_outlined));
    await tester.pumpAndSettle();
    expect(attempts, 1);
    expect(find.byIcon(Icons.check_rounded), findsNothing);
    expect(find.byKey(flightKey), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

Widget app(
  Widget child, {
  TextDirection direction = TextDirection.ltr,
  bool reducedMotion = false,
}) => MaterialApp(
  theme: AppTheme.dark,
  builder: (context, navigator) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: reducedMotion),
    child: Directionality(
      textDirection: direction,
      child: CartMotionScope(child: navigator!),
    ),
  ),
  home: child,
);

class Harness extends StatelessWidget {
  const Harness(
    this.store,
    this.sourceKey, {
    super.key,
    this.targetVisible = true,
    this.targetOffset = Offset.zero,
    this.showPriorityTarget = false,
    this.sourceInScrolledViewport = false,
    this.fallbackKey,
  });
  final AppStore store;
  final GlobalKey sourceKey;
  final bool targetVisible;
  final Offset targetOffset;
  final bool showPriorityTarget;
  final bool sourceInScrolledViewport;
  final GlobalKey? fallbackKey;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: AnimatedBuilder(
      animation: store,
      builder: (context, _) => Stack(
        children: [
          PositionedDirectional(
            start: 24,
            top: 100,
            width: 120,
            height: 100,
            child: sourceInScrolledViewport
                ? ClipRect(
                    child: SingleChildScrollView(
                      reverse: true,
                      child: Column(
                        children: [
                          SizedBox(
                            key: sourceKey,
                            width: 120,
                            height: 100,
                            child: ProductArtwork(product: mockProducts.first),
                          ),
                          const SizedBox(height: 220),
                        ],
                      ),
                    ),
                  )
                : SizedBox(
                    key: sourceKey,
                    child: ProductArtwork(product: mockProducts.first),
                  ),
          ),
          if (targetVisible)
            PositionedDirectional(
              end: 24,
              bottom: 24,
              child: Transform.translate(
                offset: targetOffset,
                child: CartMotionTarget(
                  count: store.cartItemCount,
                  child: const Icon(
                    Icons.shopping_cart_outlined,
                    key: targetKey,
                    size: 24,
                  ),
                ),
              ),
            ),
          if (showPriorityTarget)
            PositionedDirectional(
              end: 24,
              top: 100,
              child: CartMotionTarget(
                count: store.cartItemCount,
                priority: 10,
                child: const Icon(
                  Icons.shopping_cart_outlined,
                  key: priorityTargetKey,
                  size: 24,
                ),
              ),
            ),
          PositionedDirectional(
            start: 24,
            bottom: 24,
            child: TextButton(
              key: fallbackKey,
              onPressed: () {
                if (!store.addToCart(mockProducts.first)) return;
                CartMotionScope.maybeOf(context)?.flyToCart(
                  sourceContext: context,
                  sourceKey: sourceKey,
                  product: mockProducts.first,
                  fallbackKey: fallbackKey,
                );
              },
              child: const Text('Add'),
            ),
          ),
          PositionedDirectional(
            end: 24,
            top: 24,
            child: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const Scaffold(body: Text('Another page')),
                ),
              ),
              child: const Text('Next'),
            ),
          ),
        ],
      ),
    ),
  );
}

double impact(WidgetTester tester) =>
    tester.widget<Transform>(find.byKey(impactKey)).transform.entry(0, 0);
Badge badge(WidgetTester tester) => tester.widget<Badge>(
  find.descendant(
    of: find.byType(CartMotionTarget),
    matching: find.byType(Badge),
  ),
);
