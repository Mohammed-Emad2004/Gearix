import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/app.dart';
import 'package:hardware_app/navigation/app_routes.dart';
import 'package:hardware_app/screens/auth/auth_screens.dart';
import 'package:hardware_app/screens/catalog/catalog_screen.dart';
import 'package:hardware_app/screens/splash_screen.dart';
import 'package:hardware_app/screens/welcome_screen.dart';
import 'package:hardware_app/state/app_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final skip in [false, true]) {
    testWidgets(
      '${skip ? 'Skip' : 'Get Started'} persists across cold restart',
      (tester) async {
        final store = AppStore();
        await store.hydrated;
        addTearDown(store.dispose);
        await tester.pumpWidget(GearixApp(store: store, showSplash: true));
        expect(find.byType(SplashScreen), findsOneWidget);
        expect(find.byType(WelcomeScreen), findsNothing);
        expect(_navigator(tester).canPop(), isFalse);

        await tester.tap(find.byType(SplashScreen));
        await tester.pumpAndSettle();
        expect(find.textContaining('Welcome to Gearix!'), findsOneWidget);
        expect(store.onboardingCompleted, isFalse);
        expect(_navigator(tester).canPop(), isFalse);

        if (skip) {
          await tester.tap(find.text('Skip'));
        } else {
          for (var page = 0; page < 2; page++) {
            await tester.ensureVisible(find.text('CONTINUE'));
            await tester.tap(find.text('CONTINUE'));
            await tester.pumpAndSettle();
          }
          await tester.ensureVisible(find.text('GET STARTED'));
          await tester.tap(find.text('GET STARTED'));
        }
        await tester.pumpAndSettle();
        expect(find.byType(SignInScreen), findsOneWidget);
        expect(store.onboardingCompleted, isTrue);
        expect(_navigator(tester).canPop(), isFalse);

        await tester.pumpWidget(const SizedBox.shrink());
        final restartedStore = AppStore();
        await restartedStore.hydrated;
        addTearDown(restartedStore.dispose);
        expect(restartedStore.onboardingCompleted, isTrue);
        await tester.pumpWidget(
          GearixApp(store: restartedStore, showSplash: true),
        );
        expect(find.byType(SplashScreen), findsOneWidget);
        await tester.tap(find.byType(SplashScreen));
        await tester.pumpAndSettle();
        expect(find.byType(SignInScreen), findsOneWidget);
        expect(find.byType(WelcomeScreen), findsNothing);
        expect(_navigator(tester).canPop(), isFalse);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('hydration resolves saved onboarding and theme before routing', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'gearix_onboarding_completed_v1': true,
      'gearix_theme_mode_v1': 'dark',
    });
    final store = AppStore();
    addTearDown(store.dispose);
    await tester.pumpWidget(GearixApp(store: store));
    expect(find.byType(WelcomeScreen), findsNothing);
    await tester.pumpAndSettle();
    expect(store.onboardingCompleted, isTrue);
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(
      Theme.of(tester.element(find.byType(SignInScreen))).brightness,
      Brightness.dark,
    );
    expect(_navigator(tester).canPop(), isFalse);
    expect(tester.takeException(), isNull);
  });

  for (final completed in [false, true]) {
    testWidgets(
      'direct web path opens without hidden onboarding: completed=$completed',
      (tester) async {
        tester.platformDispatcher.defaultRouteNameTestValue =
            AppRoutes.products;
        addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
        final store = AppStore(enablePersistence: false);
        if (completed) await store.completeOnboarding();
        addTearDown(store.dispose);
        await tester.pumpWidget(GearixApp(store: store, showSplash: true));
        await tester.pumpAndSettle();

        expect(find.byType(CatalogScreen), findsOneWidget);
        expect(find.byType(SplashScreen), findsNothing);
        expect(find.byType(WelcomeScreen), findsNothing);
        expect(_navigator(tester).canPop(), isFalse);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('repeated splash taps navigate only once', (tester) async {
    final observer = _ReplacementObserver();
    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [observer],
        routes: {
          AppRoutes.signIn: (_) => const Scaffold(body: Text('Sign in target')),
        },
        home: const SplashScreen(nextRoute: AppRoutes.signIn),
      ),
    );
    final onTap = tester
        .widget<GestureDetector>(
          find
              .descendant(
                of: find.byType(SplashScreen),
                matching: find.byType(GestureDetector),
              )
              .first,
        )
        .onTap!;
    onTap();
    onTap();
    await tester.pumpAndSettle();
    expect(find.text('Sign in target'), findsOneWidget);
    expect(observer.replacements, 1);
    expect(tester.takeException(), isNull);
  });
}

NavigatorState _navigator(WidgetTester tester) =>
    tester.state<NavigatorState>(find.byType(Navigator).first);

class _ReplacementObserver extends NavigatorObserver {
  int replacements = 0;

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    replacements++;
  }
}
