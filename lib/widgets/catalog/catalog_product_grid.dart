import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';

import '../../models/product.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';
import '../app_chrome.dart';
import 'product_card.dart';

class CatalogProductGrid extends StatefulWidget {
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
    this.emptyAction,
    this.resetScrollOnResultsChanged = true,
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
  final Widget? emptyAction;
  final bool resetScrollOnResultsChanged;

  @override
  State<CatalogProductGrid> createState() => _CatalogProductGridState();
}

class _CatalogProductGridState extends State<CatalogProductGrid>
    with SingleTickerProviderStateMixin {
  final _scrollController = ScrollController(keepScrollOffset: false);
  late final _refreshController = AnimationController(
    vsync: this,
    duration: GearixMotion.standard,
    value: 1,
  );

  @override
  void didUpdateWidget(CatalogProductGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changed =
        oldWidget.isLoading != widget.isLoading ||
        oldWidget.products.length != widget.products.length ||
        oldWidget.products.indexed.any(
          (entry) =>
              entry.$1 >= widget.products.length ||
              entry.$2.id != widget.products[entry.$1].id,
        );
    if (!changed) return;
    if (context.reduceMotion) {
      _refreshController.value = 1;
    } else {
      _refreshController.forward(from: 0);
    }
    if (widget.resetScrollOnResultsChanged) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scrollController.hasClients) {
          _scrollController.jumpTo(0);
        }
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _refreshController.value = 1;
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _refreshController.dispose();
    super.dispose();
  }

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
        Widget content;
        if (widget.isLoading) {
          content = CatalogSkeletonGrid(
            key: const ValueKey('loading'),
            columns: columns,
            extent: extent,
            topPadding: widget.topPadding,
            bottomPadding: widget.bottomPadding,
          );
        } else if (widget.products.isEmpty) {
          content = CatalogEmptyState(
            key: const ValueKey('empty'),
            title: widget.emptyTitle ?? context.l10n.catNoProducts,
            message: widget.emptyMessage ?? context.l10n.catNoProductsMessage,
            action: widget.emptyAction,
          );
        } else {
          content = GridView.builder(
            key: const ValueKey('products'),
            controller: _scrollController,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(
              context.adaptivePagePadding,
              widget.topPadding,
              context.adaptivePagePadding,
              widget.bottomPadding,
            ),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: 18,
              crossAxisSpacing: 16,
              mainAxisExtent: extent,
            ),
            itemCount: widget.products.length,
            findChildIndexCallback: (key) {
              if (key is! ValueKey<String>) return null;
              final index = widget.products.indexWhere(
                (product) => product.id == key.value,
              );
              return index < 0 ? null : index;
            },
            itemBuilder: (context, index) {
              final product = widget.products[index];
              return ProductCard(
                key: ValueKey(product.id),
                product: product,
                isFavorite: widget.isFavorite(product),
                onFavoritePressed: () => widget.onFavoritePressed(product),
                onAddToCart: () => widget.onAddToCart(product),
                onPressed: () => widget.onProductPressed(product),
              );
            },
          );
        }

        return Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: contentWidth,
            height: constraints.maxHeight,
            // A single live grid avoids duplicate Hero tags and stale tappable
            // results while search/filter changes are being presented.
            child: AnimatedBuilder(
              animation: _refreshController,
              child: content,
              builder: (context, child) {
                final progress = reduceMotion
                    ? 1.0
                    : GearixMotion.entrance.transform(_refreshController.value);
                return Opacity(
                  opacity: .9 + .1 * progress,
                  child: Transform.translate(
                    offset: Offset(0, 6 * (1 - progress)),
                    child: child,
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class CatalogSkeletonGrid extends StatelessWidget {
  const CatalogSkeletonGrid({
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
      itemBuilder: (context, _) => const ProductCardSkeleton(),
    );
  }
}

class ProductCardSkeleton extends StatelessWidget {
  const ProductCardSkeleton({super.key});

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

class CatalogEmptyState extends StatelessWidget {
  const CatalogEmptyState({
    super.key,
    required this.title,
    required this.message,
    this.action,
  });

  final String title;
  final String message;
  final Widget? action;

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
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    );
  }
}
