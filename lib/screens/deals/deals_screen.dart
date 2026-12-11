import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';

import 'package:flutter/services.dart';

import '../../models/product.dart';
import '../../navigation/app_routes.dart';
import '../../navigation/main_navigation.dart';
import '../../state/app_store.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';
import '../../theme/gearix_shapes.dart';
import '../../widgets/app_chrome.dart';
import '../../widgets/cart_motion.dart';
import '../../widgets/catalog/catalog_header.dart';
import '../../widgets/catalog/catalog_formatters.dart';
import '../../widgets/catalog/catalog_product_grid.dart';
import '../../widgets/gearix_motion.dart';

class DealsScreen extends StatefulWidget {
  const DealsScreen({super.key, required this.store});

  final AppStore store;

  @override
  State<DealsScreen> createState() => _DealsScreenState();
}

class _DealsScreenState extends State<DealsScreen> {
  ProductCategory? _filterCategory;

  void _openProduct(Product product) {
    Navigator.pushNamed(context, AppRoutes.productDetails, arguments: product);
  }

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: gearix.background,
        body: AnimatedBuilder(
          animation: widget.store,
          builder: (context, _) {
            final deals =
                widget.store.products.where((product) {
                  if (product.discountPercent <= 0) return false;
                  if (_filterCategory != null &&
                      product.category != _filterCategory) {
                    return false;
                  }
                  return true;
                }).toList()..sort(
                  (a, b) => b.discountPercent.compareTo(a.discountPercent),
                );
            final allDeals = widget.store.products
                .where((product) => product.discountPercent > 0)
                .toList();
            final maxDiscount = deals.isEmpty
                ? 0
                : deals
                      .map((product) => product.discountPercent)
                      .reduce((a, b) => a > b ? a : b);

            return Column(
              children: [
                CatalogHeader(
                  title: context.l10n.catSpecialDeals,
                  subtitle: context.l10n.catLimitedDrops(allDeals.length),
                  trailing: IconButton(
                    tooltip: context.l10n.catCartItems(
                      widget.store.cartItemCount,
                    ),
                    icon: CartMotionTarget(
                      count: widget.store.cartItemCount,
                      child: const Icon(
                        Icons.shopping_cart_outlined,
                        color: Colors.white,
                      ),
                    ),
                    onPressed: () =>
                        Navigator.pushNamed(context, AppRoutes.cart),
                  ),
                ),
                GearixReveal(
                  child: _DealsSpotlight(
                    dealCount: deals.length,
                    maxDiscount: maxDiscount,
                  ),
                ),
                _DealsFilters(
                  selected: _filterCategory,
                  onSelected: (category) =>
                      setState(() => _filterCategory = category),
                ),
                Expanded(
                  child: CatalogProductGrid(
                    products: deals,
                    topPadding: 16,
                    emptyTitle: context.l10n.catNoDeals,
                    emptyMessage: context.l10n.catNoDealsMessage,
                    isFavorite: widget.store.isFavorite,
                    onFavoritePressed: widget.store.toggleFavorite,
                    onAddToCart: (product) => _addToCart(product, gearix),
                    onProductPressed: _openProduct,
                  ),
                ),
              ],
            );
          },
        ),
        bottomNavigationBar: AnimatedBuilder(
          animation: widget.store,
          builder: (context, _) => GearixBottomBar(
            current: MainDestination.deals,
            cartCount: widget.store.cartItemCount,
            onSelected: (destination) =>
                openMainDestination(context, destination),
          ),
        ),
      ),
    );
  }

  bool _addToCart(Product product, GearixColors gearix) {
    final added = widget.store.addToCart(product);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            added
                ? context.l10n.catAddedToCart(product.brand)
                : context.l10n.catCartStockUpdated,
          ),
          action: added
              ? SnackBarAction(
                  label: context.l10n.catViewCart,
                  textColor: gearix.accent,
                  onPressed: () => Navigator.pushNamed(context, AppRoutes.cart),
                )
              : null,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    return added;
  }
}

class _DealsSpotlight extends StatelessWidget {
  const _DealsSpotlight({required this.dealCount, required this.maxDiscount});

  final int dealCount;
  final int maxDiscount;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return AdaptiveContent(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: ShapeDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: AlignmentDirectional.bottomEnd,
            colors: [
              gearix.primary.withValues(alpha: context.isDark ? .25 : .14),
              gearix.card,
            ],
          ),
          shape: GearixCutBorder(
            radius: 16,
            cut: 20,
            side: BorderSide(color: gearix.accent.withValues(alpha: .35)),
          ),
          shadows: [
            BoxShadow(
              color: gearix.glow.withValues(alpha: .09),
              blurRadius: 22,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: ShapeDecoration(
                gradient: gearix.buttonGradient,
                shape: const GearixCutBorder(radius: 10, cut: 12),
              ),
              child: const Icon(
                Icons.bolt_rounded,
                color: Colors.white,
                size: 27,
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.l10n.catSaveUpTo(maxDiscount),
                    style: TextStyle(
                      color: gearix.textPrimary,
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -.25,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    context.l10n.catHandPickedDeals(dealCount),
                    maxLines: 2,
                    style: TextStyle(
                      color: gearix.textSecondary,
                      fontSize: 11.5,
                      height: 1.25,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.local_fire_department_rounded, color: gearix.error),
          ],
        ),
      ),
    );
  }
}

class _DealsFilters extends StatelessWidget {
  const _DealsFilters({required this.selected, required this.onSelected});

  final ProductCategory? selected;
  final ValueChanged<ProductCategory?> onSelected;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Container(
      color: gearix.surface.withValues(alpha: .72),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: AdaptiveContent(
        padding: EdgeInsets.zero,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _DealChip(
                label: context.l10n.catAllDeals,
                selected: selected == null,
                onTap: () => onSelected(null),
              ),
              for (final category in ProductCategory.values) ...[
                const SizedBox(width: 8),
                _DealChip(
                  label: productCategoryLabel(context, category),
                  selected: selected == category,
                  onTap: () =>
                      onSelected(selected == category ? null : category),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DealChip extends StatelessWidget {
  const _DealChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        customBorder: const GearixCutBorder(radius: 10, cut: 10),
        child: AnimatedContainer(
          duration: GearixMotion.adaptive(context, GearixMotion.quick),
          curve: GearixMotion.entrance,
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: ShapeDecoration(
            color: selected ? gearix.primary : gearix.card,
            shape: GearixCutBorder(
              radius: 10,
              cut: 10,
              side: BorderSide(
                color: selected ? gearix.primary : gearix.border,
              ),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : gearix.textSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}
