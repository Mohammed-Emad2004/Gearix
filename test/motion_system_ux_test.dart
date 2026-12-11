import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/theme/app_theme.dart';
import 'package:hardware_app/widgets/app_chrome.dart';
import 'package:hardware_app/widgets/gearix_loaders.dart' as loaders;
import 'package:hardware_app/widgets/gearix_motion.dart';
import 'package:hardware_app/widgets/gearix_surface.dart';

Widget host(
  Widget child, {
  bool reduceMotion = false,
  TextDirection direction = TextDirection.ltr,
}) => MaterialApp(
  theme: AppTheme.dark,
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: Directionality(
      textDirection: direction,
      child: Scaffold(body: Center(child: child)),
    ),
  ),
);

void main() {
  testWidgets(
    'static reduced-motion loader repaints when its theme color changes',
    (tester) async {
      await tester.pumpWidget(
        host(
          const loaders.GearixLoader(color: Colors.cyan),
          reduceMotion: true,
        ),
      );
      final paint = find.descendant(
        of: find.byType(loaders.GearixLoader),
        matching: find.byType(CustomPaint),
      );
      final previous = tester.widget<CustomPaint>(paint).painter!;
      await tester.pumpWidget(
        host(
          const loaders.GearixLoader(color: Colors.blue, strokeWidth: 4),
          reduceMotion: true,
        ),
      );
      final next = tester.widget<CustomPaint>(paint).painter!;
      expect(next.shouldRepaint(previous), isTrue);
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
    },
  );
  testWidgets(
    'reveal completes a bounded stagger and does not replay on rebuild',
    (tester) async {
      const key = ValueKey('reveal');
      await tester.pumpWidget(
        host(
          const GearixReveal(
            key: key,
            delay: Duration(seconds: 5),
            child: Text('Content'),
          ),
        ),
      );
      expect(
        tester
            .widget<Opacity>(
              find.descendant(
                of: find.byKey(key),
                matching: find.byType(Opacity),
              ),
            )
            .opacity,
        0,
      );
      await tester.pump(const Duration(milliseconds: 510));
      expect(
        tester
            .widget<Opacity>(
              find.descendant(
                of: find.byKey(key),
                matching: find.byType(Opacity),
              ),
            )
            .opacity,
        1,
      );
      await tester.pumpWidget(
        host(const GearixReveal(key: key, child: Text('Updated'))),
      );
      expect(
        tester
            .widget<Opacity>(
              find.descendant(
                of: find.byKey(key),
                matching: find.byType(Opacity),
              ),
            )
            .opacity,
        1,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('reduced motion immediately finishes an active reveal', (
    tester,
  ) async {
    const content = GearixReveal(child: Text('Content'));
    await tester.pumpWidget(host(content));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pumpWidget(host(content, reduceMotion: true));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Opacity>(
            find.descendant(
              of: find.byType(GearixReveal),
              matching: find.byType(Opacity),
            ),
          )
          .opacity,
      1,
    );
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'shared skeletons honor runtime motion changes without initState dependency reads',
    (tester) async {
      const content = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          loaders.GearixLoader(),
          loaders.GearixShimmer(child: SizedBox(width: 100, height: 20)),
        ],
      );
      await tester.pumpWidget(host(content));
      await tester.pump(const Duration(milliseconds: 80));
      expect(tester.takeException(), isNull);
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pumpWidget(host(content, reduceMotion: true));
      await tester.pumpAndSettle();
      expect(find.byType(ShaderMask), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pumpWidget(host(content));
      await tester.pump(const Duration(milliseconds: 80));
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'staggered content supports empty lists, reduce motion and disposal',
    (tester) async {
      await tester.pumpWidget(
        host(const loaders.GearixStaggered(children: [])),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(
        host(
          const loaders.GearixStaggered(children: [Text('One'), Text('Two')]),
          reduceMotion: true,
        ),
      );
      await tester.pumpAndSettle();
      for (final opacity in tester.widgetList<Opacity>(find.byType(Opacity))) {
        expect(opacity.opacity, 1);
      }
      expect(tester.binding.hasScheduledFrame, isFalse);
    },
  );

  testWidgets(
    'shared action works with keyboard and blocks loading activation',
    (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        host(
          GradientButton(
            label: 'Continue',
            onPressed: () => calls++,
            expanded: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(calls, 1);
      await tester.pumpWidget(
        host(
          GradientButton(
            label: 'Continue',
            loading: true,
            onPressed: () => calls++,
            expanded: false,
          ),
          reduceMotion: true,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(calls, 1);
      expect(tester.binding.hasScheduledFrame, isFalse);
    },
  );

  testWidgets(
    'interactive card has keyboard activation and a bounded hover lift',
    (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        host(GearixCard(onTap: () => calls++, child: const Text('Hardware'))),
      );
      await tester.pumpAndSettle();
      final text = find.text('Hardware');
      final start = tester.getCenter(text);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(start);
      await tester.pumpAndSettle();
      expect(tester.getCenter(text).dy, closeTo(start.dy - 3, .1));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(calls, 1);
      await tester.pumpWidget(
        host(
          GearixCard(onTap: () => calls++, child: const Text('Hardware')),
          reduceMotion: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.getCenter(text), start);
      await mouse.removePointer();
    },
  );

  testWidgets(
    'deep page transitions follow RTL and main tabs stay stationary',
    (tester) async {
      final controller = AnimationController(
        vsync: tester,
        duration: const Duration(milliseconds: 260),
      );
      addTearDown(controller.dispose);
      const child = SizedBox(width: 200, height: 100, child: Text('Details'));
      await tester.pumpWidget(
        host(GearixPageTransition(animation: controller, child: child)),
      );
      final ltr = tester.getTopLeft(find.text('Details'));
      await tester.pumpWidget(
        host(
          GearixPageTransition(animation: controller, child: child),
          direction: TextDirection.rtl,
        ),
      );
      final rtl = tester.getTopLeft(find.text('Details'));
      expect(rtl.dx, lessThan(ltr.dx));
      await tester.pumpWidget(
        host(
          GearixPageTransition(
            animation: controller,
            slide: false,
            child: child,
          ),
        ),
      );
      expect(
        find.descendant(
          of: find.byType(GearixPageTransition),
          matching: find.byType(SlideTransition),
        ),
        findsNothing,
      );
      await tester.pumpWidget(
        host(
          GearixPageTransition(animation: controller, child: child),
          reduceMotion: true,
        ),
      );
      expect(
        find.descendant(
          of: find.byType(GearixPageTransition),
          matching: find.byType(SlideTransition),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(GearixPageTransition),
          matching: find.byType(FadeTransition),
        ),
        findsNothing,
      );
    },
  );
}
