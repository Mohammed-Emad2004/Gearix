import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/app.dart';
import 'package:hardware_app/core/network/api_client.dart';
import 'package:hardware_app/data/repositories/checkout_repository.dart';
import 'package:hardware_app/navigation/app_routes.dart';
import 'package:hardware_app/screens/catalog/catalog_screen.dart';
import 'package:hardware_app/state/app_store.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'auth_widgets_test.dart' show WidgetAuthRepository;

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

  testWidgets('configured hash success URL is normalized and validated', (
    tester,
  ) async {
    const route =
        'http://localhost/#/checkout/success?session_id=cs_test_HashRoute123';
    await tester.pumpWidget(
      GearixApp(store: AppStore(enablePersistence: false), initialRoute: route),
    );
    await tester.pumpAndSettle();
    expect(find.text('Back from checkout'), findsOneWidget);
    expect(
      find.text('The checkout reference is missing or invalid.'),
      findsNothing,
    );
    expect(find.textContaining('cs_test_'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('configured hash cancel URL opens the cancel state', (
    tester,
  ) async {
    await tester.pumpWidget(
      GearixApp(
        store: AppStore(enablePersistence: false),
        initialRoute: 'http://localhost/#/checkout/cancel',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Checkout interrupted'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('configured hash success URL rejects duplicate session IDs', (
    tester,
  ) async {
    await tester.pumpWidget(
      GearixApp(
        store: AppStore(enablePersistence: false),
        initialRoute: 'http://localhost/#/checkout/success?session_id=cs_test_A&session_id=cs_test_B',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Back from checkout'), findsOneWidget);
    expect(
      find.text('The checkout reference is missing or invalid.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('payment-history timeout exits return loading state', (
    tester,
  ) async {
    const owner = 'return-timeout@example.invalid';
    const session = 'cs_test_TimeoutCase';
    const attempt = 'return-timeout-attempt';
    final repo = CheckoutRepository(
      ApiClient(
        baseUri: Uri.parse('http://localhost'),
        timeout: const Duration(milliseconds: 5),
        client: MockClient((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          return http.Response('{}', 200);
        }),
      ),
      read: (_) => '{"orderId":12,"attempt":"$attempt","session":"$session"}',
      write: (_, _) {},
      loadDraft: (_) async => null,
      saveDraft: (_, _) async {},
    );
    final auth = WidgetAuthRepository();
    await auth.login(owner, 'synthetic');
    final store = AppStore(
      enablePersistence: false,
      checkout: repo,
      authRepository: auth,
    );
    await store.restoreAuthenticationSession();
    await tester.pumpWidget(
      GearixApp(
        store: store,
        initialRoute: 'http://localhost/#/checkout/success?session_id=$session',
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pumpAndSettle();
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(
      find.text('Checkout is unavailable. Check your sign-in and connection.'),
      findsOneWidget,
    );
    expect(find.text('Refresh payment status'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
