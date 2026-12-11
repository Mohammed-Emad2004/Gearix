import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/app.dart';
import 'package:hardware_app/data/mock_products.dart';
import 'package:hardware_app/models/product.dart';
import 'package:hardware_app/navigation/app_routes.dart';
import 'package:hardware_app/screens/catalog/product_details_screen.dart';
import 'package:hardware_app/state/app_store.dart';
import 'package:hardware_app/theme/app_theme.dart';
import 'package:hardware_app/widgets/catalog/catalog_filter_sheet.dart';
import 'package:hardware_app/widgets/catalog/catalog_product_grid.dart';
import 'package:hardware_app/widgets/catalog/catalog_search_bar.dart';
import 'package:hardware_app/widgets/catalog/product_card.dart';

void main() {
  testWidgets(
    'search follows controller edits and Escape clears before leaving focus',
    (tester) async {
      final controller = TextEditingController();
      final changes = <String>[];
      await tester.pumpWidget(
        _host(
          CatalogSearchBar(
            controller: controller,
            onChanged: changes.add,
            onFilterPressed: () {},
          ),
        ),
      );
      controller.text = 'RTX';
      await tester.pumpAndSettle();
      expect(find.byTooltip('Clear search'), findsOneWidget);
      expect(
        tester.getSize(find.byTooltip('Clear search')).shortestSide,
        greaterThanOrEqualTo(44),
      );
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(controller.text, isEmpty);
      expect(changes, ['']);
      expect(
        tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
        isTrue,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
        isFalse,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );

  testWidgets(
    'search detaches replaced controllers and the clear slot keeps field geometry stable',
    (tester) async {
      final first = TextEditingController();
      final second = TextEditingController(text: 'processor');
      Widget search(TextEditingController controller) => _host(
        CatalogSearchBar(
          controller: controller,
          onChanged: (_) {},
          onFilterPressed: () {},
        ),
      );
      await tester.pumpWidget(search(first));
      final before = tester.getRect(find.byType(TextField));
      first.text = 'GPU';
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byType(TextField)), before);
      await tester.pumpWidget(search(second));
      await tester.pumpAndSettle();
      first.dispose();
      second.clear();
      await tester.pumpAndSettle();
      expect(find.byTooltip('Clear search'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      second.dispose();
    },
  );

  testWidgets(
    'rapid result updates keep one live grid and product Heroes stay unique',
    (tester) async {
      _setSize(tester, const Size(1440, 1000));
      final store = AppStore(enablePersistence: false);
      addTearDown(store.dispose);
      await tester.pumpWidget(
        GearixApp(store: store, initialRoute: AppRoutes.products),
      );
      await tester.pumpAndSettle();
      store.setSearchQuery('MSI');
      await tester.pump(const Duration(milliseconds: 30));
      store.setSearchQuery('ASUS');
      await tester.pump(const Duration(milliseconds: 30));
      expect(find.byType(GridView), findsOneWidget);
      final tags = tester
          .widgetList<Hero>(find.byType(Hero))
          .map((hero) => hero.tag)
          .toList();
      expect(tags.toSet(), hasLength(tags.length));
      final product = store.filteredProducts.first;
      await tester.tap(find.text(product.name).first);
      await tester.pumpAndSettle();
      expect(find.byType(ProductDetailsScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'unchanged products retain card state when the result set changes',
    (tester) async {
      _setSize(tester, const Size(1280, 800));
      var products = mockProducts.take(5).toList();
      late StateSetter refresh;
      await tester.pumpWidget(
        _host(
          StatefulBuilder(
            builder: (context, setState) {
              refresh = setState;
              return CatalogProductGrid(
                products: products,
                isFavorite: (_) => false,
                onFavoritePressed: (_) {},
                onAddToCart: (_) => false,
                onProductPressed: (_) {},
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      final before = tester.state(find.byKey(ValueKey(mockProducts.first.id)));
      refresh(() => products = products.take(4).toList());
      await tester.pump();
      expect(
        tester.state(find.byKey(ValueKey(mockProducts.first.id))),
        same(before),
      );
      expect(find.byType(GridView), findsOneWidget);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('wishlist removal preserves the current scroll position', (
    tester,
  ) async {
    _setSize(tester, const Size(390, 844));
    final store = AppStore(enablePersistence: false);
    addTearDown(store.dispose);
    for (final product in mockProducts) {
      store.toggleFavorite(product);
    }
    await tester.pumpWidget(
      GearixApp(store: store, initialRoute: AppRoutes.favorites),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(GridView), const Offset(0, -600));
    await tester.pumpAndSettle();
    final controller = tester
        .widget<GridView>(find.byType(GridView))
        .controller!;
    final before = controller.offset;
    expect(before, greaterThan(100));
    store.toggleFavorite(mockProducts.first);
    await tester.pumpAndSettle();
    expect(controller.offset, before);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reset updates the visible sort selection along with the store', (
    tester,
  ) async {
    final store = AppStore(enablePersistence: false)
      ..setSort(ProductSort.priceHighToLow);
    addTearDown(store.dispose);
    await tester.pumpWidget(_host(CatalogFilterSheet(store: store)));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<DropdownButton<ProductSort>>(
            find.byType(DropdownButton<ProductSort>),
          )
          .value,
      ProductSort.priceHighToLow,
    );
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(store.selectedSort, ProductSort.featured);
    expect(
      tester
          .widget<DropdownButton<ProductSort>>(
            find.byType(DropdownButton<ProductSort>),
          )
          .value,
      ProductSort.featured,
    );
  });

  testWidgets(
    'empty search has a working recovery action and preserves catalog data',
    (tester) async {
      final store = AppStore(enablePersistence: false);
      addTearDown(store.dispose);
      await tester.pumpWidget(
        GearixApp(store: store, initialRoute: AppRoutes.products),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'no-such-gear-123');
      await tester.pumpAndSettle();
      expect(find.text('No products found'), findsOneWidget);
      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();
      expect(store.searchQuery, isEmpty);
      expect(store.products, hasLength(mockProducts.length));
      expect(find.byType(ProductCard), findsWidgets);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
    },
  );

  testWidgets(
    'favorite and purchase targets remain touchable with state-driven feedback',
    (tester) async {
      _setSize(tester, const Size(390, 844));
      final store = AppStore(enablePersistence: false);
      addTearDown(store.dispose);
      await tester.pumpWidget(
        GearixApp(store: store, initialRoute: AppRoutes.products),
      );
      await tester.pumpAndSettle();
      final card = find.byType(ProductCard).first;
      final product = tester.widget<ProductCard>(card).product;
      final favorite = find.descendant(
        of: card,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              widget.properties.label == 'Add to favorites',
        ),
      );
      expect(tester.getSize(favorite).shortestSide, greaterThanOrEqualTo(44));
      await tester.tap(favorite);
      await tester.pumpAndSettle();
      expect(store.isFavorite(product), isTrue);
      expect(
        find.descendant(
          of: card,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Semantics && widget.properties.toggled == true,
          ),
        ),
        findsOneWidget,
      );
      final add = find
          .descendant(of: card, matching: find.byType(InkWell))
          .last;
      expect(tester.getSize(add).height, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
    },
  );
}

Widget _host(Widget child) => MaterialApp(
  theme: AppTheme.dark,
  home: Scaffold(body: child),
);

void _setSize(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}
