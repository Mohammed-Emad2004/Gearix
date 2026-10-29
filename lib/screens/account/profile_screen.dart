import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';

import '../../theme/app_theme.dart';
import '../../widgets/app_chrome.dart';
import '../../widgets/gearix_account_ui.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _email;
  late final TextEditingController _phone;
  late final TextEditingController _city;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: 'Gearix Customer');
    _email = TextEditingController(text: 'customer@gearix.app');
    _phone = TextEditingController(text: '+20 100 000 0000');
    _city = TextEditingController(text: 'Cairo, Egypt');
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _city.dispose();
    super.dispose();
  }

  void _save() {
    FocusManager.instance.primaryFocus?.unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.l10n.acctProfileSaved),
        behavior: SnackBarBehavior.floating,
      ),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    return Scaffold(
      backgroundColor: colors.background,
      body: Column(
        children: [
          GradientHeader(title: context.l10n.acctEditProfileTitle, height: 74),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: EdgeInsets.fromLTRB(
                    constraints.maxWidth >= 700 ? 24 : 16,
                    20,
                    constraints.maxWidth >= 700 ? 24 : 16,
                    32,
                  ),
                  child: GearixContentWidth(
                    maxWidth: 900,
                    child: GearixEntrance(
                      child: GearixResponsiveSplit(
                        breakpoint: 680,
                        primaryFlex: 2,
                        secondaryFlex: 3,
                        primary: const _ProfileIdentityCard(),
                        secondary: GearixSectionCard(
                          padding: const EdgeInsets.all(20),
                          child: AutofillGroup(
                            child: Form(
                              key: _formKey,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  GearixSectionLabel(
                                    title: context.l10n.acctPersonalDetails,
                                    subtitle:
                                        context.l10n.acctPersonalDetailsHint,
                                    icon: Icons.badge_outlined,
                                  ),
                                  DirectionalInput(
                                    controller: _name,
                                    builder: (direction) => TextFormField(
                                      controller: _name,
                                      textDirection: direction,
                                      textInputAction: TextInputAction.next,
                                      autofillHints: const [AutofillHints.name],
                                      decoration: InputDecoration(
                                        labelText: context.l10n.acctFullName,
                                        prefixIcon: Icon(
                                          Icons.person_outline_rounded,
                                          color: colors.accent,
                                        ),
                                      ),
                                      validator: (value) =>
                                          (value?.trim().length ?? 0) < 2
                                          ? context.l10n.acctFullNameError
                                          : null,
                                    ),
                                  ),
                                  const SizedBox(height: 15),
                                  TextFormField(
                                    controller: _email,
                                    textDirection: TextDirection.ltr,
                                    keyboardType: TextInputType.emailAddress,
                                    textInputAction: TextInputAction.next,
                                    autofillHints: const [AutofillHints.email],
                                    decoration: InputDecoration(
                                      labelText: context.l10n.acctEmailAddress,
                                      prefixIcon: Icon(
                                        Icons.email_outlined,
                                        color: colors.accent,
                                      ),
                                    ),
                                    validator: (value) =>
                                        RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                            .hasMatch(value?.trim() ?? '')
                                        ? null
                                        : context.l10n.acctEmailError,
                                  ),
                                  const SizedBox(height: 15),
                                  TextFormField(
                                    controller: _phone,
                                    textDirection: TextDirection.ltr,
                                    keyboardType: TextInputType.phone,
                                    textInputAction: TextInputAction.next,
                                    autofillHints: const [
                                      AutofillHints.telephoneNumber,
                                    ],
                                    decoration: InputDecoration(
                                      labelText: context.l10n.acctPhoneNumber,
                                      prefixIcon: Icon(
                                        Icons.phone_outlined,
                                        color: colors.accent,
                                      ),
                                    ),
                                    validator: (value) =>
                                        (value?.trim().length ?? 0) < 8
                                        ? context.l10n.acctPhoneError
                                        : null,
                                  ),
                                  const SizedBox(height: 15),
                                  DirectionalInput(
                                    controller: _city,
                                    builder: (direction) => TextFormField(
                                      controller: _city,
                                      textDirection: direction,
                                      textInputAction: TextInputAction.done,
                                      autofillHints: const [
                                        AutofillHints.addressCity,
                                      ],
                                      onFieldSubmitted: (_) => _save(),
                                      decoration: InputDecoration(
                                        labelText: context.l10n.acctCityRegion,
                                        prefixIcon: Icon(
                                          Icons.location_city_rounded,
                                          color: colors.accent,
                                        ),
                                      ),
                                      validator: (value) =>
                                          (value?.trim().isEmpty ?? true)
                                          ? context.l10n.acctCityRegionError
                                          : null,
                                    ),
                                  ),
                                  const SizedBox(height: 24),
                                  GradientButton(
                                    label: context.l10n.acctSaveChanges,
                                    icon: Icons.check_rounded,
                                    onPressed: _save,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileIdentityCard extends StatelessWidget {
  const _ProfileIdentityCard();

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    return GearixSectionCard(
      highlighted: true,
      padding: const EdgeInsets.all(22),
      child: Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 104,
                height: 104,
                decoration: BoxDecoration(
                  gradient: colors.brandGradient,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: colors.accent.withValues(alpha: .5),
                    width: 2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: colors.accent.withValues(alpha: .2),
                      blurRadius: 22,
                    ),
                  ],
                ),
                child: const Center(
                  child: Text(
                    'GC',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              PositionedDirectional(
                end: -4,
                bottom: -2,
                child: IconButton.filled(
                  tooltip: context.l10n.acctChangePhoto,
                  onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(context.l10n.acctPhotoComingSoon),
                      behavior: SnackBarBehavior.floating,
                    ),
                  ),
                  style: IconButton.styleFrom(
                    backgroundColor: colors.accent,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.camera_alt_rounded, size: 18),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            'Gearix Customer',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          GearixStatusChip(
            label: context.l10n.acctVerifiedAccount,
            color: colors.success,
            icon: Icons.verified_rounded,
          ),
          const SizedBox(height: 20),
          Divider(color: colors.border),
          const SizedBox(height: 10),
          _IdentityHint(
            icon: Icons.lock_outline_rounded,
            text: context.l10n.acctPersonalPrivacy,
          ),
        ],
      ),
    );
  }
}

class _IdentityHint extends StatelessWidget {
  const _IdentityHint({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: colors.accent, size: 18),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: 12,
              height: 1.45,
            ),
          ),
        ),
      ],
    );
  }
}
