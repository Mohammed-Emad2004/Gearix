import 'dart:ui' show PointerDeviceKind;

import 'package:material_ui/material_ui.dart';

import 'models/product.dart';
import 'l10n/generated/app_localizations.dart';
import 'navigation/app_routes.dart';
import 'screens/account/about_screen.dart';
import 'screens/account/account_screen.dart';
import 'screens/account/addresses_screen.dart';
import 'screens/account/contact_screen.dart';
import 'screens/account/profile_screen.dart';
import 'screens/account/settings_screen.dart';
import 'screens/auth/auth_screens.dart';
import 'screens/cart/cart_screens.dart';
import 'screens/catalog/catalog_screen.dart';
import 'screens/catalog/favorites_screen.dart';
import 'screens/catalog/product_details_screen.dart';
import 'screens/checkout/checkout_screen.dart';
import 'screens/checkout/stripe_return_screen.dart';
import 'screens/deals/deals_screen.dart';
import 'screens/hardware_collection_screen.dart';
import 'screens/home/home_screen.dart';
import 'screens/orders/order_details_screen.dart';
import 'screens/orders/orders_screen.dart';
import 'screens/admin/admin_dashboard_screen.dart';
import 'screens/orders/order_presentation.dart';
import 'screens/splash_screen.dart';
import 'screens/welcome_screen.dart';
import 'state/app_store.dart';
import 'theme/app_theme.dart';
import 'theme/design_tokens.dart';
import 'widgets/cart_motion.dart';
import 'widgets/gearix_motion.dart';

class GearixApp extends StatefulWidget {
  const GearixApp({
    super.key,
    this.store,
    this.initialRoute,
    this.showSplash = false,
  });

  final AppStore? store;
  final String? initialRoute;
  final bool showSplash;

  @override
  State<GearixApp> createState() => _GearixAppState();
}

