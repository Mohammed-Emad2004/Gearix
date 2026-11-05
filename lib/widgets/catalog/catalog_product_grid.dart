import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';

import '../../models/product.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';
import '../app_chrome.dart';
import 'product_card.dart';

class CatalogProductGrid extends StatelessWidget {
  const CatalogProductGrid({
    required this.products,
    required this.isFavorite,
    required this.onFavoritePressed,
    required this.onAddToCart,
    required this.onProductPressed,
    super.key,
    this.topPadding = 22,
    this.bottomPadding = 24,
    this.emptyTitle,
    this.emptyMessage,
    this.isLoading = false,
  });

  final List<Product> products;
  final bool Function(Product product) isFavorite;
  final ValueChanged<Product> onFavoritePressed;
  final bool Function(Product product) onAddToCart;
  final ValueChanged<Product> onProductPressed;
  final double topPadding;
  final double bottomPadding;
  final String? emptyTitle;
  final String? emptyMessage;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final contentWidth = constraints.maxWidth
            .clamp(0, GearixBreakpoints.maxContent)
            .toDouble();
        final columns = contentWidth < 340
            ? 1
            : GearixBreakpoints.productColumns(contentWidth);
        final textScale = MediaQuery.textScalerOf(context).scale(1);
        final extent = textScale > 1.15 ? 350.0 : 320.0;
        final reduceMotion =
            MediaQuery.maybeOf(context)?.disableAnimations ?? false;
        final contentKey = isLoading
            ? 'loading'
            : products.isEmpty
            ? 'empty'
            : products.map((product) => product.id).join('|');

        Widget content;
        if (isLoading) {
          content = _CatalogSkeletonGrid(
            key: const ValueKey('loading'),
            columns: columns,
            extent: extent,
            topPadding: topPadding,
            bottomPadding: bottomPadding,
          );
        } else if (products.isEmpty) {
          content = _EmptyCatalog(
            key: const ValueKey('empty'),
            title: emptyTitle ?? context.l10n.catNoProducts,
            message: emptyMessage ?? context.l10n.catNoProductsMessage,
          );
        } else {
          content = GridView.builder(
            key: ValueKey(contentKey),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(
              context.adaptivePagePadding,
              topPadding,
              context.adaptivePagePadding,
              bottomPadding,
            ),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: 18,
              crossAxisSpacing: 16,
              mainAxisExtent: extent,
            ),
            itemCount: products.length,
            itemBuilder: (context, index) {
              final product = products[index];
              return ProductCard(
                key: ValueKey(product.id),
                product: product,
                isFavorite: isFavorite(product),
                onFavoritePressed: () => onFavoritePressed(product),
                onAddToCart: () => onAddToCart(product),
                onPressed: () => onProductPressed(product),
              );
            },
          );
        }

        return Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: contentWidth,
            height: constraints.maxHeight,
            child: AnimatedSwitcher(
              duration: reduceMotion ? Duration.zero : GearixMotion.standard,
              switchInCurve: GearixMotion.entrance,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, animation) =>
                  FadeTransition(opacity: animation, child: child),
              child: content,
            ),
          ),
        );
      },
    );
  }
}

class _CatalogSkeletonGrid extends StatelessWidget {
  const _CatalogSkeletonGrid({
    super.key,
    required this.columns,
    required this.extent,
    required this.topPadding,
    required this.bottomPadding,
  });

  final int columns;
  final double extent;
  final double topPadding;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        context.adaptivePagePadding,
        topPadding,
        context.adaptivePagePadding,
        bottomPadding,
      ),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        mainAxisSpacing: 18,
        crossAxisSpacing: 16,
        mainAxisExtent: extent,
      ),
      itemCount: columns * 2,
      itemBuilder: (context, _) => const _ProductCardSkeleton(),
    );
  }
}

class _ProductCardSkeleton extends StatelessWidget {
  const _ProductCardSkeleton();

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
      decoration: BoxDecoration(
        color: gearix.card,
        borderRadius: BorderRadius.circular(GearixRadius.large),
        border: Border.all(color: gearix.border),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GearixSkeleton(height: 122, borderRadius: GearixRadius.medium),
          SizedBox(height: 14),
          GearixSkeleton(width: 72, height: 10, borderRadius: 5),
          SizedBox(height: 10),
          GearixSkeleton(height: 14, borderRadius: 6),
          SizedBox(height: 7),
          GearixSkeleton(width: 132, height: 14, borderRadius: 6),
          Spacer(),
          GearixSkeleton(width: 104, height: 18, borderRadius: 6),
          SizedBox(height: 14),
          GearixSkeleton(height: 42, borderRadius: GearixRadius.medium),
        ],
      ),
    );
  }
}

class _EmptyCatalog extends StatelessWidget {
  const _EmptyCatalog({super.key, required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: gearix.accent.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.search_off_rounded,
                color: gearix.accent,
                size: 42,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: gearix.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: gearix.textSecondary,
                fontSize: 14,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
