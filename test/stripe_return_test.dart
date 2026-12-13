import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/app.dart';
import 'package:hardware_app/navigation/app_routes.dart';
import 'package:hardware_app/screens/catalog/catalog_screen.dart';
import 'package:hardware_app/state/app_store.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final query in [
    '?session_id=cs_test_Synthetic123',
    '',
    '?session_id=',
    '?session_id=bad',
    '?session_id=%FF',
    '?session_id=cs_test_A&session_id=cs_test_B',
  ]) {
    testWidgets('success return handles "$query"', (tester) async {
      final store = AppStore(enablePersistence: false);
      await tester.pumpWidget(
        GearixApp(
          store: store,
          initialRoute: AppRoutes.checkoutSuccess + query,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Back from checkout'), findsOneWidget);
      expect(
        find.text('The checkout reference is missing or invalid.'),
        query == '?session_id=cs_test_Synthetic123'
            ? findsNothing
            : findsOneWidget,
      );
      expect(find.textContaining('cs_test_'), findsNothing);
      expect(
        find.textContaining('Returning here does not confirm payment.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('Arabic cancel return fits a phone and opens the store', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = AppStore(enablePersistence: false);
    await store.setLocale(const Locale('ar'));
    await tester.pumpWidget(
      GearixApp(store: store, initialRoute: AppRoutes.checkoutCancel),
    );
    await tester.pumpAndSettle();
    final title = find.text('لم تكتمل خطوات الدفع');
    expect(Directionality.of(tester.element(title)), TextDirection.rtl);
    await tester.tap(find.text('العودة إلى المتجر'));
    await tester.pumpAndSettle();
    expect(find.byType(CatalogScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
