import 'package:flutter/material.dart';

import '../../state/app_store.dart';
import '../../theme/app_theme.dart';
import '../../theme/gearix_shapes.dart';
import '../../widgets/app_chrome.dart';
import '../../widgets/gearix_account_ui.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.store});

  final AppStore? store;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _pushNotifications = true;
  bool _orderUpdates = true;
  bool _promotions = false;
  String _language = 'English';

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    final themeMode = widget.store?.themeMode ?? ThemeMode.system;
    return Scaffold(
      backgroundColor: colors.background,
      body: Column(
        children: [
          const GradientHeader(title: 'Settings', height: 74),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final padding = constraints.maxWidth >= 700 ? 24.0 : 16.0;
                final appearance = _AppearanceSection(
                  themeMode: themeMode,
                  onChanged: widget.store?.setThemeMode,
                );
                final notifications = _NotificationsSection(
                  pushNotifications: _pushNotifications,
                  orderUpdates: _orderUpdates,
                  promotions: _promotions,
                  onPushChanged: (value) =>
                      setState(() => _pushNotifications = value),
                  onOrderChanged: (value) =>
                      setState(() => _orderUpdates = value),
                  onPromotionsChanged: (value) =>
                      setState(() => _promotions = value),
                );
                final regional = _RegionalSection(
                  language: _language,
                  onLanguageChanged: (value) =>
                      setState(() => _language = value),
                );
                final legal = const _LegalSection();
                return SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(padding, 18, padding, 32),
                  child: GearixContentWidth(
                    maxWidth: 980,
                    child: GearixEntrance(
                      child: constraints.maxWidth >= 760
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    children: [
                                      appearance,
                                      const SizedBox(height: 20),
                                      regional,
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 20),
                                Expanded(
                                  child: Column(
                                    children: [
                                      notifications,
                                      const SizedBox(height: 20),
                                      legal,
                                    ],
                                  ),
                                ),
                              ],
                            )
                          : Column(
                              children: [
                                appearance,
                                const SizedBox(height: 20),
                                notifications,
                                const SizedBox(height: 20),
                                regional,
                                const SizedBox(height: 20),
                                legal,
                              ],
                            ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AppearanceSection extends StatelessWidget {
  const _AppearanceSection({required this.themeMode, required this.onChanged});

  final ThemeMode themeMode;
  final ValueChanged<ThemeMode>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const GearixSectionLabel(
          title: 'Appearance',
          subtitle: 'Choose how Gearix looks on this device.',
          icon: Icons.palette_outlined,
        ),
        GearixSectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Theme mode',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _ThemeChoice(
                      label: 'System',
                      icon: Icons.brightness_auto_rounded,
                      selected: themeMode == ThemeMode.system,
                      onTap: () => onChanged?.call(ThemeMode.system),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _ThemeChoice(
                      label: 'Dark',
                      icon: Icons.dark_mode_rounded,
                      selected: themeMode == ThemeMode.dark,
                      onTap: () => onChanged?.call(ThemeMode.dark),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _ThemeChoice(
                      label: 'Light',
                      icon: Icons.light_mode_rounded,
                      selected: themeMode == ThemeMode.light,
                      onTap: () => onChanged?.call(ThemeMode.light),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ThemeChoice extends StatelessWidget {
  const _ThemeChoice({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return Semantics(
      button: true,
      selected: selected,
      label: '$label theme',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          customBorder: const GearixCutBorder(radius: 11, cut: 11),
          child: AnimatedContainer(
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 220),
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
            decoration: ShapeDecoration(
              color: selected
                  ? colors.primary.withValues(alpha: .14)
                  : colors.subtleFill,
              shape: GearixCutBorder(
                radius: 11,
                cut: 11,
                side: BorderSide(
                  color: selected ? colors.primary : colors.border,
                  width: selected ? 1.5 : 1,
                ),
              ),
            ),
            child: Column(
              children: [
                AnimatedSwitcher(
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  child: Icon(
                    selected ? Icons.check_circle_rounded : icon,
                    key: ValueKey(selected),
                    size: 21,
                    color: selected ? colors.primary : colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: selected ? colors.primary : colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NotificationsSection extends StatelessWidget {
  const _NotificationsSection({
    required this.pushNotifications,
    required this.orderUpdates,
    required this.promotions,
    required this.onPushChanged,
    required this.onOrderChanged,
    required this.onPromotionsChanged,
  });

  final bool pushNotifications;
  final bool orderUpdates;
  final bool promotions;
  final ValueChanged<bool> onPushChanged;
  final ValueChanged<bool> onOrderChanged;
  final ValueChanged<bool> onPromotionsChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const GearixSectionLabel(
          title: 'Notifications',
          subtitle: 'Control the alerts you receive.',
          icon: Icons.notifications_outlined,
        ),
        GearixSectionCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _SettingsSwitch(
                icon: Icons.notifications_active_outlined,
                title: 'Push notifications',
                subtitle: 'Hardware deals and Gearix news',
                value: pushNotifications,
                onChanged: onPushChanged,
              ),
              const Divider(height: 1, indent: 68),
              _SettingsSwitch(
                icon: Icons.local_shipping_outlined,
                title: 'Order status alerts',
                subtitle: 'Shipping and delivery updates',
                value: orderUpdates,
                onChanged: onOrderChanged,
              ),
              const Divider(height: 1, indent: 68),
              _SettingsSwitch(
                icon: Icons.local_offer_outlined,
                title: 'Promotional emails',
                subtitle: 'Special discounts and coupons',
                value: promotions,
                onChanged: onPromotionsChanged,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SettingsSwitch extends StatelessWidget {
  const _SettingsSwitch({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    return SwitchListTile.adaptive(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
      secondary: GearixIconPanel(icon: icon, size: 40, iconSize: 20),
      value: value,
      activeThumbColor: colors.accent,
      title: Text(
        title,
        style: TextStyle(
          color: colors.textPrimary,
          fontWeight: FontWeight.w700,
          fontSize: 13.5,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(color: colors.textSecondary, fontSize: 11.5),
      ),
      onChanged: onChanged,
    );
  }
}

class _RegionalSection extends StatelessWidget {
  const _RegionalSection({
    required this.language,
    required this.onLanguageChanged,
  });

  final String language;
  final ValueChanged<String> onLanguageChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const GearixSectionLabel(
          title: 'Region & display',
          icon: Icons.language_rounded,
        ),
        GearixSectionCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 3,
                ),
                leading: const GearixIconPanel(
                  icon: Icons.translate_rounded,
                  size: 40,
                  iconSize: 20,
                ),
                title: const Text(
                  'Language',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
                trailing: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: language,
                    dropdownColor: colors.card,
                    borderRadius: BorderRadius.circular(12),
                    items: const [
                      DropdownMenuItem(
                        value: 'English',
                        child: Text('English'),
                      ),
                      DropdownMenuItem(value: 'Arabic', child: Text('العربية')),
                    ],
                    onChanged: (value) {
                      if (value != null) onLanguageChanged(value);
                    },
                  ),
                ),
              ),
              const Divider(height: 1, indent: 68),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 3,
                ),
                leading: const GearixIconPanel(
                  icon: Icons.payments_outlined,
                  size: 40,
                  iconSize: 20,
                ),
                title: const Text(
                  'Currency',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
                trailing: Text(
                  'EGP',
                  style: TextStyle(
                    color: colors.accent,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LegalSection extends StatelessWidget {
  const _LegalSection();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const GearixSectionLabel(
          title: 'Legal & app',
          icon: Icons.gavel_outlined,
        ),
        GearixSectionCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _LegalTile(
                icon: Icons.description_outlined,
                title: 'Terms of Service',
                body: 'By using Gearix, you agree to our purchase terms, official manufacturer warranty process, and returns within 14 days of delivery.',
              ),
              const Divider(height: 1, indent: 68),
              _LegalTile(
                icon: Icons.privacy_tip_outlined,
                title: 'Privacy Policy',
                body: 'Gearix collects only the information required to securely deliver orders and improve your hardware shopping experience.',
              ),
              const Divider(height: 1, indent: 68),
              const ListTile(
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 3,
                ),
                leading: GearixIconPanel(
                  icon: Icons.info_outline_rounded,
                  size: 40,
                  iconSize: 20,
                ),
                title: Text(
                  'App version',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
                trailing: Text(
                  '1.0.0',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LegalTile extends StatelessWidget {
  const _LegalTile({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
      leading: GearixIconPanel(icon: icon, size: 40, iconSize: 20),
      title: Text(
        title,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
      ),
      trailing: Icon(Icons.chevron_right_rounded, color: colors.textSecondary),
      onTap: () => showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: GearixIconPanel(icon: icon, size: 48, iconSize: 24),
          title: Text(title),
          content: Text(body),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }
}
