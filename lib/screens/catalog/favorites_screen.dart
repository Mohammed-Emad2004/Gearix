import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';

import 'package:flutter/services.dart';

import '../../models/product.dart';
import '../../state/app_store.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_chrome.dart';
import '../../widgets/cart_motion.dart';
import '../../widgets/catalog/catalog_formatters.dart';
import '../../widgets/catalog/catalog_header.dart';
import '../../widgets/catalog/catalog_product_grid.dart';
import 'product_details_screen.dart';

class FavoritesScreen extends StatelessWidget {
  const FavoritesScreen({
    required this.store,
    super.key,
    this.showBackButton = false,
    this.onProductSelected,
    this.onCartRequested,
  });

  final AppStore store;
  final bool showBackButton;
  final ValueChanged<Product>? onProductSelected;
  final VoidCallback? onCartRequested;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: gearix.background,
        body: AnimatedBuilder(
          animation: store,
          builder: (context, _) {
            return Column(
              children: [
                CatalogHeader(
                  title: context.l10n.catFavorites,
                  subtitle: context.l10n.catSavedConfigurations(
                    store.favoriteProducts.length,
                  ),
                  leading: showBackButton
                      ? IconButton(
                          tooltip: context.l10n.catBack,
                          onPressed: () => Navigator.maybePop(context),
                          icon: const Icon(
                            Icons.arrow_back_ios_new_rounded,
                            color: Colors.white,
                          ),
                        )
                      : null,
                  trailing: onCartRequested == null
                      ? null
                      : IconButton(
                          tooltip: context.l10n.catCartItems(
                            store.cartItemCount,
                          ),
                          onPressed: onCartRequested,
                          color: Colors.white,
                          icon: CartMotionTarget(
                            count: store.cartItemCount,
                            child: const Icon(Icons.shopping_bag_outlined),
                          ),
                        ),
                ),
                if (store.favoriteProducts.isNotEmpty)
                  _FavoritesSummary(products: store.favoriteProducts),
                Expanded(
                  child: CatalogProductGrid(
                    products: store.favoriteProducts,
                    resetScrollOnResultsChanged: false,
                    topPadding: 18,
                    emptyTitle: context.l10n.catNoFavorites,
                    emptyMessage: context.l10n.catNoFavoritesMessage,
                    isFavorite: store.isFavorite,
                    onFavoritePressed: store.toggleFavorite,
                    onAddToCart: (product) => _addToCart(context, product),
                    onProductPressed: (product) =>
                        _openProduct(context, product),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  void _openProduct(BuildContext context, Product product) {
    final callback = onProductSelected;
    if (callback != null) {
      callback(product);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProductDetailsScreen(
          product: product,
          store: store,
          onCartRequested: onCartRequested,
        ),
      ),
    );
  }

  bool _addToCart(BuildContext context, Product product) {
    final added = store.addToCart(product);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            added
                ? context.l10n.catAddedToCart(product.brand)
                : context.l10n.catCartStockUpdated,
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    return added;
  }
}

class _FavoritesSummary extends StatelessWidget {
  const _FavoritesSummary({required this.products});

  final List<Product> products;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    final available = products.where((product) => product.isInStock).length;
    final total = products.fold<double>(
      0,
      (sum, product) => sum + product.price,
    );

    return AdaptiveContent(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              gearix.primary.withValues(alpha: context.isDark ? .14 : .08),
              gearix.card,
            ],
          ),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: gearix.border),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: gearix.accent.withValues(alpha: .12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.favorite_rounded,
                color: gearix.accent,
                size: 20,
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.l10n.catAvailableSaved(available, products.length),
                    style: TextStyle(
                      color: gearix.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    context.l10n.catSavedValue(
                      formatEgp(total, context: context),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: gearix.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.bolt_rounded, color: gearix.accent, size: 20),
          ],
        ),
      ),
    );
  }
}
