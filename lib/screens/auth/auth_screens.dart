import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';

import 'package:flutter/services.dart';

import '../../navigation/app_routes.dart';
import '../../state/app_store.dart';
import '../../data/dto/auth_dto.dart';
import '../../data/repositories/auth_repository.dart';
import '../../theme/app_theme.dart';
import '../../theme/gearix_shapes.dart';
import '../../widgets/app_chrome.dart';
import '../../widgets/gearix_account_ui.dart';
import '../../widgets/hardware_illustrations.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, this.store});

  final AppStore? store;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _validationAttempted = false;
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() => _validationAttempted = true);
    if (!validateGearixForm(_formKey)) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (widget.store == null) {
      _showAuthError(context.l10n.authRequestFailed);
      return;
    }
    setState(() => _busy = true);
    final success = await widget.store!.login(
      _email.text.trim().toLowerCase(),
      _password.text,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (success) {
      final target = widget.store!.canAccessAdminDashboard
          ? AppRoutes.adminDashboard
          : AppRoutes.home;
      Navigator.pushNamedAndRemoveUntil(context, target, (_) => false);
    } else {
      _showAuthError(
        _localizedAuthError(context, widget.store!.authenticationError),
      );
    }
  }

  Future<void> _social(ExternalAuthProvider provider) async {
    if (_busy || widget.store == null) return;
    setState(() => _busy = true);
    final success = await widget.store!.signInWithProvider(provider);
    if (!mounted) return;
    setState(() => _busy = false);
    if (success) {
      Navigator.pushNamedAndRemoveUntil(context, AppRoutes.home, (_) => false);
    } else if (widget.store!.authenticationError != null) {
      _showAuthError(
        _localizedAuthError(context, widget.store!.authenticationError),
      );
    }
  }

  void _showAuthError(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return _AuthLayout(
      title: context.l10n.authWelcomeBack,
      subtitle: context.l10n.authSignInHint,
      child: Form(
        key: _formKey,
        autovalidateMode: _validationAttempted
            ? AutovalidateMode.onUserInteraction
            : AutovalidateMode.disabled,
        child: Column(
          children: [
            TextFormField(
              controller: _email,
              textDirection: TextDirection.ltr,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              decoration: InputDecoration(
                labelText: context.l10n.acctEmailAddress,
                hintText: 'you@example.com',
                prefixIcon: Icon(
                  Icons.email_outlined,
                  color: context.gearix.accent,
                ),
              ),
              validator: (value) => _emailValidator(context, value),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _password,
              obscureText: _obscure,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              onFieldSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: context.l10n.authPassword,
                hintText: context.l10n.authPasswordHint,
                prefixIcon: Icon(
                  Icons.lock_outline_rounded,
                  color: context.gearix.accent,
                ),
                suffixIcon: IconButton(
                  tooltip: _obscure
                      ? context.l10n.authShowPassword
                      : context.l10n.authHidePassword,
                  onPressed: () => setState(() => _obscure = !_obscure),
                  icon: Icon(
                    _obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
              validator: (value) => (value?.length ?? 0) < 6
                  ? context.l10n.authPasswordError
                  : null,
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: () =>
                    Navigator.pushNamed(context, AppRoutes.forgotPassword),
                child: Text(context.l10n.authForgotPasswordLink),
              ),
            ),
            GradientButton(
              label: context.l10n.authSignIn,
              onPressed: _busy ? null : _submit,
              loading: _busy,
            ),
            const SizedBox(height: 18),
            _DividerLabel(label: context.l10n.authOrContinueWith),
            const SizedBox(height: 14),
            _SocialSignInButtons(
              busy: _busy,
              onGoogle: () => _social(ExternalAuthProvider.google),
              onFacebook: () => _social(ExternalAuthProvider.facebook),
            ),
            const SizedBox(height: 18),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(context.l10n.authNoAccount),
                TextButton(
                  onPressed: () =>
                      Navigator.pushNamed(context, AppRoutes.signUp),
                  child: Text(context.l10n.authSignUp),
                ),
              ],
            ),
            TextButton(
              onPressed: () => Navigator.pushNamedAndRemoveUntil(
                context,
                AppRoutes.home,
                (_) => false,
              ),
              child: Text(context.l10n.authGuest),
            ),
          ],
        ),
      ),
    );
  }
}

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key, this.store});

  final AppStore? store;

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _validationAttempted = false;
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();
  bool _obscure = true;
  bool _accepted = true;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (!_accepted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.authAcceptTermsError)),
      );
      return;
    }
    setState(() => _validationAttempted = true);
    if (!validateGearixForm(_formKey)) return;
    final nameParts = _name.text.trim().split(RegExp(r'\s+'));
    if (nameParts.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.authFullNameRequired)),
      );
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    if (widget.store == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.authRequestFailed)));
      return;
    }
    setState(() => _busy = true);
    final success = await widget.store!.register(
      RegisterRequest(
        firstName: nameParts.first,
        lastName: nameParts.skip(1).join(' '),
        email: _email.text.trim().toLowerCase(),
        phoneNumber: _phone.text.replaceAll(RegExp(r'\s+'), ''),
        password: _password.text,
        confirmPassword: _confirmPassword.text,
      ),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.authRegistrationSuccess)),
      );
      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.signIn,
        (_) => false,
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _localizedAuthError(context, widget.store!.authenticationError),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AuthLayout(
      title: context.l10n.authCreateAccount,
      subtitle: context.l10n.authCreateAccountHint,
      logoSize: 92,
      child: Form(
        key: _formKey,
        autovalidateMode: _validationAttempted
            ? AutovalidateMode.onUserInteraction
            : AutovalidateMode.disabled,
        child: Column(
          children: [
            TextFormField(
              controller: _name,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.name],
              decoration: InputDecoration(
                labelText: context.l10n.acctFullName,
                prefixIcon: Icon(
                  Icons.person_outline_rounded,
                  color: context.gearix.accent,
                ),
              ),
              validator: (value) =>
                  (value?.trim().split(RegExp(r'\s+')).length ?? 0) < 2
                  ? context.l10n.authFullNameRequired
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _email,
              textDirection: TextDirection.ltr,
              textInputAction: TextInputAction.next,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: InputDecoration(
                labelText: context.l10n.acctEmailAddress,
                prefixIcon: Icon(
                  Icons.email_outlined,
                  color: context.gearix.accent,
                ),
              ),
              validator: (value) => _emailValidator(context, value),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              textDirection: TextDirection.ltr,
              textInputAction: TextInputAction.next,
              keyboardType: TextInputType.phone,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]')),
              ],
              autofillHints: const [AutofillHints.telephoneNumber],
              decoration: InputDecoration(
                labelText: context.l10n.acctPhoneNumber,
                prefixIcon: Icon(
                  Icons.phone_outlined,
                  color: context.gearix.accent,
                ),
              ),
              validator: (value) {
                final phone = value?.replaceAll(RegExp(r'\s+'), '') ?? '';
                return phone.isEmpty ||
                        RegExp(r'^(010|011|012|015)\d{8}$').hasMatch(phone)
                    ? null
                    : context.l10n.authPhoneInvalid;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _password,
              obscureText: _obscure,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.newPassword],
              onFieldSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: context.l10n.authPassword,
                hintText: context.l10n.authPasswordMinimum,
                prefixIcon: Icon(
                  Icons.lock_outline_rounded,
                  color: context.gearix.accent,
                ),
                suffixIcon: IconButton(
                  tooltip: _obscure
                      ? context.l10n.authShowPassword
                      : context.l10n.authHidePassword,
                  onPressed: () => setState(() => _obscure = !_obscure),
                  icon: Icon(
                    _obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
              validator: (value) => _passwordValid(value ?? '')
                  ? null
                  : context.l10n.authPasswordRequirements,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _confirmPassword,
              obscureText: _obscure,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.newPassword],
              onFieldSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: context.l10n.authConfirmPassword,
                prefixIcon: Icon(
                  Icons.lock_reset_rounded,
                  color: context.gearix.accent,
                ),
              ),
              validator: (value) => value != _password.text
                  ? context.l10n.authPasswordMismatch
                  : null,
            ),
            CheckboxListTile(
              value: _accepted,
              onChanged: (value) => setState(() => _accepted = value ?? false),
              activeColor: context.gearix.accent,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                context.l10n.authTermsConsent,
                style: TextStyle(fontSize: 12),
              ),
            ),
            GradientButton(
              label: context.l10n.authSignUp,
              onPressed: _busy ? null : _submit,
              loading: _busy,
            ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(context.l10n.authAlreadyHaveAccount),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(context.l10n.authSignIn),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _validationAttempted = false;
  final _email = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  void _submit() {
    setState(() => _validationAttempted = true);
    if (!validateGearixForm(_formKey)) return;
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.pushNamed(
      context,
      AppRoutes.verifyCode,
      arguments: _email.text.trim(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _AuthLayout(
      title: context.l10n.authForgotPassword,
      subtitle: context.l10n.authForgotPasswordHint,
      child: Form(
        key: _formKey,
        autovalidateMode: _validationAttempted
            ? AutovalidateMode.onUserInteraction
            : AutovalidateMode.disabled,
        child: Column(
          children: [
            TextFormField(
              controller: _email,
              textDirection: TextDirection.ltr,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.email],
              onFieldSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: context.l10n.acctEmailAddress,
                hintText: 'you@example.com',
                prefixIcon: Icon(
                  Icons.email_outlined,
                  color: context.gearix.accent,
                ),
              ),
              validator: (value) => _emailValidator(context, value),
            ),
            const SizedBox(height: 22),
            GradientButton(
              label: context.l10n.authSendCode,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class VerificationScreen extends StatefulWidget {
  const VerificationScreen({super.key, this.destination});

  final String? destination;

  @override
  State<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends State<VerificationScreen> {
  late final List<TextEditingController> _controllers;
  late final List<FocusNode> _focusNodes;

  @override
  void initState() {
    super.initState();
    _controllers = List.generate(4, (_) => TextEditingController());
    _focusNodes = List.generate(4, (_) => FocusNode());
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    for (final node in _focusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  bool get _complete =>
      _controllers.every((controller) => controller.text.isNotEmpty);

  void _onCodeChanged(int index, String value) {
    if (value.length > 1) {
      // A full pasted/autofilled code fills the group. A shorter paste starts
      // at the selected digit. The existing four-digit completion rule stays.
      final start = value.length == _controllers.length ? 0 : index;
      final count = value.length.clamp(0, _controllers.length - start);
      for (var digit = 0; digit < count; digit++) {
        _controllers[start + digit].text = value[digit];
      }
      final next = (start + count).clamp(0, _focusNodes.length - 1);
      _focusNodes[next].requestFocus();
    } else if (value.isNotEmpty && index < _focusNodes.length - 1) {
      _focusNodes[index + 1].requestFocus();
    } else if (value.isEmpty && index > 0) {
      _focusNodes[index - 1].requestFocus();
    }
    setState(() {});
  }

  void _verify() {
    if (!_complete) return;
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.pushReplacementNamed(context, AppRoutes.resetPassword);
  }

  @override
  Widget build(BuildContext context) {
    return _AuthLayout(
      title: context.l10n.authVerification,
      subtitle: context.l10n.authCodeDestination(
        widget.destination ?? context.l10n.authYourEmail,
      ),
      child: Column(
        children: [
          Semantics(
            label: context.l10n.authCodeSemantics,
            child: Row(
              textDirection: TextDirection.ltr,
              children: List.generate(4, (index) {
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(left: index == 0 ? 0 : 8),
                    child: TextField(
                      controller: _controllers[index],
                      textDirection: TextDirection.ltr,
                      focusNode: _focusNodes[index],
                      autofocus: index == 0,
                      keyboardType: TextInputType.number,
                      textInputAction: index == 3
                          ? TextInputAction.done
                          : TextInputAction.next,
                      autofillHints: index == 0
                          ? const [AutofillHints.oneTimeCode]
                          : null,
                      textAlign: TextAlign.center,
                      maxLength: 4,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: Theme.of(context).textTheme.headlineMedium,
                      decoration: const InputDecoration(counterText: ''),
                      onChanged: (value) => _onCodeChanged(index, value),
                      onSubmitted: (_) => index == 3
                          ? _verify()
                          : _focusNodes[index + 1].requestFocus(),
                    ),
                  ),
                );
              }),
            ),
          ),
          const SizedBox(height: 24),
          GradientButton(
            label: context.l10n.authVerify,
            onPressed: _complete ? _verify : null,
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: () => ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(context.l10n.authCodeSent))),
            child: Text(context.l10n.authResendCode),
          ),
        ],
      ),
    );
  }
}

class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _validationAttempted = false;
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureConfirmation = true;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _AuthLayout(
      title: context.l10n.authNewPassword,
      subtitle: context.l10n.authNewPasswordHint,
      child: Form(
        key: _formKey,
        autovalidateMode: _validationAttempted
            ? AutovalidateMode.onUserInteraction
            : AutovalidateMode.disabled,
        child: Column(
          children: [
            TextFormField(
              controller: _password,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.newPassword],
              decoration: InputDecoration(
                labelText: context.l10n.authNewPassword,
                hintText: context.l10n.authPasswordMinimum,
                prefixIcon: Icon(
                  Icons.lock_outline_rounded,
                  color: context.gearix.accent,
                ),
                suffixIcon: IconButton(
                  tooltip: _obscurePassword
                      ? context.l10n.authShowPassword
                      : context.l10n.authHidePassword,
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
              validator: (value) => (value?.length ?? 0) < 6
                  ? context.l10n.authPasswordError
                  : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _confirm,
              obscureText: _obscureConfirmation,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.newPassword],
              onFieldSubmitted: (_) => _savePassword(),
              decoration: InputDecoration(
                labelText: context.l10n.authConfirmPassword,
                prefixIcon: Icon(
                  Icons.lock_reset_rounded,
                  color: context.gearix.accent,
                ),
                suffixIcon: IconButton(
                  tooltip: _obscureConfirmation
                      ? context.l10n.authShowPasswordConfirmation
                      : context.l10n.authHidePasswordConfirmation,
                  onPressed: () => setState(
                    () => _obscureConfirmation = !_obscureConfirmation,
                  ),
                  icon: Icon(
                    _obscureConfirmation
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
              validator: (value) => value != _password.text
                  ? context.l10n.authPasswordMismatch
                  : null,
            ),
            const SizedBox(height: 22),
            GradientButton(
              label: context.l10n.authSavePassword,
              onPressed: _savePassword,
            ),
          ],
        ),
      ),
    );
  }

  void _savePassword() {
    setState(() => _validationAttempted = true);
    if (!validateGearixForm(_formKey)) return;
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.pushNamedAndRemoveUntil(context, AppRoutes.signIn, (_) => false);
  }
}

class _AuthLayout extends StatelessWidget {
  const _AuthLayout({
    required this.title,
    required this.subtitle,
    required this.child,
    this.logoSize = 108,
  });

  final String title;
  final String subtitle;
  final Widget child;
  final double logoSize;

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        systemNavigationBarColor: colors.background,
        systemNavigationBarIconBrightness: context.isDark
            ? Brightness.light
            : Brightness.dark,
      ),
      child: Scaffold(
        body: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 820;
              return Stack(
                children: [
                  if (!wide)
                    const Positioned.fill(
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: CurvedGradientBackdrop(height: 244),
                      ),
                    ),
                  SafeArea(
                    child: SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: EdgeInsets.fromLTRB(
                        wide ? 32 : 18,
                        wide ? 28 : 10,
                        wide ? 32 : 18,
                        32,
                      ),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight:
                              constraints.maxHeight -
                              MediaQuery.paddingOf(context).vertical -
                              (wide ? 60 : 42),
                        ),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1040),
                            child: wide
                                ? IntrinsicHeight(
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Expanded(
                                          child: _AuthBrandPanel(
                                            logoSize: logoSize + 26,
                                          ),
                                        ),
                                        const SizedBox(width: 24),
                                        Expanded(
                                          child: _AuthFormPanel(
                                            title: title,
                                            subtitle: subtitle,
                                            child: child,
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                : Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Align(
                                        alignment:
                                            AlignmentDirectional.centerStart,
                                        child: Navigator.canPop(context)
                                            ? IconButton(
                                                tooltip: context.l10n.authBack,
                                                onPressed: () =>
                                                    Navigator.maybePop(context),
                                                icon: const Icon(
                                                  Icons
                                                      .arrow_back_ios_new_rounded,
                                                  color: Colors.white,
                                                ),
                                              )
                                            : const SizedBox(height: 48),
                                      ),
                                      GearixEntrance(
                                        child: GearixBrandBadge(
                                          diameter: logoSize,
                                        ),
                                      ),
                                      const SizedBox(height: 22),
                                      _AuthFormPanel(
                                        title: title,
                                        subtitle: subtitle,
                                        child: child,
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _AuthBrandPanel extends StatelessWidget {
  const _AuthBrandPanel({required this.logoSize});

  final double logoSize;

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    return GearixEntrance(
      child: Container(
        constraints: const BoxConstraints(minHeight: 580),
        padding: const EdgeInsets.all(40),
        decoration: ShapeDecoration(
          gradient: colors.brandGradient,
          shape: const GearixCutBorder(radius: 22, cut: 32),
          shadows: [
            BoxShadow(
              color: colors.primary.withValues(alpha: .2),
              blurRadius: 32,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: Stack(
          children: [
            if (Navigator.canPop(context))
              Align(
                alignment: AlignmentDirectional.topStart,
                child: IconButton.filledTonal(
                  tooltip: context.l10n.authBack,
                  onPressed: () => Navigator.maybePop(context),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: .1),
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.arrow_back_ios_new_rounded),
                ),
              ),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GearixBrandBadge(diameter: logoSize),
                  const SizedBox(height: 30),
                  Text(
                    context.l10n.authBuildTitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.4,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    context.l10n.authBuildHint,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .74),
                      fontSize: 13.5,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AuthFormPanel extends StatelessWidget {
  const _AuthFormPanel({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GearixEntrance(
      delay: const Duration(milliseconds: 80),
      child: GearixSectionCard(
        padding: const EdgeInsets.fromLTRB(24, 26, 24, 24),
        child: AutofillGroup(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineLarge,
              ),
              const SizedBox(height: 7),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: context.gearix.textSecondary,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 26),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class _DividerLabel extends StatelessWidget {
  const _DividerLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(child: Divider()),
        Flexible(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, style: Theme.of(context).textTheme.bodySmall),
            ),
          ),
        ),
        const Expanded(child: Divider()),
      ],
    );
  }
}

class _SocialSignInButtons extends StatelessWidget {
  const _SocialSignInButtons({
    required this.onGoogle,
    required this.onFacebook,
    this.busy = false,
  });

  final VoidCallback onGoogle;
  final VoidCallback onFacebook;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final google = OutlinedButton.icon(
      onPressed: busy ? null : onGoogle,
      icon: const Text(
        'G',
        style: TextStyle(
          color: Color(0xFF4285F4),
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
      label: Text(context.l10n.authGoogle),
    );
    final facebook = OutlinedButton.icon(
      onPressed: busy ? null : onFacebook,
      icon: const Icon(Icons.facebook_rounded),
      label: Text(context.l10n.authFacebook),
    );
    final highTextScale = MediaQuery.textScalerOf(context).scale(1) > 1.8;
    if (highTextScale) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [google, const SizedBox(height: 10), facebook],
      );
    }
    return Row(
      children: [
        Expanded(child: google),
        const SizedBox(width: 12),
        Expanded(child: facebook),
      ],
    );
  }
}

String? _emailValidator(BuildContext context, String? value) {
  final email = value?.trim() ?? '';
  if (!RegExp(
    r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$',
    caseSensitive: false,
  ).hasMatch(email)) {
    return context.l10n.authEmailError;
  }
  return null;
}

bool _passwordValid(String password) =>
    password.length >= 6 &&
    RegExp(r'[a-z]').hasMatch(password) &&
    RegExp(r'[A-Z]').hasMatch(password) &&
    RegExp(r'\d').hasMatch(password) &&
    RegExp(r'[^A-Za-z0-9]').hasMatch(password);

String _localizedAuthError(BuildContext context, String? code) =>
    switch (code) {
      'invalidCredentials' => context.l10n.authInvalidCredentials,
      'duplicateAccount' => context.l10n.authDuplicateAccount,
      'serverValidation' => context.l10n.authServerValidation,
      'networkFailure' => context.l10n.authNetworkFailure,
      'timeout' => context.l10n.authTimeout,
      'providerUnavailable' => context.l10n.authProviderUnavailable,
      _ => context.l10n.authRequestFailed,
    };
