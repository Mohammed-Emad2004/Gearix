import 'package:flutter/material.dart';

import '../navigation/app_routes.dart';
import '../theme/app_theme.dart';
import '../theme/design_tokens.dart';
import '../widgets/app_chrome.dart';
import '../widgets/gearix_surface.dart';
import '../widgets/hardware_illustrations.dart';
import '../widgets/welcome_components.dart';

/// A polished fallback destination when a route has no dedicated inventory.
class HardwareCollectionScreen extends StatelessWidget {
  const HardwareCollectionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: CurvedBrandHeader(
              height: 86 + MediaQuery.paddingOf(context).top,
            ),
          ),
          SliverToBoxAdapter(
            child: AdaptiveContent(
              padding: EdgeInsets.fromLTRB(
                context.adaptivePagePadding,
                GearixSpacing.xl,
                context.adaptivePagePadding,
                GearixSpacing.xxl,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: gearix.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(GearixRadius.pill),
                      border: Border.all(
                        color: gearix.primary.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Text(
                      'BUILD YOUR RIG',
                      style: TextStyle(
                        color: gearix.primary,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.1,
                      ),
                    ),
                  ),
                  const SizedBox(height: GearixSpacing.md),
                  Text(
                    'Explore Gearix',
                    style: Theme.of(context).textTheme.headlineLarge,
                  ),
                  const SizedBox(height: GearixSpacing.xs),
                  Text(
                    'Performance hardware, curated for every kind of setup.',
                    style: Theme.of(context).textTheme.bodyLarge
                        ?.copyWith(color: gearix.textSecondary),
                  ),
                  const SizedBox(height: GearixSpacing.xl),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 920
                          ? 3
                          : constraints.maxWidth >= 580
                          ? 2
                          : 1;
                      final textScale = MediaQuery.textScalerOf(context)
                          .scale(1);
                      return GridView.count(
                        crossAxisCount: columns,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: GearixSpacing.md,
                        crossAxisSpacing: GearixSpacing.md,
                        childAspectRatio: columns == 1
                            ? 2.25 / textScale.clamp(1, 1.8)
                            : 1.18 / textScale.clamp(1, 1.5),
                        children: [
                          _HardwareCategory(
                            title: 'Laptops',
                            description: 'Portable power for gaming, creating, and work.',
                            illustration: const LaptopIllustration(
                              width: 82,
                              height: 82,
                            ),
                            onTap: () => _openCatalog(context),
                          ),
                          _HardwareCategory(
                            title: 'Desktop PCs',
                            description:
                                'High-performance towers built to go further.',
                            illustration: const DesktopTowerIllustration(
                              width: 82,
                              height: 82,
                            ),
                            onTap: () => _openCatalog(context),
                          ),
                          _HardwareCategory(
                            title: 'Components',
                            description: 'Next-gen upgrades for a faster, sharper build.',
                            illustration: Icon(
                              Icons.memory_rounded,
                              size: 58,
                              color: gearix.primary,
                            ),
                            onTap: () => _openCatalog(context),
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: GearixSpacing.xl),
                  GradientButton(
                    label: 'Enter Gearix Store',
                    icon: Icons.arrow_forward_rounded,
                    onPressed: () =>
                        Navigator.pushReplacementNamed(context, AppRoutes.home),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _openCatalog(BuildContext context) {
    Navigator.pushReplacementNamed(context, AppRoutes.products);
  }
}

class _HardwareCategory extends StatelessWidget {
  const _HardwareCategory({
    required this.title,
    required this.description,
    required this.illustration,
    required this.onTap,
  });

  final String title;
  final String description;
  final Widget illustration;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return GearixCard(
      onTap: onTap,
      padding: const EdgeInsets.all(GearixSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 78,
            height: 78,
            child: FittedBox(child: illustration),
          ),
          const SizedBox(width: GearixSpacing.md),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: GearixSpacing.xs),
                Text(
                  description,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: gearix.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: GearixSpacing.xs),
          Icon(Icons.arrow_forward_rounded, color: gearix.primary, size: 20),
        ],
      ),
    );
  }
}
