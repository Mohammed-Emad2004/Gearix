import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';

import '../../models/product.dart';
import '../../theme/app_theme.dart';
import '../../theme/gearix_shapes.dart';
import '../gearix_surface.dart';
import '../cart_motion.dart';
import 'catalog_formatters.dart';
import 'product_artwork.dart';
import 'rating_stars.dart';

class ProductCard extends StatefulWidget {
  const ProductCard({
    required this.product,
    required this.isFavorite,
    required this.onFavoritePressed,
    required this.onAddToCart,
    required this.onPressed,
    super.key,
  });

  final Product product;
  final bool isFavorite;
  final VoidCallback onFavoritePressed;
  final bool Function() onAddToCart;
  final VoidCallback onPressed;

  @override
  State<ProductCard> createState() => _ProductCardState();
}

class _ProductCardState extends State<ProductCard> {
  bool _hovered = false;
  bool _pressed = false;
  bool _showAdded = false;
  Timer? _feedbackTimer;
  final _artworkKey = GlobalKey();

  @override
  void dispose() {
    _feedbackTimer?.cancel();
    super.dispose();
  }

  void _addToCart() {
    final added = widget.onAddToCart();
    _feedbackTimer?.cancel();
    if (!mounted) return;
    setState(() => _showAdded = added);
    if (!added) return;
    CartMotionScope.maybeOf(context)?.flyToCart(
      sourceContext: context,
      sourceKey: _artworkKey,
      product: widget.product,
    );
    _feedbackTimer = Timer(const Duration(milliseconds: 850), () {
      if (mounted) setState(() => _showAdded = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    final isDark = context.isDark;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final compactText = textScale <= 1.15;

    final card = GearixCard(
      padding: EdgeInsets.zero,
      radius: 14,
      cut: 16,
      cutBottomLeft: true,
      accentEdge: true,
      onTap: widget.onPressed,
      shadows: [
        BoxShadow(
          color: _hovered
              ? gearix.glow.withValues(alpha: isDark ? .17 : .11)
              : Colors.black.withValues(alpha: isDark ? .32 : .07),
          blurRadius: _hovered ? 22 : 12,
          offset: const Offset(0, 7),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 112,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          top: 3,
                          child: KeyedSubtree(
                            key: _artworkKey,
                            child: Hero(
                              tag: 'product-artwork-${widget.product.id}',
                              flightShuttleBuilder:
                                  (_, animation, _, _, toHeroContext) =>
                                      FadeTransition(
                                        opacity: animation,
                                        child: toHeroContext.widget,
                                      ),
                              child: RepaintBoundary(
                                child: AnimatedScale(
                                  scale: _hovered && !reduceMotion ? 1.045 : 1,
                                  duration: reduceMotion
                                      ? Duration.zero
                                      : const Duration(milliseconds: 220),
                                  curve: Curves.easeOutCubic,
                                  child: ProductArtwork(
                                    product: widget.product,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (widget.product.discountPercent > 0)
                          PositionedDirectional(
                            start: 0,
                            top: 0,
                            child: _DiscountBadge(
                              percent: widget.product.discountPercent,
                            ),
                          ),
                        PositionedDirectional(
                          end: -2,
                          top: -2,
                          child: _FavoriteButton(
                            selected: widget.isFavorite,
                            onPressed: widget.onFavoritePressed,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.product.brand.toUpperCase(),
                          textDirection: TextDirection.ltr,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: gearix.accent,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1,
                          ),
                        ),
                      ),
                      RatingStars(
                        rating: widget.product.rating,
                        size: 11,
                        showValue: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    widget.product.name,
                    textDirection: TextDirection.ltr,
                    maxLines: compactText ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: gearix.textPrimary,
                      fontSize: 12.5,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: widget.product.isInStock
                              ? gearix.success
                              : gearix.error,
                          boxShadow: [
                            BoxShadow(
                              color:
                                  (widget.product.isInStock
                                          ? gearix.success
                                          : gearix.error)
                                      .withValues(alpha: .35),
                              blurRadius: 5,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          widget.product.isInStock
                              ? context.l10n.catReadyToShip(
                                  widget.product.stockCount,
                                )
                              : context.l10n.catUnavailable,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: gearix.textSecondary,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 4,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.end,
                    children: [
                      Text(
                        formatEgp(widget.product.price, context: context),
                        maxLines: 1,
                        overflow: TextOverflow.fade,
                        softWrap: false,
                        style: TextStyle(
                          color: isDark ? gearix.accent : gearix.primary,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.35,
                        ),
                      ),
                      if (widget.product.originalPrice != null &&
                          widget.product.originalPrice! > widget.product.price)
                        Text(
                          formatEgp(
                            widget.product.originalPrice!,
                            context: context,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.fade,
                          softWrap: false,
                          style: TextStyle(
                            decoration: TextDecoration.lineThrough,
                            decorationColor: gearix.textSecondary,
                            color: gearix.textSecondary,
                            fontSize: 9.5,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 9),
                ],
              ),
            ),
          ),
          SizedBox(
            height: 42,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: widget.product.isInStock
                    ? gearix.buttonGradient
                    : null,
                color: widget.product.isInStock ? null : gearix.subtleFill,
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: widget.product.isInStock ? _addToCart : null,
                  child: Center(
                    child: AnimatedSwitcher(
                      duration: reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 180),
                      transitionBuilder: (child, animation) => ScaleTransition(
                        scale: animation,
                        child: FadeTransition(opacity: animation, child: child),
                      ),
                      child: Row(
                        key: ValueKey(_showAdded),
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            !widget.product.isInStock
                                ? context.l10n.catUnavailableButton
                                : _showAdded
                                ? context.l10n.catAdded
                                : context.l10n.catAddToCartButton,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.65,
                              color: widget.product.isInStock
                                  ? Colors.white
                                  : gearix.textSecondary,
                            ),
                          ),
                          if (widget.product.isInStock) ...[
                            const SizedBox(width: 7),
                            Icon(
                              _showAdded
                                  ? Icons.check_rounded
                                  : Icons.shopping_bag_outlined,
                              size: 17,
                              color: Colors.white,
                            ),
                          ],
                        ],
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

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Listener(
        onPointerDown: (_) => setState(() => _pressed = true),
        onPointerUp: (_) => setState(() => _pressed = false),
        onPointerCancel: (_) => setState(() => _pressed = false),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: reduceMotion ? 1 : .97, end: 1),
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
          child: card,
          builder: (context, entrance, child) => Opacity(
            opacity: entrance,
            child: AnimatedScale(
              scale: _pressed && !reduceMotion
                  ? .985
                  : _hovered && !reduceMotion
                  ? 1.012
                  : 1,
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 130),
              curve: Curves.easeOut,
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _DiscountBadge extends StatelessWidget {
  const _DiscountBadge({required this.percent});

  final int percent;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Container(
      decoration: ShapeDecoration(
        color: gearix.error,
        shape: const GearixCutBorder(radius: 4, cut: 7),
        shadows: [
          BoxShadow(
            color: gearix.error.withValues(alpha: 0.35),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
      child: Text(
        context.l10n.catDiscountPercent(percent),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _FavoriteButton extends StatelessWidget {
  const _FavoriteButton({required this.selected, required this.onPressed});

  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Semantics(
      button: true,
      label: selected
          ? context.l10n.catRemoveFavorite
          : context.l10n.catAddFavorite,
      child: Material(
        color: gearix.subtleFill.withValues(alpha: 0.9),
        shape: const GearixCutBorder(radius: 8, cut: 8),
        child: InkWell(
          customBorder: const GearixCutBorder(radius: 8, cut: 8),
          onTap: onPressed,
          child: SizedBox.square(
            dimension: 32,
            child: AnimatedSwitcher(
              duration: MediaQuery.maybeOf(context)?.disableAnimations ?? false
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              transitionBuilder: (child, animation) =>
                  ScaleTransition(scale: animation, child: child),
              child: Icon(
                selected
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                key: ValueKey(selected),
                color: selected ? gearix.error : gearix.textSecondary,
                size: 18,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
