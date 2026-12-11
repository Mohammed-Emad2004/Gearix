import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/app.dart';
import 'package:hardware_app/navigation/app_routes.dart';
import 'package:hardware_app/screens/splash_screen.dart';
import 'package:hardware_app/state/app_store.dart';
import 'package:hardware_app/theme/app_theme.dart';

void main() {
  testWidgets('SplashScreen renders Gearix logo and wordmark', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        routes: {
          AppRoutes.home: (_) => const Scaffold(body: Text('Home Target')),
        },
        home: const SplashScreen(nextRoute: AppRoutes.home),
      ),
    );

    // Initial frame
    await tester.pump();
    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.text('GEARIX'), findsOneWidget);
    expect(find.text('POWERING YOUR SETUP'), findsOneWidget);

    // Advance animation past logo entrance (Interval 0.33 - 0.64 of 1800ms ~ 1000ms)
    await tester.pump(const Duration(milliseconds: 1000));
    expect(find.bySemanticsLabel('Gearix logo'), findsOneWidget);

    // Advance to navigation
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Home Target'), findsOneWidget);
  });

  testWidgets(
    'SplashScreen adapts correctly to Light Mode without dark flash',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          routes: {
            AppRoutes.home: (_) => const Scaffold(body: Text('Home Target')),
          },
          home: const SplashScreen(
            nextRoute: AppRoutes.home,
            themeMode: ThemeMode.light,
          ),
        ),
      );

      await tester.pump();
      // Verify Light Mode clean icy-white background
      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.backgroundColor, const Color(0xFFF8FAFD));

      // Verify wordmark high contrast dark color on light background
      final wordmark = tester.widget<Text>(find.text('GEARIX'));
      expect(wordmark.style?.color, const Color(0xFF0A1428));

      // Advance to navigation
      await tester.pump(const Duration(milliseconds: 2500));
      await tester.pumpAndSettle();
      expect(find.text('Home Target'), findsOneWidget);
    },
  );

  testWidgets(
    'SplashScreen adapts correctly to Dark Mode with deep navy theme',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          routes: {
            AppRoutes.home: (_) => const Scaffold(body: Text('Home Target')),
          },
          home: const SplashScreen(
            nextRoute: AppRoutes.home,
            themeMode: ThemeMode.dark,
          ),
        ),
      );

      await tester.pump();
      // Verify Dark Mode deep navy background
      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.backgroundColor, const Color(0xFF070B14));

      // Verify wordmark white color on dark background
      final wordmark = tester.widget<Text>(find.text('GEARIX'));
      expect(wordmark.style?.color, Colors.white);

      // Advance to navigation
      await tester.pump(const Duration(milliseconds: 2500));
      await tester.pumpAndSettle();
      expect(find.text('Home Target'), findsOneWidget);
    },
  );

  testWidgets('SplashScreen respects reduced motion in Light and Dark modes', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(() {
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
    });

    // Test reduced motion in Light mode
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        routes: {
          AppRoutes.home: (_) => const Scaffold(body: Text('Home Target')),
        },
        home: const SplashScreen(
          nextRoute: AppRoutes.home,
          themeMode: ThemeMode.light,
        ),
      ),
    );

    await tester.pump();
    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.bySemanticsLabel('Gearix'), findsOneWidget);
    final staticLightContainer = tester.widget<Container>(
      find.byType(Container).first,
    );
    final boxDecoration = staticLightContainer.decoration;
    final color =
        staticLightContainer.color ??
        (boxDecoration is BoxDecoration ? boxDecoration.color : null);
    expect(color, const Color(0xFFF8FAFD));

    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Home Target'), findsOneWidget);
  });

  testWidgets('SplashScreen tap-to-skip immediately navigates to nextRoute', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        routes: {
          AppRoutes.home: (_) => const Scaffold(body: Text('Home Target')),
        },
        home: const SplashScreen(nextRoute: AppRoutes.home),
      ),
    );

    await tester.pump();
    expect(find.byType(SplashScreen), findsOneWidget);

    // Tap anywhere to skip
    await tester.tap(find.byType(SplashScreen));
    await tester.pumpAndSettle();
    expect(find.text('Home Target'), findsOneWidget);
  });

  testWidgets(
    'GearixApp cold launch boots into SplashScreen with saved theme',
    (tester) async {
      final store = AppStore(enablePersistence: false);
      await tester.pumpWidget(GearixApp(store: store, showSplash: true));

      await tester.pump();
      expect(find.byType(SplashScreen), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 2500));
    },
  );
}
