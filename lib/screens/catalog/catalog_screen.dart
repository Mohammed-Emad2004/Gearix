import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';

import 'package:flutter/services.dart';

import '../../models/product.dart';
import '../../state/app_store.dart';
import '../../navigation/main_navigation.dart';
import '../../widgets/app_chrome.dart';
import '../../widgets/cart_motion.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/catalog/catalog_filter_sheet.dart';
import '../../widgets/catalog/catalog_header.dart';
import '../../widgets/catalog/catalog_formatters.dart';
import '../../widgets/catalog/catalog_product_grid.dart';
import '../../widgets/catalog/catalog_search_bar.dart';
import 'product_details_screen.dart';

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({
    required this.store,
    super.key,
    this.initialCategory,
    this.title,
    this.onProductSelected,
    this.onCartRequested,
    this.showBottomBar = true,
    this.autofocusSearch = false,
  });

  final AppStore store;
  final ProductCategory? initialCategory;
  final String? title;
  final ValueChanged<Product>? onProductSelected;
  final VoidCallback? onCartRequested;
  final bool showBottomBar;
  final bool autofocusSearch;

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  late final TextEditingController _searchController;
  Timer? _searchDebounce;

  static const _searchDebounceDuration = Duration(milliseconds: 180);

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.store.searchQuery);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.initialCategory != null) {
        widget.store.selectCategory(widget.initialCategory);
      } else {
        // No specific category requested — show all products.
        widget.store.selectCategory(null);
      }
    });
  }

  @override
  void didUpdateWidget(covariant CatalogScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      _searchDebounce?.cancel();
      _searchDebounce = null;
      _searchController.text = widget.store.searchQuery;
    }
    if (oldWidget.initialCategory != widget.initialCategory &&
        widget.initialCategory != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.store.selectCategory(widget.initialCategory);
      });
    }
  }

  @override
  void dispose() {
    if (_searchDebounce != null) {
      _searchDebounce!.cancel();
      widget.store.setSearchQuery(_searchController.text);
    }
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(_searchDebounceDuration, () {
      _searchDebounce = null;
      widget.store.setSearchQuery(value);
    });
  }

  void _commitSearch(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = null;
    widget.store.setSearchQuery(value);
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
            final category = widget.store.selectedCategory;
            final title =
                widget.title ??
                (category == null
                    ? context.l10n.catHardwareCatalog
                    : productCategoryLabel(context, category));
            return Column(
              children: [
                CatalogHeader(
                  title: title,
                  subtitle: context.l10n.catConfigurations(
                    widget.store.filteredProducts.length,
                  ),
                  trailing: widget.onCartRequested == null
                      ? null
                      : _CartButton(
                          itemCount: widget.store.cartItemCount,
                          onPressed: widget.onCartRequested!,
                        ),
                ),
                AdaptiveContent(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: CatalogSearchBar(
                    autofocus: widget.autofocusSearch,
                    controller: _searchController,
                    hasActiveFilters: widget.store.hasActiveFilters,
                    onChanged: _onSearchChanged,
                    onSubmitted: _commitSearch,
                    onFilterPressed: () =>
                        showCatalogFilterSheet(context, store: widget.store),
                  ),
                ),
                const SizedBox(height: 10),
                _CatalogToolbar(
                  store: widget.store,
                  productCount: widget.store.filteredProducts.length,
                ),
                Expanded(
                  child: CatalogProductGrid(
                    products: widget.store.filteredProducts,
                    topPadding: 18,
                    isFavorite: widget.store.isFavorite,
                    onFavoritePressed: widget.store.toggleFavorite,
                    onAddToCart: _addToCart,
                    onProductPressed: _openProduct,
                    isLoading: widget.store.isLoadingProducts,
                    emptyTitle: widget.store.productsError != null
                        ? context.l10n.catalogLoadFailedTitle
                        : widget.store.filteredProducts.isEmpty &&
                              widget.store.searchQuery.trim().isEmpty &&
                              widget.store.selectedCategory != null
                        ? context.l10n.catNoCategoryProductsTitle
                        : null,
                    emptyMessage: widget.store.productsError != null
                        ? context.l10n.catalogLoadFailedMessage
                        : widget.store.filteredProducts.isEmpty &&
                              widget.store.searchQuery.trim().isEmpty &&
                              widget.store.selectedCategory != null
                        ? context.l10n.catNoCategoryProductsMessage
                        : null,
                    emptyAction: widget.store.productsError != null
                        ? FilledButton.icon(
                            onPressed: widget.store.retryLoadProducts,
                            icon: const Icon(Icons.refresh_rounded),
                            label: Text(context.l10n.catRetry),
                          )
                        : widget.store.searchQuery.trim().isNotEmpty &&
                              widget.store.selectedCategory != null
                        ? FilledButton.icon(
                            onPressed: () {
                              _searchController.clear();
                              _commitSearch('');
                            },
                            icon: const Icon(Icons.clear_rounded),
                            label: Text(context.l10n.catClearSearch),
                          )
                        : widget.store.hasActiveFilters ||
                              widget.store.searchQuery.trim().isNotEmpty
                        ? FilledButton.icon(
                            onPressed: () {
                              _searchController.clear();
                              _commitSearch('');
                              widget.store.resetFilters();
                            },
                            icon: const Icon(Icons.restart_alt_rounded),
                            label: Text(context.l10n.catReset),
                          )
                        : null,
                  ),
                ),
              ],
            );
          },
        ),
        bottomNavigationBar: widget.showBottomBar
            ? AnimatedBuilder(
                animation: widget.store,
                builder: (context, _) => GearixBottomBar(
                  current: MainDestination.products,
                  cartCount: widget.store.cartItemCount,
                  onSelected: (destination) =>
                      openMainDestination(context, destination),
                ),
              )
            : null,
      ),
    );
  }

  void _openProduct(Product product) {
    final callback = widget.onProductSelected;
    if (callback != null) {
      callback(product);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProductDetailsScreen(
          product: product,
          store: widget.store,
          onCartRequested: widget.onCartRequested,
        ),
      ),
    );
  }

  bool _addToCart(Product product) {
    final added = widget.store.addToCart(product);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            added
                ? context.l10n.catAddedToCart(
                    product.brand.isEmpty ? product.name : product.brand,
                  )
                : context.l10n.catCartStockUpdated,
          ),
          action: !added || widget.onCartRequested == null
              ? null
              : SnackBarAction(
                  label: context.l10n.catView,
                  onPressed: widget.onCartRequested!,
                ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    return added;
  }
}

