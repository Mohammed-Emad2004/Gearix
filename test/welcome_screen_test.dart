import 'dart:ui' show Tristate;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/app.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  void configureDisplay(
    WidgetTester tester, {
    required Size size,
    double textScale = 1,
  }) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  for (final size in const [Size(351, 765), Size(320, 568), Size(430, 932)]) {
    testWidgets('welcome screen fits ${size.width}×${size.height}', (
      tester,
    ) async {
      configureDisplay(tester, size: size);

      await tester.pumpWidget(const GearixApp());
      await tester.pumpAndSettle();

      expect(find.textContaining('Welcome to Gearix!'), findsOneWidget);
      await tester.ensureVisible(find.text('CONTINUE'));
      await tester.pumpAndSettle();
      expect(find.text('CONTINUE').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('large text stays readable on a small phone', (tester) async {
    configureDisplay(tester, size: const Size(320, 568), textScale: 1.6);

    await tester.pumpWidget(const GearixApp());
    await tester.pumpAndSettle();

    expect(find.textContaining('Welcome to Gearix!'), findsOneWidget);
    await tester.ensureVisible(find.text('CONTINUE'));
    await tester.pumpAndSettle();
    expect(find.text('CONTINUE').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('continue advances the introduction and swiping returns', (
    tester,
  ) async {
    configureDisplay(tester, size: const Size(351, 765));

    await tester.pumpWidget(const GearixApp());
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Welcome to Gearix!').hitTestable(),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('CONTINUE'));
    await tester.tap(find.text('CONTINUE'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Engineered for peak performance').hitTestable(),
      findsOneWidget,
    );
    expect(
      find.textContaining('Welcome to Gearix!').hitTestable(),
      findsNothing,
    );

    await tester.drag(find.byType(PageView), const Offset(300, 0));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Welcome to Gearix!').hitTestable(),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('page indicators select a page and report the active page', (
    tester,
  ) async {
    configureDisplay(tester, size: const Size(351, 765));
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(const GearixApp());
    await tester.pumpAndSettle();

    final firstPage = find.bySemanticsLabel('Page 1 of 3');
    final thirdPage = find.bySemanticsLabel('Page 3 of 3');
    expect(
      tester.getSemantics(firstPage).flagsCollection.isSelected,
      Tristate.isTrue,
    );
    await tester.ensureVisible(thirdPage);
    await tester.tap(thirdPage);
    await tester.pumpAndSettle();

    expect(
      tester.getSemantics(thirdPage).flagsCollection.isSelected,
      Tristate.isTrue,
    );
    expect(
      tester.getSemantics(firstPage).flagsCollection.isSelected,
      Tristate.isFalse,
    );
    expect(find.text('GET STARTED'), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  for (final textScale in const [1.0, 1.6, 3.0]) {
    testWidgets(
      'onboarding opens the sign in screen at text scale $textScale',
      (tester) async {
        configureDisplay(
          tester,
          size: const Size(320, 568),
          textScale: textScale,
        );
        await tester.pumpWidget(const GearixApp());
        await tester.pumpAndSettle();

        for (var page = 0; page < 2; page++) {
          await tester.ensureVisible(find.text('CONTINUE'));
          await tester.tap(find.text('CONTINUE'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
        await tester.ensureVisible(find.text('GET STARTED'));
        await tester.tap(find.text('GET STARTED'));
        await tester.pumpAndSettle();

        expect(find.text('Welcome back'), findsOneWidget);
        expect(find.text('Sign in'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
