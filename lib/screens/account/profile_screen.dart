import 'package:flutter/material.dart';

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
      const SnackBar(
        content: Text('Profile information updated successfully'),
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
          const GradientHeader(title: 'Edit Profile', height: 74),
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
                                  const GearixSectionLabel(
                                    title: 'Personal details',
                                    subtitle: 'Keep your contact and delivery information current.',
                                    icon: Icons.badge_outlined,
                                  ),
                                  TextFormField(
                                    controller: _name,
                                    textInputAction: TextInputAction.next,
                                    autofillHints: const [AutofillHints.name],
                                    decoration: InputDecoration(
                                      labelText: 'Full name',
                                      prefixIcon: Icon(
                                        Icons.person_outline_rounded,
                                        color: colors.accent,
                                      ),
                                    ),
                                    validator: (value) =>
                                        (value?.trim().length ?? 0) < 2
                                        ? 'Enter your full name'
                                        : null,
                                  ),
                                  const SizedBox(height: 15),
                                  TextFormField(
                                    controller: _email,
                                    keyboardType: TextInputType.emailAddress,
                                    textInputAction: TextInputAction.next,
                                    autofillHints: const [AutofillHints.email],
                                    decoration: InputDecoration(
                                      labelText: 'Email address',
                                      prefixIcon: Icon(
                                        Icons.email_outlined,
                                        color: colors.accent,
                                      ),
                                    ),
                                    validator: (value) =>
                                        RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                            .hasMatch(value?.trim() ?? '')
                                        ? null
                                        : 'Enter a valid email address',
                                  ),
                                  const SizedBox(height: 15),
                                  TextFormField(
                                    controller: _phone,
                                    keyboardType: TextInputType.phone,
                                    textInputAction: TextInputAction.next,
                                    autofillHints: const [
                                      AutofillHints.telephoneNumber,
                                    ],
                                    decoration: InputDecoration(
                                      labelText: 'Phone number',
                                      prefixIcon: Icon(
                                        Icons.phone_outlined,
                                        color: colors.accent,
                                      ),
                                    ),
                                    validator: (value) =>
                                        (value?.trim().length ?? 0) < 8
                                        ? 'Enter a valid phone number'
                                        : null,
                                  ),
                                  const SizedBox(height: 15),
                                  TextFormField(
                                    controller: _city,
                                    textInputAction: TextInputAction.done,
                                    autofillHints: const [
                                      AutofillHints.addressCity,
                                    ],
                                    onFieldSubmitted: (_) => _save(),
                                    decoration: InputDecoration(
                                      labelText: 'City / Region',
                                      prefixIcon: Icon(
                                        Icons.location_city_rounded,
                                        color: colors.accent,
                                      ),
                                    ),
                                    validator: (value) =>
                                        (value?.trim().isEmpty ?? true)
                                        ? 'Enter your city or region'
                                        : null,
                                  ),
                                  const SizedBox(height: 24),
                                  GradientButton(
                                    label: 'Save Changes',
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
              Positioned(
                right: -4,
                bottom: -2,
                child: IconButton.filled(
                  tooltip: 'Change profile photo',
                  onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Profile photo selection is coming soon.'),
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
            label: 'Verified account',
            color: colors.success,
            icon: Icons.verified_rounded,
          ),
          const SizedBox(height: 20),
          Divider(color: colors.border),
          const SizedBox(height: 10),
          _IdentityHint(
            icon: Icons.lock_outline_rounded,
            text: 'Your personal details are used only for secure checkout and delivery.',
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