class _GearixAppState extends State<GearixApp> {
  late final AppStore _store;
  bool _hydrated = false;
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    _store = widget.store ?? AppStore();
    _hydrated = _store.isHydrated;
    if (!_hydrated) {
      _store.hydrated.then((_) {
        if (mounted) setState(() => _hydrated = true);
      });
    }
  }

  Route<dynamic> _generateRoute(RouteSettings settings) {
    final reduceMotion =
        _navigatorKey.currentContext?.reduceMotion ??
        WidgetsBinding
            .instance
            .platformDispatcher
            .accessibilityFeatures
            .disableAnimations;

    Widget buildScreen(BuildContext routeContext) {
      void openCart() => _navigatorKey.currentState?.pushNamed(AppRoutes.cart);

      final routeName = AppRoutes.normalizeBrowserRoute(settings.name);
      switch (routeName.split('?').first) {
        case AppRoutes.checkoutSuccess:
          return StripeReturnScreen.success(routeName, store: _store);
        case AppRoutes.checkoutCancel:
          return StripeReturnScreen.cancel(store: _store);
      }
      switch (settings.name) {
        case AppRoutes.splash:
          return SplashScreen(
            nextRoute: _store.isAuthenticated
                ? AppRoutes.home
                : _store.onboardingCompleted
                ? AppRoutes.signIn
                : AppRoutes.onboarding,
            themeMode: _store.themeMode,
          );
        case AppRoutes.onboarding:
          return _store.isAuthenticated
              ? HomeScreen(store: _store)
              : _store.onboardingCompleted
              ? SignInScreen(store: _store)
              : WelcomeScreen(onCompleted: _store.completeOnboarding);
        case AppRoutes.signIn:
          return SignInScreen(store: _store);
        case AppRoutes.signUp:
          return SignUpScreen(store: _store);
        case AppRoutes.forgotPassword:
          return const ForgotPasswordScreen();
        case AppRoutes.verifyCode:
          return VerificationScreen(destination: settings.arguments as String?);
        case AppRoutes.resetPassword:
          return const ResetPasswordScreen();
        case AppRoutes.home:
          return HomeScreen(store: _store);
        case AppRoutes.products:
          return CatalogScreen(
            store: _store,
            onCartRequested: openCart,
            autofocusSearch: settings.arguments == 'search',
            initialCategory: settings.arguments is ProductCategory
                ? settings.arguments as ProductCategory
                : null,
          );
        case AppRoutes.favorites:
          return FavoritesScreen(store: _store, onCartRequested: openCart);
        case AppRoutes.productDetails:
          final product = settings.arguments;
          if (product is! Product) {
            return CatalogScreen(store: _store, onCartRequested: openCart);
          }
          return ProductDetailsScreen(
            product: product,
            store: _store,
            onCartRequested: openCart,
          );
        case AppRoutes.cart:
          return CartScreen(store: _store);
        case AppRoutes.checkout:
          return CheckoutScreen(store: _store);
        case AppRoutes.orderSuccess:
          return StripeReturnScreen.success('', store: _store);
        case AppRoutes.deals:
          return DealsScreen(store: _store);
        case AppRoutes.account:
          return AccountScreen(store: _store);
        case AppRoutes.profile:
          return const ProfileScreen();
        case AppRoutes.orders:
          return OrdersScreen(store: _store);
        case AppRoutes.adminDashboard:
          return AdminDashboardScreen(store: _store, initialTab: 0);
        case AppRoutes.adminOrders:
          return AdminDashboardScreen(store: _store, initialTab: 1);
        case AppRoutes.orderDetails:
          return OrderDetailsScreen(
            store: _store,
            selection: settings.arguments as OrderSelection?,
          );
        case AppRoutes.addresses:
          return AddressesScreen(store: _store);
        case AppRoutes.settings:
          return SettingsScreen(store: _store);
        case AppRoutes.about:
          return const AboutScreen();
        case AppRoutes.contact:
          return const ContactScreen();
        default:
          return HardwareCollectionScreen(store: _store);
      }
    }

    final mainDestination = const {
      AppRoutes.home,
      AppRoutes.products,
      AppRoutes.deals,
      AppRoutes.cart,
      AppRoutes.account,
    }.contains(AppRoutes.normalizeBrowserRoute(settings.name));
    return PageRouteBuilder<dynamic>(
      settings: settings,
      pageBuilder: (routeContext, animation, secondaryAnimation) =>
          buildScreen(routeContext),
      transitionDuration: reduceMotion
          ? Duration.zero
          : mainDestination
          ? GearixMotion.hover
          : GearixMotion.standard,
      reverseTransitionDuration: reduceMotion
          ? Duration.zero
          : GearixMotion.quick,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        return GearixPageTransition(
          animation: animation,
          slide: !mainDestination,
          child: child,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _store,
      builder: (context, _) {
        if (!_hydrated) {
          final dark =
              _store.themeMode == ThemeMode.dark ||
              (_store.themeMode == ThemeMode.system &&
                  WidgetsBinding
                          .instance
                          .platformDispatcher
                          .platformBrightness ==
                      Brightness.dark);
          return ColoredBox(
            color: dark ? const Color(0xFF070B14) : const Color(0xFFF8FAFD),
          );
        }
        final initial =
            widget.initialRoute ??
            (widget.showSplash
                ? AppRoutes.splash
                : _store.isAuthenticated
                ? (_store.canAccessAdminDashboard
                      ? AppRoutes.adminDashboard
                      : AppRoutes.home)
                : _store.onboardingCompleted
                ? AppRoutes.signIn
                : AppRoutes.onboarding);
        return MaterialApp(
          title: 'Gearix',
          debugShowCheckedModeBanner: false,
          navigatorKey: _navigatorKey,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: _store.themeMode,
          locale: _store.locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          localeResolutionCallback: (locale, supported) =>
              locale?.languageCode == 'ar'
              ? const Locale('ar')
              : const Locale('en'),
          builder: (context, child) {
            final theme = Theme.of(context);
            return Theme(
              data: Localizations.localeOf(context).languageCode == 'ar'
                  ? theme.copyWith(
                      textTheme: theme.textTheme.apply(
                        fontFamily: 'GearixArabic',
                      ),
                      primaryTextTheme: theme.primaryTextTheme.apply(
                        fontFamily: 'GearixArabic',
                      ),
                    )
                  : theme,
              child: CartMotionScope(child: child!),
            );
          },
          themeAnimationDuration: GearixMotion.expressive,
          themeAnimationCurve: GearixMotion.emphasized,
          scrollBehavior: const _GearixScrollBehavior(),
          initialRoute: initial,
          // Keep direct web routes, without an unseen onboarding route below
          // every initial screen (Navigator's default initial-route behavior).
          onGenerateInitialRoutes: (name) => [
            _generateRoute(RouteSettings(name: name)),
          ],
          onGenerateRoute: _generateRoute,
        );
      },
    );
  }
}

class _GearixScrollBehavior extends MaterialScrollBehavior {
  const _GearixScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    ...super.dragDevices,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
  };
}
