import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';

import 'package:flutter/services.dart';

import '../../models/product.dart';
import '../../state/app_store.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';
import '../../theme/gearix_shapes.dart';
import '../../widgets/app_chrome.dart';
import '../../widgets/cart_motion.dart';
import '../../widgets/cart_add_feedback.dart';
import '../../widgets/catalog/catalog_formatters.dart';
import '../../widgets/catalog/product_artwork.dart';
import '../../widgets/catalog/product_reviews_section.dart';
import '../../widgets/catalog/rating_stars.dart';

class ProductDetailsScreen extends StatefulWidget {
  const ProductDetailsScreen({
    required this.product,
    required this.store,
    super.key,
    this.onCartRequested,
  });

  final Product product;
  final AppStore store;
  final VoidCallback? onCartRequested;

  @override
  State<ProductDetailsScreen> createState() => _ProductDetailsScreenState();
}

class _ProductDetailsScreenState extends State<ProductDetailsScreen> {
  int _selectedQty = 1;
  int _activeGalleryIndex = 0; // 0: Main, 1: Angled, 2: Detail
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _reviewsKey = GlobalKey();
  final GlobalKey _artworkKey = GlobalKey();
  final GlobalKey _purchaseKey = GlobalKey();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToReviews() {
    final ctx = _reviewsKey.currentContext;
    if (ctx != null) {
      final reduceMotion =
          MediaQuery.maybeOf(context)?.disableAnimations ?? false;
      Scrollable.ensureVisible(
        ctx,
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
      );
    }
  }

