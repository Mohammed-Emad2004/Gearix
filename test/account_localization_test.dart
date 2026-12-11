import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/app.dart';
import 'package:hardware_app/l10n/generated/app_localizations.dart';
import 'package:hardware_app/screens/account/settings_screen.dart';
import 'package:hardware_app/navigation/app_routes.dart';
import 'package:hardware_app/state/app_store.dart';

Finder _field(String label) => find.widgetWithText(TextFormField, label);

void main() {
  testWidgets('Settings changes root locale and keeps theme independent', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = AppStore(enablePersistence: false)
      ..setThemeMode(ThemeMode.dark);
    addTearDown(store.dispose);
    await tester.pumpWidget(
      GearixApp(store: store, initialRoute: AppRoutes.settings),
    );
    await tester.pumpAndSettle();
    var menu = find.byType(DropdownButton<String>);
    await tester.ensureVisible(menu);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('العربية').last);
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(SettingsScreen));
    final arabic = AppLocalizations.of(context)!;
    expect(store.locale, const Locale('ar'));
    expect(find.text(arabic.acctSettings), findsOneWidget);
    expect(find.text('Settings'), findsNothing);
    expect(Directionality.of(context), TextDirection.rtl);
    expect(Theme.of(context).brightness, Brightness.dark);
    expect(store.themeMode, ThemeMode.dark);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(menu);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('English').last);
    await tester.pumpAndSettle();
    expect(store.locale, const Locale('en'));
    expect(find.text('Settings'), findsOneWidget);
    expect(Directionality.of(context), TextDirection.ltr);
    expect(store.themeMode, ThemeMode.dark);

    await tester.ensureVisible(menu);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('System').last);
    await tester.pumpAndSettle();
    expect(store.locale, isNull);
    expect(store.themeMode, ThemeMode.dark);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Arabic address form translates labels and preserves data', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 44, bottom: 24);
    addTearDown(tester.view.reset);
    final store = AppStore(enablePersistence: false);
    await store.setLocale(const Locale('ar'));
    addTearDown(store.dispose);
    await tester.pumpWidget(
      GearixApp(store: store, initialRoute: AppRoutes.addresses),
    );
    await tester.pumpAndSettle();
    var context = tester.element(find.byType(Scaffold).first);
    final strings = AppLocalizations.of(context)!;
    await tester.tap(find.text(strings.acctAddNewAddress));
    await tester.pumpAndSettle();
    expect(find.text(strings.acctRecipientName), findsOneWidget);
    expect(find.text(strings.geoNewCairo), findsOneWidget);
    expect(find.text('New Cairo'), findsNothing);
    context = tester.element(_field(strings.acctRecipientName));
    expect(Directionality.of(context), TextDirection.rtl);
    await tester.ensureVisible(find.text(strings.acctSaveAddress));
    await tester.tap(find.text(strings.acctSaveAddress));
    await tester.pumpAndSettle();
    expect(find.text(strings.acctEgyptPhoneError), findsOneWidget);
    expect(find.text(strings.acctRequired), findsOneWidget);
    for (final entry in [
      (strings.acctAddressLabel, 'My studio'),
      (strings.acctRecipientName, 'Alice Example'),
      (strings.acctPhoneNumber, '01012345678'),
      (strings.acctStreetBuilding, '19 Hardware Street'),
    ]) {
      await tester.ensureVisible(_field(entry.$1));
      await tester.enterText(_field(entry.$1), entry.$2);
      await tester.pumpAndSettle();
    }
    final streetField = _field(strings.acctStreetBuilding);
    final streetInput = find.descendant(
      of: streetField,
      matching: find.byType(EditableText),
    );
    await tester.enterText(streetField, '12 Test Street');
    await tester.pump();
    expect(
      tester.widget<EditableText>(streetInput).textDirection,
      TextDirection.ltr,
    );
    expect(
      tester.widget<TextFormField>(streetField).controller!.text,
      '12 Test Street',
    );
    await tester.enterText(streetField, '12 شارع النيل');
    await tester.pump();
    expect(
      tester.widget<EditableText>(streetInput).textDirection,
      TextDirection.rtl,
    );
    expect(
      tester.widget<TextFormField>(streetField).controller!.text,
      '12 شارع النيل',
    );
    await tester.ensureVisible(find.text(strings.acctSaveAddress));
    await tester.tap(find.text(strings.acctSaveAddress));
    await tester.pumpAndSettle();
    expect(store.addresses.last.label, 'My studio');
    expect(store.addresses.last.recipientName, 'Alice Example');
    expect(store.addresses.last.street, '12 شارع النيل');
    expect(store.addresses.last.city, 'New Cairo');
    expect(store.addresses.last.governorate, 'Cairo');
    expect(tester.takeException(), isNull);
  });

  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('Arabic auth labels, validation and RTL in $theme', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final store = AppStore(enablePersistence: false)..setThemeMode(theme);
      await store.setLocale(const Locale('ar'));
      addTearDown(store.dispose);
      await tester.pumpWidget(
        GearixApp(store: store, initialRoute: AppRoutes.signIn),
      );
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(Scaffold));
      final strings = AppLocalizations.of(context)!;
      expect(find.text(strings.authWelcomeBack), findsOneWidget);
      expect(Directionality.of(context), TextDirection.rtl);
      await tester.enterText(_field(strings.acctEmailAddress), 'invalid');
      await tester.enterText(_field(strings.authPassword), '123');
      await tester.ensureVisible(find.text(strings.authSignIn));
      await tester.tap(find.text(strings.authSignIn));
      await tester.pumpAndSettle();
      expect(find.text(strings.authEmailError), findsOneWidget);
      expect(find.text(strings.authPasswordError), findsOneWidget);
      expect(find.text('Enter at least 6 characters'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
