import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/app.dart';
import 'package:hardware_app/data/mock_products.dart';
import 'package:hardware_app/l10n/generated/app_localizations.dart';
import 'package:hardware_app/navigation/app_routes.dart';
import 'package:hardware_app/state/app_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  setUpAll(() async {
    await (FontLoader(
      'GearixArabic',
    )..addFont(rootBundle.load('assets/fonts/NotoSansArabic.ttf'))).load();
    await (FontLoader(
      'GearixSans',
    )..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'))).load();
  });

  test('every English resource has a complete Arabic translation', () {
    Map<String, dynamic> messages(String locale) =>
        jsonDecode(File('lib/l10n/app_$locale.arb').readAsStringSync())
            as Map<String, dynamic>;
    final en = messages('en');
    final ar = messages('ar');
    final keys = en.keys.where((key) => !key.startsWith('@')).toSet();
    expect(ar.keys.where((key) => !key.startsWith('@')).toSet(), keys);
    for (final key in keys) {
      expect(ar[key], isNotEmpty, reason: 'Missing Arabic for $key');
    }
  });

  test(
    'locale persists independently of theme and System removes override',
    () async {
      final store = AppStore();
      await store.hydrated;
      store.setThemeMode(ThemeMode.dark);
      await store.setLocale(const Locale('ar', 'EG'));
      final restarted = AppStore();
      await restarted.hydrated;
      expect(restarted.locale, const Locale('ar'));
      expect(restarted.themeMode, ThemeMode.dark);
      await restarted.setLocale(const Locale('en'));
      expect(restarted.themeMode, ThemeMode.dark);
      final englishRestart = AppStore();
      await englishRestart.hydrated;
      expect(englishRestart.locale, const Locale('en'));
      await englishRestart.setLocale(null);
      final systemRestart = AppStore();
      await systemRestart.hydrated;
      expect(systemRestart.locale, isNull);
      expect(systemRestart.themeMode, ThemeMode.dark);
      for (final item in [store, restarted, englishRestart, systemRestart]) {
        item.dispose();
      }
    },
  );

  testWidgets('saved Arabic is restored before displaying routed UI', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'gearix_locale_v1': 'ar',
      'gearix_theme_mode_v1': 'dark',
      'gearix_onboarding_completed_v1': true,
    });
    final store = AppStore();
    addTearDown(store.dispose);
    await tester.pumpWidget(
      GearixApp(store: store, initialRoute: AppRoutes.settings),
    );
    expect(find.text('Settings'), findsNothing);
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(Scaffold).first);
    expect(Localizations.localeOf(context), const Locale('ar'));
    expect(Directionality.of(context), TextDirection.rtl);
    expect(Theme.of(context).brightness, Brightness.dark);
    expect(
      find.text(AppLocalizations.of(context)!.acctSettings),
      findsOneWidget,
    );
    expect(find.text('Settings'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'System follows device locale and unsupported languages use English',
    (tester) async {
      tester.platformDispatcher.localesTestValue = [const Locale('ar', 'EG')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      final store = AppStore(enablePersistence: false);
      addTearDown(store.dispose);
      await tester.pumpWidget(
        GearixApp(store: store, initialRoute: AppRoutes.settings),
      );
      await tester.pumpAndSettle();
      BuildContext context() => tester.element(find.byType(Scaffold).first);
      expect(Directionality.of(context()), TextDirection.rtl);
      expect(store.locale, isNull);
      tester.platformDispatcher.localesTestValue = [const Locale('fr')];
      await tester.pumpAndSettle();
      expect(Directionality.of(context()), TextDirection.ltr);
      expect(find.text('Settings'), findsOneWidget);
      expect(store.locale, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  test('Arabic category search preserves actual product data', () {
    final store = AppStore(enablePersistence: false);
    final ar = lookupAppLocalizations(const Locale('ar'));
    store.setSearchQuery(ar.catLaptops);
    expect(store.filteredProducts, isNotEmpty);
    expect(
      store.filteredProducts.every(
        (p) => p.category == mockProducts.first.category,
      ),
      isTrue,
    );
    expect(store.products.first.name, mockProducts.first.name);
    store.dispose();
  });

  testWidgets(
    'changing language preserves checkout step and navigation stack',
    (tester) async {
      final store = AppStore(enablePersistence: false)
        ..addToCart(mockProducts.first);
      addTearDown(store.dispose);
      await tester.pumpWidget(
        GearixApp(store: store, initialRoute: AppRoutes.home),
      );
      await tester.pumpAndSettle();
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.pushNamed(AppRoutes.checkout);
      await tester.pumpAndSettle();
      final english = lookupAppLocalizations(const Locale('en'));
      await tester.ensureVisible(find.text(english.shopContinuePayment));
      await tester.pumpAndSettle();
      await tester.tap(find.text(english.shopContinuePayment));
      await tester.pumpAndSettle();
      final subtotal = store.cartSubtotal;
      await store.setLocale(const Locale('ar'));
      await tester.pumpAndSettle();
      final arabic = lookupAppLocalizations(const Locale('ar'));
      expect(find.text(arabic.shopPaymentMethod), findsOneWidget);
      expect(navigator.canPop(), isTrue);
      expect(store.cartSubtotal, subtotal);
      expect(store.cartItemCount, 1);
      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.text(arabic.homeCategories), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  const routes = [
    AppRoutes.splash,
    AppRoutes.onboarding,
    AppRoutes.signIn,
    AppRoutes.signUp,
    AppRoutes.forgotPassword,
    AppRoutes.verifyCode,
    AppRoutes.resetPassword,
    AppRoutes.home,
    AppRoutes.products,
    AppRoutes.favorites,
    AppRoutes.cart,
    AppRoutes.checkout,
    AppRoutes.orderSuccess,
    AppRoutes.deals,
    AppRoutes.account,
    AppRoutes.profile,
    AppRoutes.orders,
    AppRoutes.orderDetails,
    AppRoutes.addresses,
    AppRoutes.settings,
    AppRoutes.about,
    AppRoutes.contact,
    '/collection',
  ];
  for (final language in ['ar', 'en']) {
    for (final theme in [ThemeMode.light, ThemeMode.dark]) {
      for (final size in const [
        Size(320, 568),
        Size(390, 844),
        Size(844, 390),
        Size(1024, 768),
        Size(1440, 900),
      ]) {
        testWidgets('all routes render $language ${theme.name} at $size', (
          tester,
        ) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          tester.view.padding = const FakeViewPadding(top: 24, bottom: 20);
          addTearDown(tester.view.reset);
          for (final route in routes) {
            final store = AppStore(enablePersistence: false)
              ..setThemeMode(theme)
              ..addToCart(mockProducts.first);
            await store.setLocale(Locale(language));
            await tester.pumpWidget(
              GearixApp(key: UniqueKey(), store: store, initialRoute: route),
            );
            await tester.pumpAndSettle();
            if (route == AppRoutes.home) {
              await tester.drag(
                find.byType(CustomScrollView),
                const Offset(0, -1200),
              );
              await tester.pumpAndSettle();
            }
            final context = tester.element(find.byType(Scaffold).first);
            expect(
              Directionality.of(context),
              language == 'ar' ? TextDirection.rtl : TextDirection.ltr,
            );
            expect(Localizations.localeOf(context).languageCode, language);
            expect(
              tester.takeException(),
              isNull,
              reason: '$route $language $theme $size',
            );
            await tester.pumpWidget(const SizedBox.shrink());
            store.dispose();
          }
        });
      }
    }
  }

  testWidgets('Arabic core layouts accommodate larger text on a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final store = AppStore(enablePersistence: false);
    await store.setLocale(const Locale('ar'));
    addTearDown(store.dispose);
    for (final route in [
      AppRoutes.onboarding,
      AppRoutes.home,
      AppRoutes.settings,
      AppRoutes.account,
    ]) {
      await tester.pumpWidget(
        GearixApp(key: UniqueKey(), store: store, initialRoute: route),
      );
      await tester.pumpAndSettle();
      if (route == AppRoutes.home) {
        final arabic = lookupAppLocalizations(const Locale('ar'));
        await tester.scrollUntilVisible(
          find.text(arabic.homeLaptops),
          160,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        for (final label in [
          arabic.homeLaptops,
          arabic.homeDesktops,
          arabic.homeComponents,
          arabic.homeAccessories,
        ]) {
          final paragraph = tester.renderObject<RenderParagraph>(
            find.text(label),
          );
          expect(paragraph.didExceedMaxLines, isFalse, reason: label);
        }
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull, reason: route);
    }
  });
}