class CategoryProductsScreen extends StatelessWidget {
  const CategoryProductsScreen({
    required this.store,
    required this.category,
    super.key,
    this.onProductSelected,
    this.onCartRequested,
  });

  final AppStore store;
  final ProductCategory category;
  final ValueChanged<Product>? onProductSelected;
  final VoidCallback? onCartRequested;

  @override
  Widget build(BuildContext context) {
    return CatalogScreen(
      store: store,
      initialCategory: category,
      onProductSelected: onProductSelected,
      onCartRequested: onCartRequested,
    );
  }
}

class _CartButton extends StatelessWidget {
  const _CartButton({required this.itemCount, required this.onPressed});

  final int itemCount;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return IconButton(
      tooltip: context.l10n.catCartItems(itemCount),
      onPressed: onPressed,
      color: Colors.white,
      icon: CartMotionTarget(
        count: itemCount,
        compact: true,
        backgroundColor: gearix.accent,
        textColor: context.isDark ? Colors.black : Colors.white,
        child: AnimatedSwitcher(
          duration: MediaQuery.maybeOf(context)?.disableAnimations ?? false
              ? Duration.zero
              : const Duration(milliseconds: 180),
          transitionBuilder: (child, animation) =>
              ScaleTransition(scale: animation, child: child),
          child: Icon(
            itemCount > 0
                ? Icons.shopping_bag_rounded
                : Icons.shopping_bag_outlined,
            key: ValueKey(itemCount > 0),
            size: 26,
          ),
        ),
      ),
    );
  }
}

class _CatalogToolbar extends StatelessWidget {
  const _CatalogToolbar({required this.store, required this.productCount});

  final AppStore store;
  final int productCount;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Container(
      decoration: BoxDecoration(
        color: gearix.surface.withValues(alpha: .72),
        border: Border.symmetric(
          horizontal: BorderSide(color: gearix.border.withValues(alpha: .7)),
        ),
      ),
      child: AdaptiveContent(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Semantics(
              liveRegion: true,
              label: context.l10n.catProductsFound(productCount),
              excludeSemantics: true,
              child: AnimatedSwitcher(
                duration:
                    MediaQuery.maybeOf(context)?.disableAnimations ?? false
                    ? Duration.zero
                    : GearixMotion.quick,
                child: Text(
                  context.l10n.catResults(productCount),
                  key: ValueKey(productCount),
                  style: TextStyle(
                    color: gearix.textSecondary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Container(width: 1, height: 22, color: gearix.border),
            const SizedBox(width: 10),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _CategoryPill(
                      label: context.l10n.catAllGear,
                      selected: store.selectedCategory == null,
                      onTap: () => store.selectCategory(null),
                    ),
                    for (final category in catalogCategories) ...[
                      const SizedBox(width: 7),
                      _CategoryPill(
                        label: productCategoryLabel(context, category),
                        selected: store.selectedCategory == category,
                        onTap: () => store.selectCategory(category),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryPill extends StatelessWidget {
  const _CategoryPill({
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
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: reduceMotion ? Duration.zero : GearixMotion.quick,
          constraints: const BoxConstraints(minHeight: 44),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? gearix.primary.withValues(alpha: context.isDark ? .2 : .1)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? gearix.primary : gearix.border,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? gearix.primary : gearix.textSecondary,
              fontSize: 11,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
