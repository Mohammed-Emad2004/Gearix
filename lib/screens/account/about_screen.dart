import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../theme/gearix_shapes.dart';
import '../../widgets/app_chrome.dart';
import '../../widgets/gearix_account_ui.dart';
import '../../widgets/hardware_illustrations.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static const _features = [
    (
      icon: Icons.verified_rounded,
      title: '100% genuine products',
      subtitle: 'Sourced from authorized distributors with official manufacturer warranty.',
    ),
    (
      icon: Icons.local_shipping_rounded,
      title: 'Fast, secure delivery',
      subtitle: 'Reliable door-to-door delivery across Cairo, Giza, and every governorate.',
    ),
    (
      icon: Icons.support_agent_rounded,
      title: 'Expert technical support',
      subtitle: 'Hardware specialists help you choose compatible parts and the right setup.',
    ),
    (
      icon: Icons.assignment_return_rounded,
      title: '14-day return guarantee',
      subtitle: 'Straightforward replacement or refund support for eligible defective items.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    return Scaffold(
      backgroundColor: colors.background,
      body: Column(
        children: [
          const GradientHeader(title: 'About Gearix', height: 74),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final horizontal = constraints.maxWidth >= 700 ? 24.0 : 16.0;
                return SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(horizontal, 18, horizontal, 30),
                  child: GearixContentWidth(
                    maxWidth: 980,
                    child: GearixEntrance(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const _AboutHero(),
                          const SizedBox(height: 22),
                          const GearixSectionLabel(
                            title: 'The Gearix promise',
                            subtitle: 'Premium hardware backed by people who understand it.',
                            icon: Icons.bolt_rounded,
                          ),
                          LayoutBuilder(
                            builder: (context, innerConstraints) {
                              final twoColumns =
                                  innerConstraints.maxWidth >= 680;
                              final cardWidth = twoColumns
                                  ? (innerConstraints.maxWidth - 14) / 2
                                  : innerConstraints.maxWidth;
                              return Wrap(
                                spacing: 14,
                                runSpacing: 14,
                                children: List.generate(_features.length, (
                                  index,
                                ) {
                                  final feature = _features[index];
                                  return SizedBox(
                                    width: cardWidth,
                                    child: GearixEntrance(
                                      delay: Duration(
                                        milliseconds: 60 + index * 45,
                                      ),
                                      child: _AboutFeatureCard(
                                        icon: feature.icon,
                                        title: feature.title,
                                        subtitle: feature.subtitle,
                                      ),
                                    ),
                                  );
                                }),
                              );
                            },
                          ),
                          const SizedBox(height: 24),
                          GearixSectionCard(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 16,
                            ),
                            child: Row(
                              children: [
                                const GearixIconPanel(
                                  icon: Icons.security_rounded,
                                  size: 48,
                                  iconSize: 24,
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Built for hardware enthusiasts',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        'Every product page, checkout step, and support channel is designed to make complex hardware decisions feel clear.',
                                        style: TextStyle(
                                          color: colors.textSecondary,
                                          fontSize: 12.5,
                                          height: 1.4,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),
                          Text(
                            'Gearix  •  Version 1.0.0',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: colors.accent,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              letterSpacing: .35,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '© 2026 Gearix Technology Systems S.A.E.\nAll rights reserved.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: colors.textSecondary,
                              fontSize: 11.5,
                              height: 1.4,
                            ),
                          ),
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

class _AboutHero extends StatelessWidget {
  const _AboutHero();

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
      decoration: ShapeDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colors.primary.withValues(alpha: context.isDark ? .24 : .14),
            colors.card,
            colors.accent.withValues(alpha: .08),
          ],
        ),
        shape: GearixCutBorder(
          radius: 18,
          cut: 26,
          side: BorderSide(color: colors.primary.withValues(alpha: .38)),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 520;
          final brand = const GearixBrandBadge(diameter: 112);
          final copy = Column(
            crossAxisAlignment: compact
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              Text(
                'GEARIX HARDWARE',
                textAlign: compact ? TextAlign.center : TextAlign.start,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 23,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .8,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Your trusted destination for premium computing and technology hardware in Egypt.',
                textAlign: compact ? TextAlign.center : TextAlign.start,
                style: TextStyle(
                  color: colors.textSecondary,
                  fontSize: 13.5,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 14),
              GearixStatusChip(
                label: 'Egyptian hardware specialists',
                color: colors.accent,
                icon: Icons.memory_rounded,
              ),
            ],
          );
          if (compact) {
            return Column(children: [brand, const SizedBox(height: 20), copy]);
          }
          return Row(
            children: [
              brand,
              const SizedBox(width: 28),
              Expanded(child: copy),
            ],
          );
        },
      ),
    );
  }
}

class _AboutFeatureCard extends StatelessWidget {
  const _AboutFeatureCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    return GearixSectionCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GearixIconPanel(icon: icon, size: 44, iconSize: 22),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: colors.textSecondary,
                    fontSize: 12,
                    height: 1.4,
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
