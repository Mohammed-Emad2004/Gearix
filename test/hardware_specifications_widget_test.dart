import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/data/dto/product_dto.dart';
import 'package:hardware_app/l10n/generated/app_localizations.dart';
import 'package:hardware_app/models/product.dart';
import 'package:hardware_app/screens/catalog/product_details_screen.dart';
import 'package:hardware_app/state/app_store.dart';
import 'package:hardware_app/theme/app_theme.dart';
import 'package:hardware_app/widgets/catalog/product_artwork.dart';

Product _product({
  required int id,
  required String name,
  required String description,
  required int categoryId,
}) => ProductDto.fromJson({
  'id': id,
  'name': name,
  'price': 4500.0,
  'description': description,
  'stockQuantity': 5,
  'categoryId': categoryId,
}).toProduct();

Widget _screen(
  Product product,
  AppStore store, {
  Locale locale = const Locale('en'),
}) => MaterialApp(
  locale: locale,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  theme: AppTheme.dark,
  home: ProductDetailsScreen(product: product, store: store),
);

void main() {
  testWidgets('CPU details show only the category specifications available', (
    tester,
  ) async {
    final product = _product(
      id: 6,
      categoryId: 1,
      name: 'Intel Core i5-12400F',
      description: '6 cores, 12 threads, LGA1700 socket.',
    );
    final store = AppStore(products: [product], enablePersistence: false);
    addTearDown(store.dispose);
    await tester.pumpWidget(_screen(product, store));
    await tester.pumpAndSettle();

    expect(find.text('Processor'), findsOneWidget);
    expect(find.text('Processor specifications'), findsOneWidget);
    expect(find.text('CORES'), findsOneWidget);
    expect(find.text('6'), findsWidgets);
    expect(find.text('THREADS'), findsOneWidget);
    expect(find.text('LGA1700'), findsOneWidget);
    expect(find.text('Front View'), findsNothing);
    expect(find.text('Isometric'), findsNothing);
    expect(find.text('Ports & I/O'), findsNothing);
    expect(find.byType(ProductArtwork), findsOneWidget);
    await tester.tap(find.byTooltip('Add to favorites'));
    await tester.pumpAndSettle();
    expect(store.isFavorite(product), isTrue);
    await tester.ensureVisible(find.byIcon(Icons.add_shopping_cart_rounded));
    await tester.tap(find.byIcon(Icons.add_shopping_cart_rounded));
    await tester.pumpAndSettle();
    expect(store.quantityFor(product), 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'related equipment stays in the same family and opens its product',
    (tester) async {
      tester.view.physicalSize = const Size(390, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final cpu = _product(
        id: 1,
        categoryId: 1,
        name: 'AMD Ryzen 5 5600',
        description: '6 cores, 12 threads, AM4 socket.',
      );
      final otherCpu = _product(
        id: 2,
        categoryId: 1,
        name: 'AMD Ryzen 5 5600X',
        description: '6 cores, 12 threads, AM4 socket.',
      );
      final gpu = _product(
        id: 9,
        categoryId: 2,
        name: 'AMD Radeon RX 7600 8GB',
        description: '8GB GDDR6 VRAM.',
      );
      final store = AppStore(
        products: [cpu, otherCpu, gpu],
        enablePersistence: false,
      );
      addTearDown(store.dispose);
      await tester.pumpWidget(_screen(cpu, store));
      await tester.pumpAndSettle();
      expect(find.text('AMD Ryzen 5 5600X'), findsOneWidget);
      expect(find.text('AMD Radeon RX 7600 8GB'), findsNothing);
      final relatedName = find.text('AMD Ryzen 5 5600X');
      await tester.tap(
        find.ancestor(of: relatedName, matching: find.byType(InkWell)).first,
      );
      await tester.pumpAndSettle();
      expect(find.byType(ProductDetailsScreen), findsOneWidget);
      expect(find.text('AMD Ryzen 5 5600X'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'unknown category uses generic artwork without an empty specs heading',
    (tester) async {
      final product = _product(
        id: 90,
        categoryId: 99,
        name: 'Unclassified component',
        description: 'No technical properties supplied.',
      );
      final store = AppStore(products: [product], enablePersistence: false);
      addTearDown(store.dispose);
      await tester.pumpWidget(_screen(product, store));
      await tester.pumpAndSettle();

      expect(product.visual, ProductVisual.genericHardware);
      expect(find.text('Technical Specifications'), findsNothing);
      expect(find.text('Hardware'), findsOneWidget);
      expect(find.byType(ProductArtwork), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('specification labels localize and remain readable in RTL', (
    tester,
  ) async {
    final product = _product(
      id: 1,
      categoryId: 1,
      name: 'AMD Ryzen 5 5600',
      description: '6 cores, 12 threads, Zen 3 architecture, AM4 socket.',
    );
    final store = AppStore(products: [product], enablePersistence: false);
    addTearDown(store.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.rtl,
        child: _screen(product, store, locale: const Locale('ar')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('مواصفات المعالج'), findsOneWidget);
    expect(find.text('الأنوية'), findsOneWidget);
    expect(find.text('AM4'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
