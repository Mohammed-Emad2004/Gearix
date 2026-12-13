import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/app.dart';
import 'package:hardware_app/data/mock_products.dart';
import 'package:hardware_app/models/address.dart';
import 'package:hardware_app/navigation/app_routes.dart';
import 'package:hardware_app/state/app_store.dart';
import 'package:hardware_app/widgets/app_chrome.dart';

Finder field(String label) => find.widgetWithText(TextFormField, label);

Future<void> enterField(WidgetTester tester, String label, String value) async {
  await tester.ensureVisible(field(label));
  await tester.enterText(field(label), value);
  await tester.pumpAndSettle();
}

void main() {
  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    for (final size in const [
      Size(320, 568),
      Size(390, 844),
      Size(844, 390),
      Size(1024, 768),
      Size(1440, 900),
    ]) {
      testWidgets('address body and account render at $size in $theme', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.view.padding = const FakeViewPadding(top: 44, bottom: 34);
        addTearDown(tester.view.reset);
        final store = AppStore(enablePersistence: false)..setThemeMode(theme);
        addTearDown(store.dispose);

        await tester.pumpWidget(
          GearixApp(store: store, initialRoute: AppRoutes.addresses),
        );
        await tester.pumpAndSettle();

        final body = tester.getRect(find.byType(SingleChildScrollView));
        final addButton = tester.getRect(find.text('Add New Address'));
        expect(tester.getSize(find.byType(GradientHeader)).width, size.width);
        expect(body.height, greaterThan(100));
        expect(body.top, 44 + 74);
        expect(tester.getRect(find.text('Home')).overlaps(body), isTrue);
        expect(addButton.top, greaterThan(size.height - 130));
        expect(addButton.bottom, lessThan(size.height - 34));
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Add New Address'));
        await tester.pumpAndSettle();
        expect(find.text('Recipient name'), findsOneWidget);
        expect(
          tester.getTopLeft(find.text('Add delivery address')).dy,
          greaterThanOrEqualTo(44),
        );
        expect(tester.takeException(), isNull);
        Navigator.of(tester.element(find.text('Add delivery address'))).pop();
        await tester.pumpAndSettle();

        await tester.pumpWidget(
          GearixApp(
            key: const ValueKey('account'),
            store: store,
            initialRoute: AppRoutes.account,
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(find.text('My Account')).dy,
          greaterThanOrEqualTo(44),
        );
        expect(tester.getSize(find.byType(GradientHeader)).width, size.width);
        await tester.ensureVisible(find.text('Sign Out'));
        await tester.pumpAndSettle();
        final navigation = tester.getRect(find.byType(GearixBottomBar));
        expect(
          tester.getRect(find.text('Sign Out')).bottom,
          lessThan(navigation.top),
        );
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets(
    'add address validates, updates cities and saves above keyboard',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 44, bottom: 24);
      addTearDown(tester.view.reset);
      final store = AppStore(enablePersistence: false);
      addTearDown(store.dispose);
      await tester.pumpWidget(
        GearixApp(store: store, initialRoute: AppRoutes.addresses),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add New Address'));
      await tester.pumpAndSettle();
      expect(find.text('Recipient name'), findsOneWidget);
      expect(find.text('Governorate'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Add delivery address')).dy,
        greaterThanOrEqualTo(44),
      );

      await tester.ensureVisible(find.text('Save Address'));
      await tester.tap(find.text('Save Address'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid Egyptian phone number'), findsOneWidget);
      expect(find.text('This field is required'), findsOneWidget);
      expect(store.addresses, hasLength(2));

      await enterField(tester, 'Address label', 'Studio');
      await enterField(tester, 'Recipient name', 'Alice Example');
      await enterField(tester, 'Phone number', '01012345678');
      final governorate = find.widgetWithText(
        DropdownButtonFormField<String>,
        'Governorate',
      );
      await tester.ensureVisible(governorate);
      await tester.tap(governorate);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Giza').last);
      await tester.pumpAndSettle();
      expect(find.text('6th of October'), findsOneWidget);
      expect(find.text('New Cairo'), findsNothing);

      tester.view.viewInsets = const FakeViewPadding(bottom: 220);
      await tester.pumpAndSettle();
      await enterField(tester, 'Street and building', '19 Hardware Street');
      await tester.ensureVisible(find.text('Save Address'));
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.text('Save Address')).bottom,
        lessThan(568 - 220),
      );
      await tester.tap(find.text('Save Address'));
      await tester.pumpAndSettle();
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(store.addresses, hasLength(3));
      expect(store.addresses.last.label, 'Studio');
      expect(store.addresses.last.city, '6th of October');
      expect(store.addresses.last.governorate, 'Giza');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('address default, deletion and undo use shared state', (
    tester,
  ) async {
    final store = AppStore(enablePersistence: false);
    addTearDown(store.dispose);
    await tester.pumpWidget(
      GearixApp(store: store, initialRoute: AppRoutes.addresses),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Make default'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Make default'));
    await tester.pumpAndSettle();
    expect(store.defaultAddress!.label, 'Office');
    final delete = find.byTooltip('Delete Office address');
    await tester.ensureVisible(delete);
    await tester.pumpAndSettle();
    await tester.tap(delete);
    await tester.pumpAndSettle();
    expect(store.addresses, hasLength(1));
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(store.addresses, hasLength(2));
    expect(store.defaultAddress!.label, 'Office');
    expect(tester.takeException(), isNull);
  });

  testWidgets('account menus and sign out retain cart', (tester) async {
    final store = AppStore(enablePersistence: false)
      ..addToCart(mockProducts.first);
    addTearDown(store.dispose);
    await tester.pumpWidget(
      GearixApp(store: store, initialRoute: AppRoutes.account),
    );
    await tester.pumpAndSettle();
    for (final destination in [
      ('My Orders', 'Sign in to view your orders.'),
      ('Shipping Addresses', 'DELIVERY DESTINATIONS'),
      ('Favorites & Wishlist', 'Favorites'),
      ('Settings', 'APPEARANCE'),
    ]) {
      await tester.ensureVisible(find.text(destination.$1));
      await tester.tap(find.text(destination.$1));
      await tester.pumpAndSettle();
      expect(find.text(destination.$2), findsOneWidget);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(find.text('Sign Out'));
    await tester.tap(find.text('Sign Out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome back'), findsOneWidget);
    expect(store.cartItemCount, 1);
    expect(tester.takeException(), isNull);
  });

  for (final save in [true, false]) {
    testWidgets('checkout uses saved default and honors save=$save', (
      tester,
    ) async {
      final store = AppStore(enablePersistence: false)
        ..addToCart(mockProducts.first)
        ..saveAddress(
          const AddressItem(
            id: 'studio',
            label: 'Studio',
            recipientName: 'Alice Example',
            phone: '01012345678',
            street: '19 Hardware Street',
            city: '6th of October',
            governorate: 'Giza',
            isDefault: true,
          ),
        );
      addTearDown(store.dispose);
      await tester.pumpWidget(
        GearixApp(store: store, initialRoute: AppRoutes.checkout),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextFormField>(field('First name')).controller!.text,
        'Alice',
      );
      expect(
        tester.widget<TextFormField>(field('Street address')).controller!.text,
        '19 Hardware Street',
      );
      await enterField(tester, 'Street address', '20 Hardware Street');
      if (!save) {
        final switcher = find.byType(SwitchListTile);
        await tester.ensureVisible(switcher);
        await tester.tap(switcher);
      }
      await tester.ensureVisible(find.text('Continue to Payment'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue to Payment'));
      await tester.pumpAndSettle();
      expect(find.text('Payment Method'), findsOneWidget);
      expect(store.addresses, hasLength(3));
      expect(
        store.defaultAddress!.street,
        save ? '20 Hardware Street' : '19 Hardware Street',
      );
      expect(tester.takeException(), isNull);
    });
  }
}
