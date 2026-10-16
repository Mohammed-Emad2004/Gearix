import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../navigation/app_routes.dart';
import '../../navigation/main_navigation.dart';
import '../../state/app_store.dart';
import '../../theme/app_theme.dart';
import '../../theme/gearix_shapes.dart';
import '../../widgets/app_chrome.dart';
import '../../widgets/gearix_account_ui.dart';
import '../orders/orders_screen.dart';

class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key, required this.store});

  final AppStore store;

  void _confirmSignOut(BuildContext context) {
    final colors = context.gearix;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: GearixIconPanel(
          icon: Icons.logout_rounded,
          color: colors.error,
          size: 48,
          iconSize: 24,
        ),
        title: const Text('Sign out of Gearix?'),
        content: const Text(
          'Your cart stays on this device, and you can sign back in at any time.',
          textAlign: TextAlign.center,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Stay signed in'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: colors.error),
            onPressed: () {
              Navigator.pop(dialogContext);
              Navigator.pushNamedAndRemoveUntil(
                context,
                AppRoutes.signIn,
                (_) => false,
              );
            },
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text('Sign out'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: colors.background,
        body: Column(
          children: [
            const GradientHeader(title: 'My Account', height: 74),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final horizontal = constraints.maxWidth >= 700 ? 24.0 : 16.0;
                  return SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      horizontal,
                      18,
                      horizontal,
                      28,
                    ),
                    child: GearixContentWidth(
                      maxWidth: 1040,
                      child: GearixEntrance(
                        child: GearixResponsiveSplit(
                          breakpoint: 760,
                          primaryFlex: 4,
                          secondaryFlex: 5,
                          primary: Column(
                            children: [
                              _ProfileHero(
                                onEdit: () => Navigator.pushNamed(
                                  context,
                                  AppRoutes.profile,
                                ),
                              ),
                              const SizedBox(height: 14),
                              AnimatedBuilder(
                                animation: store,
                                builder: (context, _) => Row(
                                  children: [
                                    Expanded(
                                      child: _StatCard(
                                        label: 'Orders',
                                        value: '${mockOrders.length}',
                                        icon: Icons.local_shipping_outlined,
                                        onTap: () => Navigator.pushNamed(
                                          context,
                                          AppRoutes.orders,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: _StatCard(
                                        label: 'Addresses',
                                        value: '${store.addresses.length}',
                                        icon: Icons.location_on_outlined,
                                        onTap: () => Navigator.pushNamed(
                                          context,
                                          AppRoutes.addresses,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: _StatCard(
                                        label: 'Wishlist',
                                        value:
                                            '${store.favoriteProducts.length}',
                                        icon: Icons.favorite_border_rounded,
                                        onTap: () => Navigator.pushNamed(
                                          context,
                                          AppRoutes.favorites,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                              const _MemberBenefitCard(),
                            ],
                          ),
                          secondary: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const GearixSectionLabel(
                                title: 'Your Gearix',
                                subtitle:
                                    'Orders, saved gear, and delivery details',
                              ),
                              GearixSectionCard(
                                padding: EdgeInsets.zero,
                                child: Column(
                                  children: [
                                    _MenuTile(
                                      icon: Icons.receipt_long_outlined,
                                      title: 'My Orders',
                                      subtitle:
                                          'History, tracking, and receipts',
                                      onTap: () => Navigator.pushNamed(
                                        context,
                                        AppRoutes.orders,
                                      ),
                                    ),
                                    const Divider(height: 1, indent: 68),
                                    _MenuTile(
                                      icon: Icons.location_on_outlined,
                                      title: 'Shipping Addresses',
                                      subtitle: 'Saved delivery locations',
                                      onTap: () => Navigator.pushNamed(
                                        context,
                                        AppRoutes.addresses,
                                      ),
                                    ),
                                    const Divider(height: 1, indent: 68),
                                    _MenuTile(
                                      icon: Icons.favorite_border_rounded,
                                      title: 'Favorites & Wishlist',
                                      subtitle: 'Hardware saved for later',
                                      onTap: () => Navigator.pushNamed(
                                        context,
                                        AppRoutes.favorites,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 20),
                              const GearixSectionLabel(
                                title: 'Support & preferences',
                              ),
                              GearixSectionCard(
                                padding: EdgeInsets.zero,
                                child: Column(
                                  children: [
                                    _MenuTile(
                                      icon: Icons.tune_rounded,
                                      title: 'Settings',
                                      subtitle:
                                          'Theme and notification preferences',
                                      onTap: () => Navigator.pushNamed(
                                        context,
                                        AppRoutes.settings,
                                      ),
                                    ),
                                    const Divider(height: 1, indent: 68),
                                    _MenuTile(
                                      icon: Icons.info_outline_rounded,
                                      title: 'About Gearix',
                                      subtitle:
                                          'Our promise and hardware guarantee',
                                      onTap: () => Navigator.pushNamed(
                                        context,
                                        AppRoutes.about,
                                      ),
                                    ),
                                    const Divider(height: 1, indent: 68),
                                    _MenuTile(
                                      icon: Icons.headset_mic_outlined,
                                      title: 'Contact Support',
                                      subtitle:
                                          'Talk to our hardware specialists',
                                      onTap: () => Navigator.pushNamed(
                                        context,
                                        AppRoutes.contact,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: colors.error,
                                  side: BorderSide(
                                    color: colors.error.withValues(alpha: .55),
                                  ),
                                ),
                                onPressed: () => _confirmSignOut(context),
                                icon: const Icon(
                                  Icons.logout_rounded,
                                  size: 19,
                                ),
                                label: const Text('Sign Out'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
        bottomNavigationBar: AnimatedBuilder(
          animation: store,
          builder: (context, _) => GearixBottomBar(
            current: MainDestination.account,
            cartCount: store.cartItemCount,
            onSelected: (destination) =>
                openMainDestination(context, destination),
          ),
        ),
      ),
    );
  }
}

class _ProfileHero extends StatelessWidget {
  const _ProfileHero({required this.onEdit});

  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: ShapeDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colors.primary.withValues(alpha: context.isDark ? .24 : .13),
            colors.card,
            colors.accent.withValues(alpha: context.isDark ? .07 : .05),
          ],
        ),
        shape: GearixCutBorder(
          radius: 16,
          cut: 22,
          side: BorderSide(color: colors.primary.withValues(alpha: .38)),
        ),
      ),
      child: Row(
        children: [
          Semantics(
            label: 'Profile initials G C',
            image: true,
            child: Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                gradient: colors.brandGradient,
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: .28),
                  width: 2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: colors.primary.withValues(alpha: .24),
                    blurRadius: 16,
                  ),
                ],
              ),
              child: const Center(
                child: Text(
                  'GC',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Gearix Customer',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  'customer@gearix.app',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colors.textSecondary, fontSize: 12.5),
                ),
                const SizedBox(height: 8),
                GearixStatusChip(
                  label: 'Verified member',
                  color: colors.success,
                  icon: Icons.verified_rounded,
                ),
              ],
            ),
          ),
          IconButton.filledTonal(
            tooltip: 'Edit profile',
            onPressed: onEdit,
            style: IconButton.styleFrom(
              backgroundColor: colors.primary.withValues(alpha: .12),
              foregroundColor: colors.primary,
            ),
            icon: const Icon(Icons.edit_outlined, size: 20),
          ),
        ],
      ),
    );
  }
}

class _MemberBenefitCard extends StatelessWidget {
  const _MemberBenefitCard();

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    return GearixSectionCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          const GearixIconPanel(icon: Icons.shield_outlined),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Protected Gearix account',
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
                Text(
                  'Secure checkout and official warranty records',
                  style: TextStyle(
                    color: colors.textSecondary,
                    fontSize: 11.5,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    return Semantics(
      button: true,
      label: '$label, $value',
      child: Material(
        color: colors.card,
        shape: GearixCutBorder(
          radius: 12,
          cut: 13,
          side: BorderSide(color: colors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 5),
            child: Column(
              children: [
                Icon(icon, color: colors.accent, size: 21),
                const SizedBox(height: 5),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: colors.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    return ListTile(
      minVerticalPadding: 10,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      leading: GearixIconPanel(icon: icon, size: 40, iconSize: 20),
      title: Text(
        title,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 14,
          color: colors.textPrimary,
        ),
      ),
      subtitle: Text(
        subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 11.5, color: colors.textSecondary),
      ),
      trailing: Icon(Icons.chevron_right_rounded, color: colors.textSecondary),
      onTap: onTap,
    );
  }
}