  bool _onAddToCart() {
    if (!widget.product.isInStock) return false;
    final before = widget.store.quantityFor(widget.product);
    final added = widget.store.addToCart(
      widget.product,
      quantity: _selectedQty,
    );
    if (added) {
      CartMotionScope.maybeOf(context)?.flyToCart(
        sourceContext: context,
        sourceKey: _artworkKey,
        fallbackKey: _purchaseKey,
        product: widget.product,
        angleIndex: _activeGalleryIndex,
      );
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            added
                ? context.l10n.catQuantityAdded(
                    widget.store.quantityFor(widget.product) - before,
                    widget.product.brand,
                  )
                : context.l10n.catCartStockUpdated,
          ),
          action: widget.onCartRequested == null
              ? null
              : SnackBarAction(
                  label: context.l10n.catViewCart,
                  textColor: context.gearix.accent,
                  onPressed: widget.onCartRequested!,
                ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    return added;
  }

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    final isDark = context.isDark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: gearix.surface,
        systemNavigationBarIconBrightness: isDark
            ? Brightness.light
            : Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: gearix.background,
        body: AnimatedBuilder(
          animation: widget.store,
          builder: (context, _) {
            final isFavorite = widget.store.isFavorite(widget.product);
            final cartQuantity = widget.store.quantityFor(widget.product);
            final avgRating = widget.store.getAverageRatingFor(widget.product);
            final reviewCount = widget.store.getReviewCountFor(widget.product);

            return CustomScrollView(
              controller: _scrollController,
              slivers: [
                SliverAppBar(
                  pinned: true,
                  expandedHeight: 92,
                  foregroundColor: Colors.white,
                  backgroundColor: Colors.transparent,
                  systemOverlayStyle: SystemUiOverlayStyle.light,
                  flexibleSpace: FlexibleSpaceBar(
                    background: DecoratedBox(
                      decoration: BoxDecoration(gradient: gearix.brandGradient),
                    ),
                  ),
                  title: Text(
                    widget.product.brand.toUpperCase(),
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                    ),
                  ),
                  actions: [
                    IconButton(
                      tooltip: isFavorite
                          ? context.l10n.catRemoveFavorite
                          : context.l10n.catAddFavorite,
                      onPressed: () {
                        widget.store.toggleFavorite(widget.product);
                        ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(
                            SnackBar(
                              content: Text(
                                !isFavorite
                                    ? context.l10n.catSavedFavorite
                                    : context.l10n.catRemovedFavorite,
                              ),
                              behavior: SnackBarBehavior.floating,
                              duration: const Duration(seconds: 1),
                            ),
                          );
                      },
                      icon: AnimatedSwitcher(
                        duration:
                            MediaQuery.maybeOf(context)?.disableAnimations ??
                                false
                            ? Duration.zero
                            : GearixMotion.quick,
                        transitionBuilder: (child, animation) =>
                            ScaleTransition(scale: animation, child: child),
                        child: Icon(
                          isFavorite
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          key: ValueKey(isFavorite),
                          color: isFavorite
                              ? const Color(0xFFFF7A86)
                              : Colors.white,
                        ),
                      ),
                    ),
                    if (widget.onCartRequested != null)
                      IconButton(
                        tooltip: context.l10n.catCartItems(
                          widget.store.cartItemCount,
                        ),
                        onPressed: widget.onCartRequested,
                        icon: CartMotionTarget(
                          count: widget.store.cartItemCount,
                          backgroundColor: context.gearix.error,
                          child: const Icon(Icons.shopping_cart_outlined),
                        ),
                      ),
                    const SizedBox(width: 4),
                  ],
                ),
                SliverToBoxAdapter(
                  child: _buildDetailsContent(
                    cartQuantity: cartQuantity,
                    averageRating: avgRating,
                    reviewCount: reviewCount,
                  ),
                ),
              ],
            );
          },
        ),
        bottomNavigationBar: AnimatedBuilder(
          animation: widget.store,
          builder: (context, _) {
            final cartQty = widget.store.quantityFor(widget.product);
            return _StickyPurchaseBar(
              product: widget.product,
              cartQuantity: cartQty,
              selectedQuantity: _selectedQty,
              sourceFallbackKey: _purchaseKey,
              onAdd: _onAddToCart,
              onViewCart: widget.onCartRequested,
            );
          },
        ),
      ),
    );
  }

  Widget _buildDetailsContent({
    required int cartQuantity,
    required double averageRating,
    required int reviewCount,
  }) {
    final gearix = context.gearix;
    return AdaptiveContent(
      maxWidth: 1180,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= GearixBreakpoints.medium;
          final gallery = _buildGalleryCard();
          final summary = _buildProductSummary(
            cartQuantity: cartQuantity,
            averageRating: averageRating,
            reviewCount: reviewCount,
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 11, child: gallery),
                    const SizedBox(width: 28),
                    Expanded(flex: 10, child: summary),
                  ],
                )
              else ...[
                gallery,
                const SizedBox(height: 20),
                summary,
              ],
              SizedBox(height: wide ? 38 : 28),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: ShapeDecoration(
                  color: gearix.card,
                  shape: GearixCutBorder(
                    radius: 14,
                    cut: 16,
                    side: BorderSide(color: gearix.border),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.catOverview,
                      style: TextStyle(
                        color: gearix.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      widget.product.description,
                      textDirection: TextDirection.ltr,
                      style: TextStyle(
                        color: gearix.textSecondary,
                        fontSize: 14,
                        height: 1.55,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              _buildHardwareSpecifications(),
              const SizedBox(height: 34),
              _buildRelatedProducts(),
              const SizedBox(height: 36),
              SizedBox(key: _reviewsKey),
              ProductReviewsSection(
                product: widget.product,
                store: widget.store,
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildProductSummary({
    required int cartQuantity,
    required double averageRating,
    required int reviewCount,
  }) {
    final gearix = context.gearix;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: ShapeDecoration(
                color: gearix.accent.withValues(alpha: .12),
                shape: const GearixCutBorder(radius: 10, cut: 10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.verified_rounded, size: 14, color: gearix.accent),
                  const SizedBox(width: 4),
                  Text(
                    context.l10n.catOfficialBrand(
                      isolateLtr(widget.product.brand),
                    ),
                    style: TextStyle(
                      color: gearix.accent,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .65,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              context.l10n.catSku(isolateLtr(widget.product.id)),
              style: TextStyle(
                fontSize: 10.5,
                color: gearix.textSecondary,
                fontFamily: 'monospace',
              ),
            ),
          ],
        ),
        const SizedBox(height: 11),
        Text(
          widget.product.name,
          textDirection: TextDirection.ltr,
          style: TextStyle(
            color: gearix.textPrimary,
            fontSize: 24,
            height: 1.2,
            fontWeight: FontWeight.w900,
            letterSpacing: -.35,
          ),
        ),
        const SizedBox(height: 13),
        Wrap(
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            InkWell(
              onTap: _scrollToReviews,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RatingStars(
                      rating: averageRating,
                      size: 16,
                      showValue: true,
                      reviewCount: reviewCount,
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 17,
                      color: gearix.accent,
                    ),
                  ],
                ),
              ),
            ),
            _buildStockBadge(),
          ],
        ),
        const SizedBox(height: 18),
        _buildPricingSection(),
        const SizedBox(height: 13),
        _buildInstallmentBanner(),
        if (widget.product.isInStock) ...[
          const SizedBox(height: 20),
          Wrap(
            spacing: 14,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                context.l10n.catQuantity,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: gearix.textPrimary,
                ),
              ),
              _buildQuantityControls(),
              if (cartQuantity > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: gearix.accent.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    context.l10n.catAlreadyInCart(cartQuantity),
                    style: TextStyle(
                      color: gearix.accent,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  // --- GALLERY WIDGET ---
  Widget _buildGalleryCard() {
    final gearix = context.gearix;
    return Container(
      decoration: ShapeDecoration(
        color: gearix.card,
        shape: GearixCutBorder(
          radius: 12,
          cut: 14,
          side: BorderSide(color: gearix.border, width: 0.9),
        ),
        shadows: [
          BoxShadow(
            color: Colors.black.withValues(alpha: context.isDark ? 0.35 : 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          SizedBox(
            height: 260,
            width: double.infinity,
            child: Stack(
              children: [
                Positioned(
                  left: 34,
                  right: 34,
                  bottom: 26,
                  child: Container(
                    height: 16,
                    decoration: BoxDecoration(
                      color: gearix.glow.withValues(alpha: .1),
                      borderRadius: BorderRadius.circular(99),
                      boxShadow: [
                        BoxShadow(
                          color: gearix.glow.withValues(alpha: .16),
                          blurRadius: 28,
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned.fill(
                  child: Padding(
                    key: _artworkKey,
                    padding: const EdgeInsets.all(24),
                    child: Hero(
                      tag: 'product-artwork-${widget.product.id}',
                      child: AnimatedSwitcher(
                        duration:
                            MediaQuery.maybeOf(context)?.disableAnimations ??
                                false
                            ? Duration.zero
                            : GearixMotion.standard,
                        switchInCurve: GearixMotion.entrance,
                        transitionBuilder: (child, animation) => FadeTransition(
                          opacity: animation,
                          child: ScaleTransition(
                            scale: Tween<double>(
                              begin: .94,
                              end: 1,
                            ).animate(animation),
                            child: child,
                          ),
                        ),
                        child: RepaintBoundary(
                          key: ValueKey(_activeGalleryIndex),
                          child: ProductArtwork(
                            product: widget.product,
                            fit: BoxFit.contain,
                            angleIndex: _activeGalleryIndex,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (widget.product.discountPercent > 0)
                  PositionedDirectional(
                    start: 14,
                    top: 14,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: ShapeDecoration(
                        color: gearix.error,
                        shape: const GearixCutBorder(radius: 10, cut: 10),
                      ),
                      child: Text(
                        context.l10n.catSavePercent(
                          widget.product.discountPercent,
                        ),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          // Angle thumbnails
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Wrap(
              alignment: WrapAlignment.center,
              runSpacing: 8,
              children: [
                _GalleryThumb(
                  label: context.l10n.catFrontView,
                  isSelected: _activeGalleryIndex == 0,
                  onTap: () => setState(() => _activeGalleryIndex = 0),
                ),
                const SizedBox(width: 8),
                _GalleryThumb(
                  label: context.l10n.catIsometric,
                  isSelected: _activeGalleryIndex == 1,
                  onTap: () => setState(() => _activeGalleryIndex = 1),
                ),
                const SizedBox(width: 8),
                _GalleryThumb(
                  label: context.l10n.catPorts,
                  isSelected: _activeGalleryIndex == 2,
                  onTap: () => setState(() => _activeGalleryIndex = 2),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStockBadge() {
    final gearix = context.gearix;
    final stock = widget.product.stockCount;
    final inStock = widget.product.isInStock;
    final isLowStock = inStock && stock <= 4;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: ShapeDecoration(
        color: !inStock
            ? gearix.error.withValues(alpha: 0.12)
            : isLowStock
            ? gearix.warning.withValues(alpha: 0.15)
            : gearix.success.withValues(alpha: 0.12),
        shape: GearixCutBorder(
          radius: 10,
          cut: 10,
          side: BorderSide(
            color: !inStock
                ? gearix.error.withValues(alpha: 0.3)
                : isLowStock
                ? gearix.warning.withValues(alpha: 0.35)
                : gearix.success.withValues(alpha: 0.3),
          ),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            !inStock
                ? Icons.cancel_outlined
                : isLowStock
                ? Icons.warning_amber_rounded
                : Icons.check_circle_rounded,
            size: 13,
            color: !inStock
                ? gearix.error
                : isLowStock
                ? gearix.warning
                : gearix.success,
          ),
          const SizedBox(width: 4),
          Text(
            !inStock
                ? context.l10n.catOutOfStock
                : isLowStock
                ? context.l10n.catLowStock(stock)
                : context.l10n.catInStock(stock),
            style: TextStyle(
              color: !inStock
                  ? gearix.error
                  : isLowStock
                  ? gearix.warning
                  : gearix.success,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPricingSection() {
    final gearix = context.gearix;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      runSpacing: 6,
      children: [
        Text(
          formatEgp(widget.product.price, context: context),
          style: TextStyle(
            color: context.isDark ? gearix.accent : gearix.primary,
            fontSize: 27,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.5,
          ),
        ),
        if (widget.product.originalPrice != null) ...[
          const SizedBox(width: 10),
          Text(
            formatEgp(widget.product.originalPrice!, context: context),
            style: TextStyle(
              color: gearix.textSecondary,
              fontSize: 15,
              decoration: TextDecoration.lineThrough,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildInstallmentBanner() {
    final gearix = context.gearix;
    final monthly = (widget.product.price / 12).round();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: ShapeDecoration(
        color: gearix.card,
        shape: GearixCutBorder(
          radius: 12,
          cut: 14,
          side: BorderSide(color: gearix.border),
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.account_balance_outlined, color: gearix.primary, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              context.l10n.catInstallments(
                formatEgp(monthly.toDouble(), context: context),
              ),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: gearix.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuantityControls() {
    final gearix = context.gearix;
    final maxStock = widget.product.stockCount;
    return Container(
      decoration: ShapeDecoration(
        color: gearix.subtleFill,
        shape: GearixCutBorder(
          radius: 12,
          cut: 14,
          side: BorderSide(color: gearix.border, width: 0.8),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: context.l10n.catDecreaseQuantity,
            color: gearix.textPrimary,
            disabledColor: gearix.textSecondary.withValues(alpha: .4),
            icon: const Icon(Icons.remove, size: 16),
            onPressed: _selectedQty > 1
                ? () => setState(() => _selectedQty -= 1)
                : null,
          ),
          SizedBox(
            width: 32,
            child: Semantics(
              liveRegion: true,
              label: localizedNumber(context, _selectedQty),
              excludeSemantics: true,
              child: AnimatedSwitcher(
                duration: GearixMotion.adaptive(context, GearixMotion.quick),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween(
                      begin: const Offset(0, .25),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: Text(
                  localizedNumber(context, _selectedQty),
                  key: ValueKey(_selectedQty),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: gearix.textPrimary,
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: context.l10n.catIncreaseQuantity,
            color: gearix.textPrimary,
            disabledColor: gearix.textSecondary.withValues(alpha: .4),
            icon: const Icon(Icons.add, size: 16),
            onPressed: _selectedQty < maxStock
                ? () => setState(() => _selectedQty += 1)
                : null,
          ),
        ],
      ),
    );
  }

  Widget _buildHardwareSpecifications() {
    final specs = widget.product.specifications;
    if (specs.isEmpty) return const SizedBox.shrink();

    // Map spec keys to hardware icons
    IconData getSpecIcon(String key) {
      final lower = key.toLowerCase();
      if (lower.contains('processor') || lower.contains('cpu')) {
        return Icons.memory_rounded;
      }
      if (lower.contains('graphics') || lower.contains('gpu')) {
        return Icons.videogame_asset_outlined;
      }
      if (lower.contains('ram') || lower.contains('memory')) {
        return Icons.straighten_rounded;
      }
      if (lower.contains('storage') || lower.contains('ssd')) {
        return Icons.storage_rounded;
      }
      if (lower.contains('display') || lower.contains('screen')) {
        return Icons.laptop_chromebook_rounded;
      }
      if (lower.contains('refresh')) {
        return Icons.speed_rounded;
      }
      if (lower.contains('connectivity') || lower.contains('wi-fi')) {
        return Icons.wifi_rounded;
      }
      if (lower.contains('ports')) {
        return Icons.usb_rounded;
      }
      if (lower.contains('cooling')) {
        return Icons.ac_unit_rounded;
      }
      if (lower.contains('warranty')) {
        return Icons.verified_user_outlined;
      }
      return Icons.tune_rounded;
    }

    Widget buildSpecTile(MapEntry<String, String> entry) {
      final gearix = context.gearix;
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: ShapeDecoration(
          color: gearix.subtleFill,
          shape: GearixCutBorder(
            radius: 11,
            cut: 12,
            side: BorderSide(color: gearix.border),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: ShapeDecoration(
                color: gearix.accent.withValues(alpha: .1),
                shape: const GearixCutBorder(radius: 7, cut: 8),
              ),
              child: Icon(
                getSpecIcon(entry.key),
                size: 18,
                color: gearix.accent,
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    productSpecificationLabel(context, entry.key).toUpperCase(),
                    style: TextStyle(
                      color: gearix.textSecondary,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .7,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    entry.value,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                      color: gearix.textPrimary,
                      fontSize: 13,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.catSpecifications,
          style: TextStyle(
            color: context.gearix.textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 760 ? 2 : 1;
            const gap = 12.0;
            final tileWidth =
                (constraints.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: specs.entries
                  .map(
                    (entry) =>
                        SizedBox(width: tileWidth, child: buildSpecTile(entry)),
                  )
                  .toList(),
            );
          },
        ),
      ],
    );
  }

  Widget _buildRelatedProducts() {
    final gearix = context.gearix;
    final related = widget.store.products
        .where(
          (p) =>
              p.id != widget.product.id &&
              (p.category == widget.product.category ||
                  p.brand == widget.product.brand),
        )
        .take(5)
        .toList();

    if (related.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.catRelatedEquipment,
          style: TextStyle(
            color: context.gearix.textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 190,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: related.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final rel = related[index];
              return InkWell(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => ProductDetailsScreen(
                        product: rel,
                        store: widget.store,
                        onCartRequested: widget.onCartRequested,
                      ),
                    ),
                  );
                },
                customBorder: const GearixCutBorder(radius: 12, cut: 14),
                child: Container(
                  width: 140,
                  padding: const EdgeInsets.all(10),
                  decoration: ShapeDecoration(
                    color: gearix.card,
                    shape: GearixCutBorder(
                      radius: 12,
                      cut: 14,
                      side: BorderSide(color: gearix.border),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Center(child: ProductArtwork(product: rel)),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        rel.brand.toUpperCase(),
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                          color: context.gearix.accent,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        rel.name,
                        textDirection: TextDirection.ltr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        formatEgp(rel.price, context: context),
                        style: TextStyle(
                          color: context.gearix.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _GalleryThumb extends StatelessWidget {
  const _GalleryThumb({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return Semantics(
      button: true,
      selected: isSelected,
      label: context.l10n.catProductImage(label),
      child: InkWell(
        onTap: onTap,
        customBorder: const GearixCutBorder(radius: 10, cut: 10),
        child: AnimatedContainer(
          duration: reduceMotion ? Duration.zero : GearixMotion.quick,
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: ShapeDecoration(
            color: isSelected ? gearix.primary : gearix.subtleFill,
            shape: GearixCutBorder(
              radius: 10,
              cut: 10,
              side: BorderSide(
                color: isSelected ? gearix.primary : gearix.border,
                width: isSelected ? 1.4 : 0.8,
              ),
            ),
          ),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: isSelected ? Colors.white : gearix.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StickyPurchaseBar extends StatelessWidget {
  const _StickyPurchaseBar({
    required this.product,
    required this.cartQuantity,
    required this.selectedQuantity,
    required this.onAdd,
    required this.sourceFallbackKey,
    this.onViewCart,
  });

  final Product product;
  final int cartQuantity;
  final int selectedQuantity;
  final bool Function() onAdd;
  final GlobalKey sourceFallbackKey;
  final VoidCallback? onViewCart;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    final isDark = context.isDark;
    final inStock = product.isInStock;

    return Container(
      decoration: BoxDecoration(
        color: gearix.surface,
        border: Border(top: BorderSide(color: gearix.border, width: 0.9)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.08),
            blurRadius: 14,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: AdaptiveContent(
          maxWidth: 1180,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 390;
              final showCartButton =
                  constraints.maxWidth >= 460 &&
                  cartQuantity > 0 &&
                  onViewCart != null;
              return Row(
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: compact ? 94 : 130),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!compact)
                          Text(
                            context.l10n.catTotalPrice,
                            style: TextStyle(
                              fontSize: 9.5,
                              letterSpacing: .7,
                              fontWeight: FontWeight.w700,
                              color: gearix.textSecondary,
                            ),
                          ),
                        Text(
                          formatEgp(product.price, context: context),
                          maxLines: 1,
                          overflow: TextOverflow.fade,
                          softWrap: false,
                          style: TextStyle(
                            color: isDark ? gearix.accent : gearix.primary,
                            fontWeight: FontWeight.w900,
                            fontSize: compact ? 15 : 18,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: compact ? 8 : 14),
                  if (showCartButton) ...[
                    OutlinedButton.icon(
                      onPressed: onViewCart,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: gearix.primary,
                        side: BorderSide(color: gearix.primary),
                        minimumSize: const Size(96, 48),
                        shape: const GearixCutBorder(radius: 12, cut: 12),
                      ),
                      icon: const Icon(Icons.shopping_bag_outlined, size: 17),
                      label: Text(context.l10n.catCartCount(cartQuantity)),
                    ),
                    const SizedBox(width: 9),
                  ],
                  Expanded(
                    child: inStock
                        ? CartAddFeedback(
                            onAdd: onAdd,
                            builder: (context, added, submit) => Container(
                              key: sourceFallbackKey,
                              height: 48,
                              decoration: ShapeDecoration(
                                gradient: gearix.buttonGradient,
                                shape: const GearixCutBorder(
                                  radius: 12,
                                  cut: 14,
                                ),
                                shadows: [
                                  BoxShadow(
                                    color: gearix.primary.withValues(
                                      alpha: 0.35,
                                    ),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  customBorder: const GearixCutBorder(
                                    radius: 12,
                                    cut: 14,
                                  ),
                                  onTap: submit,
                                  child: Center(
                                    child: AnimatedSwitcher(
                                      duration:
                                          MediaQuery.maybeOf(context)
                                                  ?.disableAnimations ??
                                              false
                                          ? Duration.zero
                                          : GearixMotion.quick,
                                      child: Row(
                                        key: ValueKey(added),
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            added
                                                ? Icons.check_rounded
                                                : Icons
                                                      .add_shopping_cart_rounded,
                                            color: Colors.white,
                                            size: 19,
                                          ),
                                          const SizedBox(width: 7),
                                          Flexible(
                                            child: Text(
                                              added
                                                  ? context.l10n.catAdded
                                                  : compact
                                                  ? context.l10n.catAddQuantity(
                                                      selectedQuantity,
                                                    )
                                                  : cartQuantity > 0
                                                  ? context.l10n.catAddMore(
                                                      selectedQuantity,
                                                    )
                                                  : context.l10n.catAddToCart,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 14.5,
                                                fontWeight: FontWeight.w700,
                                                letterSpacing: 0.3,
                                              ),
                                              textAlign: TextAlign.center,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          )
                        : FilledButton(
                            onPressed: null,
                            style: FilledButton.styleFrom(
                              backgroundColor: gearix.border,
                              disabledBackgroundColor: gearix.border,
                              minimumSize: const Size.fromHeight(48),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(24),
                              ),
                            ),
                            child: Text(
                              context.l10n.catOutOfStock,
                              style: TextStyle(
                                color: gearix.textSecondary,
                                fontWeight: FontWeight.w700,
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
