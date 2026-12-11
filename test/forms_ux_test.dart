import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/app.dart';
import 'package:hardware_app/data/mock_products.dart';
import 'package:hardware_app/l10n/l10n.dart';
import 'package:hardware_app/navigation/app_routes.dart';
import 'package:hardware_app/screens/auth/auth_screens.dart';
import 'package:hardware_app/screens/checkout/order_confirmation_screen.dart';
import 'package:hardware_app/state/app_store.dart';
import 'package:hardware_app/theme/app_theme.dart';
import 'package:hardware_app/widgets/app_chrome.dart';

Finder field(String label) => find.widgetWithText(TextFormField, label);

EditableText editor(WidgetTester tester, Finder finder) =>
    tester.widget<EditableText>(
      find.descendant(of: finder, matching: find.byType(EditableText)),
    );

void phoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  for (final locale in const [Locale('en'), Locale('ar')]) {
    testWidgets(
      'auth reveals the first error and clears corrected errors in $locale',
      (tester) async {
        phoneSize(tester);
        final store = AppStore(enablePersistence: false);
        await store.setLocale(locale);
        addTearDown(store.dispose);
        await tester.pumpWidget(
          GearixApp(store: store, initialRoute: AppRoutes.signIn),
        );
        await tester.pumpAndSettle();
        final l10n = tester.element(find.byType(SignInScreen)).l10n;
        final email = field(l10n.acctEmailAddress);
        final password = field(l10n.authPassword);
        await tester.enterText(email, 'invalid');
        await tester.enterText(password, 'short');
        await tester.ensureVisible(find.text(l10n.authSignIn));
        await tester.tap(find.text(l10n.authSignIn));
        await tester.pumpAndSettle();
        expect(editor(tester, email).focusNode.hasFocus, isTrue);
        expect(find.text(l10n.authEmailError), findsOneWidget);
        expect(find.text(l10n.authPasswordError), findsOneWidget);
        expect(tester.getCenter(email).dy, lessThan(500));
        await tester.enterText(email, 'buyer@gmail.com');
        await tester.pumpAndSettle();
        expect(find.text(l10n.authEmailError), findsNothing);
        expect(find.text(l10n.authPasswordError), findsOneWidget);
        expect(find.byType(SignInScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'a pasted code fills four digits and Done follows the existing verification route',
    (tester) async {
      phoneSize(tester);
      final store = AppStore(enablePersistence: false);
      addTearDown(store.dispose);
      await tester.pumpWidget(
        GearixApp(store: store, initialRoute: AppRoutes.verifyCode),
      );
      await tester.pumpAndSettle();
      final inputs = find.byType(TextField);
      expect(inputs, findsNWidgets(4));
      await tester.enterText(inputs.first, '1234');
      await tester.pump();
      expect(
        tester
            .widgetList<TextField>(inputs)
            .map((input) => input.controller!.text),
        ['1', '2', '3', '4'],
      );
      expect(tester.widget<TextField>(inputs.last).focusNode!.hasFocus, isTrue);
      final verify = tester.widget<GradientButton>(find.byType(GradientButton));
      expect(verify.onPressed, isNotNull);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.byType(ResetPasswordScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'partial code paste preserves missing digits and verification stays disabled',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.dark, home: const VerificationScreen()),
      );
      await tester.pumpAndSettle();
      final inputs = find.byType(TextField);
      await tester.enterText(inputs.at(1), '23');
      await tester.pump();
      expect(
        tester
            .widgetList<TextField>(inputs)
            .map((input) => input.controller!.text),
        ['', '2', '3', ''],
      );
      expect(
        tester.widget<GradientButton>(find.byType(GradientButton)).onPressed,
        isNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'checkout reveals invalid contact input and allows immediate correction',
    (tester) async {
      phoneSize(tester);
      final store = AppStore(enablePersistence: false)
        ..addToCart(mockProducts.first);
      addTearDown(store.dispose);
      await tester.pumpWidget(
        GearixApp(store: store, initialRoute: AppRoutes.checkout),
      );
      await tester.pumpAndSettle();
      final l10n = tester.element(find.byType(GradientHeader)).l10n;
      final firstName = field(l10n.shopFirstName);
      await tester.enterText(firstName, '');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(l10n.shopContinuePayment));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.shopContinuePayment));
      await tester.pumpAndSettle();
      expect(editor(tester, firstName).focusNode.hasFocus, isTrue);
      expect(find.text(l10n.shopRequired), findsOneWidget);
      expect(tester.getCenter(firstName).dy, lessThan(500));
      await tester.enterText(firstName, 'Sam');
      await tester.pumpAndSettle();
      expect(find.text(l10n.shopRequired), findsNothing);
      final building = field(l10n.shopBuilding);
      await tester.ensureVisible(building);
      await tester.pumpAndSettle();
      await tester.tap(building);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text(l10n.shopCashDelivery), findsOneWidget);
      expect(store.cartItemCount, 1);
      expect(store.cartSubtotal, mockProducts.first.price);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'rapid checkout next/back retires old forms without duplicate keys or focus',
    (tester) async {
      phoneSize(tester);
      final store = AppStore(enablePersistence: false)
        ..addToCart(mockProducts.first);
      addTearDown(store.dispose);
      await tester.pumpWidget(
        GearixApp(store: store, initialRoute: AppRoutes.checkout),
      );
      await tester.pumpAndSettle();
      final l10n = tester.element(find.byType(GradientHeader)).l10n;
      for (var count = 0; count < 3; count++) {
        await tester.ensureVisible(find.text(l10n.shopContinuePayment));
        await tester.pump(const Duration(milliseconds: 16));
        await tester.tap(find.text(l10n.shopContinuePayment));
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.text(l10n.shopCashDelivery), findsOneWidget);
        await tester.tap(find.byTooltip(l10n.shopBack));
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.byType(Form), findsOneWidget);
        expect(field(l10n.shopFirstName), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      await tester.pumpAndSettle();
      expect(store.cartItemCount, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'order success settles immediately when reduced motion changes during entrance',
    (tester) async {
      final reduce = ValueNotifier(false);
      addTearDown(reduce.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: ValueListenableBuilder<bool>(
            valueListenable: reduce,
            builder: (context, disabled, _) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(disableAnimations: disabled),
              child: const OrderConfirmationScreen(total: 1500),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      reduce.value = true;
      await tester.pump();
      await tester.pump();
      final successTransform = tester.widget<Transform>(
        find
            .ancestor(
              of: find.byIcon(Icons.check_rounded).first,
              matching: find.byType(Transform),
            )
            .first,
      );
      expect(successTransform.transform.entry(0, 0), 1);
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'switching payment method retires its previous inputs before validation',
    (tester) async {
      phoneSize(tester);
      final store = AppStore(enablePersistence: false)
        ..addToCart(mockProducts.first);
      addTearDown(store.dispose);
      await tester.pumpWidget(
        GearixApp(store: store, initialRoute: AppRoutes.checkout),
      );
      await tester.pumpAndSettle();
      final l10n = tester.element(find.byType(GradientHeader)).l10n;
      await tester.ensureVisible(find.text(l10n.shopContinuePayment));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.shopContinuePayment));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(l10n.shopCreditDebit));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.shopCreditDebit));
      await tester.pumpAndSettle();
      final number = field(l10n.shopCardNumber);
      await tester.ensureVisible(number);
      await tester.pumpAndSettle();
      await tester.enterText(number, '');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(l10n.shopCashDelivery));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.shopCashDelivery));
      await tester.pump(const Duration(milliseconds: 16));
      expect(field(l10n.shopCardNumber), findsNothing);
      final review = tester.widget<GradientButton>(
        find.widgetWithText(GradientButton, l10n.shopReviewOrder),
      );
      review.onPressed!();
      await tester.pumpAndSettle();
      expect(find.text(l10n.shopOrderReview), findsOneWidget);
      expect(store.cartItemCount, 1);
      expect(tester.takeException(), isNull);
    },
  );
}
