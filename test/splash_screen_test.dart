import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/app.dart';
import 'package:hardware_app/navigation/app_routes.dart';
import 'package:hardware_app/screens/splash_screen.dart';
import 'package:hardware_app/state/app_store.dart';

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

  testWidgets('SplashScreen respects reduced motion', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(() {
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
    });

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
    expect(find.bySemanticsLabel('Gearix'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Home Target'), findsOneWidget);
  });

  testWidgets(
    'GearixApp cold launch boots into SplashScreen when showSplash is true',
    (tester) async {
      final store = AppStore(enablePersistence: false);
      await tester.pumpWidget(GearixApp(store: store, showSplash: true));

      await tester.pump();
      expect(find.byType(SplashScreen), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 2500));
    },
  );
}
