import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/app.dart';
import 'package:hardware_app/data/mock_products.dart';
import 'package:hardware_app/l10n/generated/app_localizations.dart';
import 'package:hardware_app/l10n/l10n.dart';
import 'package:hardware_app/navigation/app_routes.dart';
import 'package:hardware_app/screens/catalog/product_details_screen.dart';
import 'package:hardware_app/state/app_store.dart';
import 'package:hardware_app/theme/app_theme.dart';
import 'package:hardware_app/widgets/catalog/catalog_filter_sheet.dart';
import 'package:hardware_app/widgets/catalog/catalog_formatters.dart';
import 'package:hardware_app/widgets/catalog/catalog_header.dart';
import 'package:hardware_app/widgets/catalog/product_reviews_section.dart';

void main() {
  setUpAll(() async {
    final loader = FontLoader('GearixSans')
      ..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
    await loader.load();
  });

  for (final language in ['en', 'ar']) {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      for (final size in const [Size(320, 700), Size(1280, 900)]) {
        testWidgets('$language $mode catalog screens render at $size', (
          tester,
        ) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final store = AppStore(enablePersistence: false)
            ..setThemeMode(mode)
            ..toggleFavorite(mockProducts.first);
          await store.setLocale(Locale(language));
          addTearDown(store.dispose);

          for (final route in [
            AppRoutes.products,
            AppRoutes.favorites,
            AppRoutes.deals,
          ]) {
            await tester.pumpWidget(
              GearixApp(
                key: ValueKey(route),
                store: store,
                initialRoute: route,
              ),
            );
            await tester.pumpAndSettle();
            final context = tester.element(find.byType(CatalogHeader));
            expect(
              Directionality.of(context),
              language == 'ar' ? TextDirection.rtl : TextDirection.ltr,
            );
            final title = switch (route) {
              AppRoutes.products => context.l10n.catHardwareCatalog,
              AppRoutes.favorites => context.l10n.catFavorites,
              _ => context.l10n.catSpecialDeals,
            };
            expect(find.text(title), findsOneWidget);
            final renderedModels = tester
                .widgetList<Text>(find.byType(Text))
                .where(
                  (text) => store.products.any(
                    (product) => product.name == text.data,
                  ),
                );
            expect(renderedModels, isNotEmpty);
            expect(
              renderedModels.every(
                (text) => text.textDirection == TextDirection.ltr,
              ),
              isTrue,
            );
            expect(tester.takeException(), isNull, reason: '$route $language');
          }

          await tester.pumpWidget(_productHost(store));
          await tester.pumpAndSettle();
          final context = tester.element(find.byType(ProductDetailsScreen));
          expect(find.text(context.l10n.catOverview), findsOneWidget);
          expect(find.text(context.l10n.catSpecifications), findsOneWidget);
          expect(find.text(context.l10n.catCustomerReviews), findsOneWidget);
          expect(find.text(mockProducts.first.name), findsOneWidget);
          expect(find.text(mockProducts.first.description), findsOneWidget);
          expect(
            tester
                .widget<Text>(find.text(mockProducts.first.name))
                .textDirection,
            TextDirection.ltr,
          );
          expect(
            tester
                .widget<Text>(find.text(mockProducts.first.description))
                .textDirection,
            TextDirection.ltr,
          );
          expect(
            find.text(context.l10n.catSku(isolateLtr(mockProducts.first.id))),
            findsOneWidget,
          );
          for (final label in mockProducts.first.specifications.keys) {
            expect(
              find.text(
                productSpecificationLabel(context, label).toUpperCase(),
              ),
              findsOneWidget,
            );
          }
          for (final value in mockProducts.first.specifications.values) {
            expect(
              tester.widget<Text>(find.text(value).first).textDirection,
              TextDirection.ltr,
            );
          }
          await tester.tap(find.byIcon(Icons.add_shopping_cart_rounded));
          await tester.pumpAndSettle();
          expect(store.quantityFor(mockProducts.first), 1);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  testWidgets(
    'Arabic filter, sort and review form survive a live locale change',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final store = AppStore(enablePersistence: false);
      await store.setLocale(const Locale('ar'));
      addTearDown(store.dispose);
      await tester.pumpWidget(_productHost(store, textScale: 1.4));
      await tester.pumpAndSettle();
      var context = tester.element(find.byType(ProductDetailsScreen));
      await tester.ensureVisible(find.text(context.l10n.catCustomerReviews));
      await tester.pumpAndSettle();
      final sort = find.descendant(
        of: find.byType(ProductReviewsSection),
        matching: find.byWidgetPredicate((widget) => widget is DropdownButton),
      );
      await tester.ensureVisible(sort);
      await tester.pumpAndSettle();
      await tester.tap(sort);
      await tester.pumpAndSettle();
      await tester.tap(find.text(context.l10n.catLowest).last);
      await tester.pumpAndSettle();
      await store.setLocale(const Locale('en'));
      await tester.pumpAndSettle();
      expect(find.text('Lowest'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await store.setLocale(const Locale('ar'));
      await tester.pumpAndSettle();
      context = tester.element(find.byType(ProductDetailsScreen));
      await tester.ensureVisible(find.text(context.l10n.catWriteReview));
      await tester.pumpAndSettle();
      await tester.tap(find.text(context.l10n.catWriteReview));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '');
      await tester.ensureVisible(find.text(context.l10n.catPublishReview));
      await tester.pumpAndSettle();
      await tester.tap(find.text(context.l10n.catPublishReview));
      await tester.pumpAndSettle();
      expect(find.text(context.l10n.catNameRequired), findsOneWidget);
      expect(find.text(context.l10n.catHeadlineRequired), findsOneWidget);
      expect(find.text(context.l10n.catCommentRequired), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Arabic category filters preserve products and formatted amounts',
    (tester) async {
      final store = AppStore(enablePersistence: false);
      await store.setLocale(const Locale('ar'));
      addTearDown(store.dispose);
      await tester.pumpWidget(
        MaterialApp(
          locale: store.locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: AppTheme.light,
          home: Scaffold(body: CatalogFilterSheet(store: store)),
        ),
      );
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(CatalogFilterSheet));
      expect(find.text(context.l10n.catLaptops), findsOneWidget);
      await tester.tap(find.text(context.l10n.catLaptops));
      await tester.pumpAndSettle();
      expect(
        store.filteredProducts.every(
          (p) => p.category == mockProducts.first.category,
        ),
        isTrue,
      );
      expect(store.products.first.price, mockProducts.first.price);
      expect(formatEgp(87999), 'EGP 87,999');
      expect(formatEgp(87999, context: context), contains('ج.م.'));
      expect(formatReviewDate(context, 'Oct 10, 2026'), isNot(contains('Oct')));
      expect(tester.takeException(), isNull);
    },
  );
}

Widget _productHost(AppStore store, {double textScale = 1}) => AnimatedBuilder(
  animation: store,
  builder: (context, _) => MaterialApp(
    key: const ValueKey('localized-product-host'),
    locale: store.locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: AppTheme.light,
    darkTheme: AppTheme.dark,
    themeMode: store.themeMode,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: ProductDetailsScreen(product: mockProducts.first, store: store),
  ),
);
