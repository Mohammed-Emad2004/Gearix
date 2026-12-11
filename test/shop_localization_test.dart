import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/app.dart';
import 'package:hardware_app/data/mock_products.dart';
import 'package:hardware_app/l10n/l10n.dart';
import 'package:hardware_app/navigation/app_routes.dart';
import 'package:hardware_app/screens/checkout/checkout_models.dart';
import 'package:hardware_app/screens/orders/orders_screen.dart';
import 'package:hardware_app/state/app_store.dart';
import 'package:hardware_app/widgets/app_chrome.dart';

void main() {
  for (final language in ['en', 'ar']) {
    for (final theme in [ThemeMode.light, ThemeMode.dark]) {
      for (final size in const [Size(320, 568), Size(1024, 768)]) {
        testWidgets('$language $theme shop routes render at $size', (
          tester,
        ) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final store = AppStore(enablePersistence: false)
            ..setThemeMode(theme)
            ..addToCart(mockProducts.first);
          await store.setLocale(Locale(language));
          addTearDown(store.dispose);
          for (final route in [
            AppRoutes.cart,
            AppRoutes.checkout,
            AppRoutes.orders,
            AppRoutes.orderDetails,
            AppRoutes.orderSuccess,
          ]) {
            await tester.pumpWidget(
              GearixApp(
                key: ValueKey(route),
                store: store,
                initialRoute: route,
              ),
            );
            await tester.pumpAndSettle();
            final context = tester.element(find.byType(GradientHeader));
            expect(
              Directionality.of(context),
              language == 'ar' ? TextDirection.rtl : TextDirection.ltr,
            );
            final l10n = context.l10n;
            final title = switch (route) {
              AppRoutes.cart => l10n.shopCartTitle(1),
              AppRoutes.checkout => l10n.shopCheckout,
              AppRoutes.orders => l10n.shopMyOrders,
              AppRoutes.orderDetails => l10n.shopOrderDetails,
              _ => l10n.shopOrderConfirmed,
            };
            expect(find.text(title), findsOneWidget);
            final productNames = store.products
                .map((product) => product.name)
                .toSet();
            for (final text in tester.widgetList<Text>(find.byType(Text))) {
              if (productNames.contains(text.data)) {
                expect(text.textDirection, TextDirection.ltr);
              }
            }
            expect(tester.takeException(), isNull, reason: '$route $language');
          }
        });
      }
    }
  }

  testWidgets('Arabic shop routes support enlarged text on narrow phones', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final store = AppStore(enablePersistence: false)
      ..addToCart(mockProducts.first);
    await store.setLocale(const Locale('ar'));
    addTearDown(store.dispose);
    for (final route in [
      AppRoutes.cart,
      AppRoutes.checkout,
      AppRoutes.orders,
      AppRoutes.orderDetails,
      AppRoutes.orderSuccess,
    ]) {
      await tester.pumpWidget(
        GearixApp(key: ValueKey(route), store: store, initialRoute: route),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: route);
    }
  });

  for (final display in const [(Size(390, 844), 1.0), (Size(320, 568), 1.6)]) {
    testWidgets(
      'Arabic cart navigates through payment and review without changing prices at $display',
      (tester) async {
        tester.view.physicalSize = display.$1;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = display.$2;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final store = AppStore(enablePersistence: false)
          ..addToCart(mockProducts.first);
        await store.setLocale(const Locale('ar'));
        addTearDown(store.dispose);
        await tester.pumpWidget(
          GearixApp(store: store, initialRoute: AppRoutes.cart),
        );
        await tester.pumpAndSettle();
        var context = tester.element(find.byType(GradientHeader));
        final l10n = context.l10n;
        final subtotal = store.cartSubtotal;
        await tester.scrollUntilVisible(
          find.text(l10n.shopProceedCheckout),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text(l10n.shopProceedCheckout));
        await tester.pumpAndSettle();
        expect(find.text(l10n.shopCheckout), findsOneWidget);
        expect(find.text('القاهرة'), findsOneWidget);
        expect(find.text('القاهرة الجديدة'), findsOneWidget);
        final streetField = find.widgetWithText(
          TextFormField,
          l10n.shopStreetAddress,
        );
        final streetEditor = find.descendant(
          of: streetField,
          matching: find.byType(EditableText),
        );
        final initialStreet = tester.widget<EditableText>(streetEditor);
        expect(initialStreet.textDirection, TextDirection.ltr);
        expect(initialStreet.controller.text, startsWith('12'));
        await tester.ensureVisible(streetField);
        await tester.pumpAndSettle();
        await tester.enterText(streetField, '12 شارع التحرير');
        await tester.pump();
        final arabicStreet = tester.widget<EditableText>(streetEditor);
        expect(arabicStreet.textDirection, TextDirection.rtl);
        expect(arabicStreet.controller.text, '12 شارع التحرير');
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        expect(
          tester.getCenter(find.text(l10n.shopShippingStep)).dx,
          greaterThan(tester.getCenter(find.text(l10n.shopReviewStep)).dx),
        );
        await tester.ensureVisible(find.text(l10n.shopContinuePayment));
        await tester.pumpAndSettle();
        await tester.tap(find.text(l10n.shopContinuePayment));
        await tester.pumpAndSettle();
        expect(find.text(l10n.shopCashDelivery), findsOneWidget);
        for (final method in CheckoutPaymentMethod.values) {
          context = tester.element(find.byType(GradientHeader));
          final label = method.localizedTitle(context);
          await tester.ensureVisible(find.text(label).first);
          await tester.pumpAndSettle();
          await tester.tap(find.text(label).first);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: method.name);
        }
        // The final selected method needs no additional form input.
        await tester.ensureVisible(find.text(l10n.shopReviewOrder));
        await tester.pumpAndSettle();
        await tester.tap(find.text(l10n.shopReviewOrder));
        await tester.pumpAndSettle();
        expect(find.text(l10n.shopOrderReview), findsOneWidget);
        expect(store.cartSubtotal, subtotal);
        expect(store.cartItemCount, 1);
        await tester.ensureVisible(find.text(l10n.shopPlaceOrder));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('checkout validation changes immediately with the app locale', (
    tester,
  ) async {
    final store = AppStore(enablePersistence: false)
      ..addToCart(mockProducts.first);
    addTearDown(store.dispose);
    await tester.pumpWidget(
      GearixApp(store: store, initialRoute: AppRoutes.checkout),
    );
    await tester.pumpAndSettle();
    var context = tester.element(find.byType(GradientHeader));
    final firstName = find.widgetWithText(
      TextFormField,
      context.l10n.shopFirstName,
    );
    await tester.enterText(firstName, '');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(context.l10n.shopContinuePayment));
    await tester.pumpAndSettle();
    await tester.tap(find.text(context.l10n.shopContinuePayment));
    await tester.pumpAndSettle();
    expect(find.text(context.l10n.shopRequired), findsOneWidget);
    await store.setLocale(const Locale('ar'));
    await tester.pumpAndSettle();
    context = tester.element(find.byType(GradientHeader));
    expect(find.text(context.l10n.shopRequired), findsOneWidget);
    expect(Directionality.of(context), TextDirection.rtl);
    expect(tester.takeException(), isNull);
  });

  testWidgets('order metadata translates while preserving unknown user content', (
    tester,
  ) async {
    final store = AppStore(enablePersistence: false);
    await store.setLocale(const Locale('ar'));
    addTearDown(store.dispose);
    await tester.pumpWidget(
      GearixApp(store: store, initialRoute: AppRoutes.orders),
    );
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(GradientHeader));
    expect(
      localizedOrderPayment(context, 'Cash on delivery'),
      context.l10n.shopCashDelivery,
    );
    expect(
      localizedOrderPayment(context, 'Credit card ending in 4242'),
      context.l10n.shopCardEnding('4242'),
    );
    expect(
      localizedOrderPayment(context, 'My custom method'),
      'My custom method',
    );
    final order = OrderModel(
      id: 'local',
      orderNumber: '#GRX-1',
      date: '2026-10-15T12:00:00',
      status: OrderStatus.processing,
      items: const [],
      total: 100,
      shippingAddress: 'My street, New Cairo, Cairo, Egypt',
      shippingCity: 'New Cairo',
      shippingGovernorate: 'Cairo',
      paymentMethod: 'Cash on delivery',
    );
    expect(
      localizedOrderAddress(context, order),
      'My street, ${context.l10n.shopLocationEgypt(localizedPlaceName(context, 'New Cairo'), localizedPlaceName(context, 'Cairo'))}',
    );
    expect(order.shippingAddress, 'My street, New Cairo, Cairo, Egypt');
    expect(
      localizedOrderDate(context, '2026-10-15T12:00:00'),
      localizedOrderDate(context, 'Oct 15, 2026'),
    );
    expect(
      localizedOrderDate(context, 'Special delivery note'),
      'Special delivery note',
    );
    expect(tester.takeException(), isNull);
  });
}
