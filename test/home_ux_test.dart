import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/app.dart';
import 'package:hardware_app/l10n/generated/app_localizations.dart';
import 'package:hardware_app/l10n/l10n.dart';
import 'package:hardware_app/models/product.dart';
import 'package:hardware_app/navigation/app_routes.dart';
import 'package:hardware_app/screens/home/home_screen.dart';
import 'package:hardware_app/screens/catalog/catalog_screen.dart';
import 'package:hardware_app/state/app_store.dart';
import 'package:hardware_app/theme/app_theme.dart';

void main() {
  for (final direction in TextDirection.values) {
    testWidgets(
      'promotion controls have touch targets and directional keyboard paging in $direction',
      (tester) async {
        _phone(tester);
        final store = AppStore(enablePersistence: false);
        addTearDown(store.dispose);
        await tester.pumpWidget(_home(store, direction: direction));
        await tester.pumpAndSettle();
        final selector = find.byKey(const ValueKey('home-promo-page-1'));
        expect(tester.getSize(selector), const Size(44, 44));
        await tester.tap(selector);
        await tester.pumpAndSettle();
        expect(
          tester.widget<PageView>(find.byType(PageView)).controller!.page,
          closeTo(1, .01),
        );
        final focus = tester
            .widget<Focus>(find.byKey(const ValueKey('home-promo-carousel')))
            .focusNode!;
        focus.requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(
          direction == TextDirection.rtl
              ? LogicalKeyboardKey.arrowLeft
              : LogicalKeyboardKey.arrowRight,
        );
        await tester.pumpAndSettle();
        expect(
          tester.widget<PageView>(find.byType(PageView)).controller!.page,
          closeTo(2, .01),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'reduced motion promotion selection jumps directly to its destination',
    (tester) async {
      _phone(tester);
      final store = AppStore(enablePersistence: false);
      addTearDown(store.dispose);
      await tester.pumpWidget(_home(store, reducedMotion: true));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('home-promo-page-2')));
      await tester.pump();
      expect(
        tester.widget<PageView>(find.byType(PageView)).controller!.page,
        2,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'deals rail offers real next/previous paging without changing products',
    (tester) async {
      _phone(tester);
      final store = AppStore(enablePersistence: false);
      addTearDown(store.dispose);
      await tester.pumpWidget(_home(store));
      await tester.pumpAndSettle();
      final next = find.byKey(const ValueKey('home-deals-next'));
      await tester.ensureVisible(next);
      await tester.pumpAndSettle();
      final list = tester.widget<ListView>(
        find.byKey(const ValueKey('home-deals-list')),
      );
      expect(list.controller!.offset, 0);
      expect(
        tester
            .widget<IconButton>(
              find.byKey(const ValueKey('home-deals-previous')),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(list.controller!.offset, greaterThan(0));
      expect(store.cartItemCount, 0);
      await tester.tap(find.byKey(const ValueKey('home-deals-previous')));
      await tester.pumpAndSettle();
      expect(list.controller!.offset, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'collection category shortcuts open the matching catalog category',
    (tester) async {
      _phone(tester);
      final store = AppStore(enablePersistence: false);
      addTearDown(store.dispose);
      await tester.pumpWidget(
        GearixApp(store: store, initialRoute: '/collection'),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Components'));
      await tester.tap(find.text('Components'));
      await tester.pumpAndSettle();
      expect(store.selectedCategory, ProductCategory.components);
      expect(find.byType(CatalogScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'home categories keep their selected destination after catalog initialization',
    (tester) async {
      _phone(tester);
      final store = AppStore(enablePersistence: false);
      addTearDown(store.dispose);
      await tester.pumpWidget(
        GearixApp(store: store, initialRoute: AppRoutes.home),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Laptops'));
      await tester.tap(find.text('Laptops'));
      await tester.pumpAndSettle();
      expect(store.selectedCategory, ProductCategory.laptops);
      expect(find.byType(CatalogScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('home search opens a catalog field ready to type', (
    tester,
  ) async {
    _phone(tester);
    final store = AppStore(enablePersistence: false);
    addTearDown(store.dispose);
    await tester.pumpWidget(
      GearixApp(store: store, initialRoute: AppRoutes.home),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Search laptops, PCs, components...'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('deal spotlight discount reflects the selected category', (
    tester,
  ) async {
    _phone(tester);
    final store = AppStore(enablePersistence: false);
    addTearDown(store.dispose);
    await tester.pumpWidget(
      GearixApp(store: store, initialRoute: AppRoutes.deals),
    );
    await tester.pumpAndSettle();
    final components = find.text('Components');
    await tester.ensureVisible(components);
    await tester.tap(components);
    await tester.pumpAndSettle();
    final context = tester.element(components);
    expect(find.text(context.l10n.catSaveUpTo(7)), findsOneWidget);
    expect(find.text(context.l10n.catSaveUpTo(30)), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

Widget _home(
  AppStore store, {
  TextDirection direction = TextDirection.ltr,
  bool reducedMotion = false,
}) => MaterialApp(
  theme: AppTheme.dark,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: reducedMotion),
    child: Directionality(textDirection: direction, child: child!),
  ),
  home: HomeScreen(store: store),
);

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}
