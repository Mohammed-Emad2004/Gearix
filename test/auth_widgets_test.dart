import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/app.dart';
import 'package:hardware_app/data/dto/auth_dto.dart';
import 'package:hardware_app/data/repositories/auth_repository.dart';
import 'package:hardware_app/navigation/app_routes.dart';
import 'package:hardware_app/screens/auth/auth_screens.dart';
import 'package:hardware_app/state/app_store.dart';

void main() {
  testWidgets('login submits to the repository and navigates only on success', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final auth = WidgetAuthRepository();
    final store = AppStore(enablePersistence: false, authRepository: auth);
    addTearDown(store.dispose);
    await tester.pumpWidget(
      GearixApp(store: store, initialRoute: AppRoutes.signIn),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email address'),
      'BUYER@gmail.com',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'Pass123!',
    );
    await tester.tap(find.text('Sign in').first);
    await tester.pumpAndSettle();
    expect(auth.loginEmail, 'buyer@gmail.com');
    expect(store.isAuthenticated, isTrue);
    expect(find.byType(SignInScreen), findsNothing);
  });

  testWidgets(
    'registration sends backend fields and returns to login without fake auth',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final auth = WidgetAuthRepository();
      final store = AppStore(enablePersistence: false, authRepository: auth);
      addTearDown(store.dispose);
      await tester.pumpWidget(
        GearixApp(store: store, initialRoute: AppRoutes.signUp),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Full name'),
        'Ada Lovelace',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email address'),
        'ada@gmail.com',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Phone number'),
        '',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'),
        'Pass123!',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Confirm password'),
        'Pass123!',
      );
      await tester.ensureVisible(find.text('Sign up').first);
      await tester.tap(find.text('Sign up').first);
      await tester.pumpAndSettle();
      expect(auth.registration?.firstName, 'Ada');
      expect(auth.registration?.lastName, 'Lovelace');
      expect(auth.registration?.confirmPassword, 'Pass123!');
      expect(store.isAuthenticated, isFalse);
      expect(find.byType(SignInScreen), findsOneWidget);
    },
  );
}

class WidgetAuthRepository implements AuthRepository {
  String? loginEmail;
  RegisterRequest? registration;
  AuthSession? session;

  AuthSession _newSession() => AuthSession(
    token: 'test.gearix.token',
    expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
    email: loginEmail,
  );

  @override
  Future<AuthSession> login(String email, String password) async {
    loginEmail = email;
    return session = _newSession();
  }

  @override
  Future<void> register(RegisterRequest request) async =>
      registration = request;

  @override
  Future<AuthSession> externalLogin(
    ExternalAuthProvider provider,
    String credential,
  ) async => session = _newSession();

  @override
  Future<AuthSession?> restoreSession() async => session;

  @override
  Future<void> logout() async => session = null;
}
