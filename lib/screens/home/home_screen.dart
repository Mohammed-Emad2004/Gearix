import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';

import 'package:flutter/services.dart';

import '../../features/chat/chat_screen.dart';

import '../../models/product.dart';
import '../../navigation/app_routes.dart';
import '../../navigation/main_navigation.dart';
import '../../state/app_store.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';
import '../../theme/gearix_shapes.dart';
import '../../widgets/app_chrome.dart';
import '../../widgets/cart_motion.dart';
import '../../widgets/catalog/catalog_formatters.dart';
import '../../widgets/catalog/catalog_product_grid.dart';
import '../../widgets/catalog/product_artwork.dart';
import '../../widgets/catalog/product_card.dart';
import '../../widgets/gearix_surface.dart';
import '../../widgets/gearix_motion.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.store});

  final AppStore store;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<
    ({
      String title,
      String subtitle,
      String tag,
      ProductCategory category,
      LinearGradient gradient,
    })
  >
  get _banners => [
    (
      title: widget.store.isRemoteCatalog
          ? context.l10n.homeCatalogProducts
          : context.l10n.homeSuperDeals,
      subtitle: widget.store.isRemoteCatalog
          ? context.l10n.homeBrowseLaptopsSubtitle
          : context.l10n.catSaveUpTo(
              widget.store.products
                  .where(
                    (product) => product.category == ProductCategory.laptops,
                  )
                  .fold<int>(
                    0,
                    (discount, product) => product.discountPercent > discount
                        ? product.discountPercent
                        : discount,
                  ),
            ),
      tag: widget.store.isRemoteCatalog
          ? context.l10n.homeCatalogTag
          : context.l10n.homeLimited,
      category: ProductCategory.laptops,
      gradient: const LinearGradient(
        colors: [Color(0xFF0A1428), Color(0xFF0F3E7A), Color(0xFF15B8FF)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
    ),
    (
      title: context.l10n.homePerformance,
      subtitle: context.l10n.homePerformanceSubtitle,
      tag: context.l10n.homeNew,
      category: ProductCategory.desktops,
      gradient: const LinearGradient(
        colors: [Color(0xFF070B14), Color(0xFF132A4A), Color(0xFF00D8FF)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
    ),
    (
      title: context.l10n.homeUpgrade,
      subtitle: context.l10n.homeUpgradeSubtitle,
      tag: context.l10n.homeStock,
      category: ProductCategory.components,
      gradient: const LinearGradient(
        colors: [Color(0xFF0D172A), Color(0xFF1E3A8A), Color(0xFF3B82F6)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
    ),
  ];

  void _openProduct(Product product) {
    Navigator.pushNamed(context, AppRoutes.productDetails, arguments: product);
  }

  void _onCategorySelected(ProductCategory category) {
    widget.store.selectCategory(category);
    Navigator.pushNamed(context, AppRoutes.products, arguments: category);
  }

  List<Widget> _categoryCards() => [
    _CategoryCard(
      icon: Icons.laptop_mac_rounded,
      title: context.l10n.homeLaptops,
      onTap: () => _onCategorySelected(ProductCategory.laptops),
    ),
    _CategoryCard(
      icon: Icons.computer_rounded,
      title: context.l10n.homeDesktops,
      onTap: () => _onCategorySelected(ProductCategory.desktops),
    ),
    _CategoryCard(
      icon: Icons.memory_rounded,
      title: context.l10n.homeComponents,
      onTap: () => _onCategorySelected(ProductCategory.components),
    ),
    _CategoryCard(
      icon: Icons.keyboard_outlined,
      title: context.l10n.homeAccessories,
      onTap: () => _onCategorySelected(ProductCategory.accessories),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    final isDark = context.isDark;
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.15;
    final contentSide = viewportWidth > GearixBreakpoints.maxContent
        ? (viewportWidth - GearixBreakpoints.maxContent) / 2 + GearixSpacing.lg
        : GearixBreakpoints.pagePadding(viewportWidth);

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
            final discountedProducts = widget.store.products
                .where((p) => p.discountPercent > 0)
                .take(6)
                .toList(growable: false);

            final featuredProducts = widget.store.isRemoteCatalog
                ? widget.store.products.take(6).toList(growable: false)
                : widget.store.products
                      .where((p) => p.featured)
                      .take(6)
                      .toList(growable: false);

            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(child: _HomeHeader(store: widget.store)),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      contentSide,
                      GearixSpacing.md,
                      contentSide,
                      GearixSpacing.xs,
                    ),
                    child: GearixReveal(
                      child: _BannerCarousel(
                        banners: _banners,
                        onBannerTap: (category) =>
                            _onCategorySelected(category),
                      ),
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      contentSide,
                      14,
                      contentSide,
                      10,
                    ),
                    child: _SectionHeader(
                      title: context.l10n.homeCategories,
                      actionLabel: context.l10n.homeSeeAll,
                      onAction: () {
                        widget.store.resetFilters();
                        Navigator.pushNamed(context, AppRoutes.products);
                      },
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height:
                        120.0 +
                        (MediaQuery.textScalerOf(context).scale(1) - 1).clamp(
                              0,
                              double.infinity,
                            ) *
                            40,
                    child: viewportWidth >= GearixBreakpoints.compact
                        ? Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 620),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceEvenly,
                                children: _categoryCards(),
                              ),
                            ),
                          )
                        : ListView(
                            scrollDirection: Axis.horizontal,
                            padding: EdgeInsets.symmetric(
                              horizontal: contentSide - 4,
                            ),
                            children: _categoryCards(),
                          ),
                  ),
                ),
                if (discountedProducts.isNotEmpty) ...[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        contentSide,
                        18,
                        contentSide,
                        10,
                      ),
                      child: _SectionHeader(
                        title: context.l10n.homeHotDeals,
                        actionLabel: context.l10n.homeViewAll,
                        onAction: () =>
                            Navigator.pushNamed(context, AppRoutes.deals),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: _DealsRail(
                      products: discountedProducts,
                      sidePadding: contentSide,
                      onProductPressed: _openProduct,
                    ),
                  ),
                ],
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      contentSide,
                      22,
                      contentSide,
                      12,
                    ),
                    child: _SectionHeader(
                      title: widget.store.isRemoteCatalog
                          ? context.l10n.homeCatalogProducts
                          : context.l10n.homeFeatured,
                      actionLabel: context.l10n.homeExplore,
                      onAction: () {
                        widget.store.resetFilters();
                        Navigator.pushNamed(context, AppRoutes.products);
                      },
                    ),
                  ),
                ),
                if (widget.store.isLoadingProducts)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: contentSide),
                      child: const SizedBox(
                        height: 320,
                        child: CatalogSkeletonGrid(
                          columns: 2,
                          extent: 320,
                          topPadding: 0,
                          bottomPadding: 0,
                        ),
                      ),
                    ),
                  )
                else if (widget.store.productsError != null &&
                    featuredProducts.isEmpty)
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 220,
                      child: CatalogEmptyState(
                        title: context.l10n.catalogLoadFailedTitle,
                        message: context.l10n.catalogLoadFailedMessage,
                        action: FilledButton.icon(
                          onPressed: widget.store.retryLoadProducts,
                          icon: const Icon(Icons.refresh_rounded),
                          label: Text(context.l10n.catRetry),
                        ),
                      ),
                    ),
                  )
                else if (widget.store.productsLoaded &&
                    featuredProducts.isEmpty)
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 220,
                      child: CatalogEmptyState(
                        title: context.l10n.catNoProducts,
                        message: context.l10n.catNoProductsMessage,
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: contentSide),
                    sliver: SliverGrid(
                      gridDelegate: largeText
                          ? SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount:
                                  ((viewportWidth - contentSide * 2) / 240)
                                      .floor()
                                      .clamp(1, 6),
                              mainAxisExtent: 350,
                              mainAxisSpacing: 12,
                              crossAxisSpacing: 12,
                            )
                          : SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 230,
                              mainAxisExtent: 320,
                              mainAxisSpacing: 12,
                              crossAxisSpacing: 12,
                            ),
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final product = featuredProducts[index];
                        final isFav = widget.store.isFavorite(product);
                        return ProductCard(
                          product: product,
                          isFavorite: isFav,
                          onFavoritePressed: () =>
                              widget.store.toggleFavorite(product),
                          onAddToCart: () {
                            final added = widget.store.addToCart(product);
                            ScaffoldMessenger.of(context)
                              ..hideCurrentSnackBar()
                              ..showSnackBar(
                                SnackBar(
                                  content: Text(
                                    added
                                        ? context.l10n.homeAdded(
                                            product.brand.isEmpty
                                                ? product.name
                                                : product.brand,
                                          )
                                        : context.l10n.catCartStockUpdated,
                                  ),
                                  action: added
                                      ? SnackBarAction(
                                          label: context.l10n.homeViewCart,
                                          textColor: gearix.accent,
                                          onPressed: () => Navigator.pushNamed(
                                            context,
                                            AppRoutes.cart,
                                          ),
                                        )
                                      : null,
                                  behavior: SnackBarBehavior.floating,
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            return added;
                          },
                          onPressed: () => _openProduct(product),
                        );
                      }, childCount: featuredProducts.length),
                    ),
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 28)),
              ],
            );
          },
        ),
        floatingActionButton: FloatingActionButton(
          tooltip: context.l10n.homeAssistant,
          backgroundColor: gearix.primary,
          child: const Icon(Icons.chat_bubble_outline, color: Colors.white),
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const ChatScreen()),
            );
          },
        ),
        bottomNavigationBar: AnimatedBuilder(
          animation: widget.store,
          builder: (context, _) => GearixBottomBar(
            current: MainDestination.home,
            cartCount: widget.store.cartItemCount,
            onSelected: (destination) =>
                openMainDestination(context, destination),
          ),
        ),
      ),
    );
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({required this.store});

  final AppStore store;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    final isDark = context.isDark;
    final top = MediaQuery.paddingOf(context).top;

    return ClipPath(
      clipper: const AngularBottomClipper(cut: 20),
      child: Container(
        padding: EdgeInsets.fromLTRB(
          context.adaptivePagePadding,
          top + 12,
          context.adaptivePagePadding,
          20,
        ),
        decoration: BoxDecoration(gradient: gearix.brandGradient),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: GearixBreakpoints.maxContent,
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: ShapeDecoration(
                        shape: const GearixCutBorder(radius: 8, cut: 11),
                        shadows: [
                          BoxShadow(
                            color: gearix.accent.withValues(alpha: 0.35),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Image.asset(
                        'assets/images/gearix_logo.png',
                        width: 44,
                        height: 44,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'GEARIX',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.2,
                            ),
                          ),
                          Text(
                            context.l10n.homeTagline,
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 11.5,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: isDark
                          ? context.l10n.homeLight
                          : context.l10n.homeDark,
                      icon: Icon(
                        isDark
                            ? Icons.light_mode_rounded
                            : Icons.dark_mode_rounded,
                        color: isDark ? const Color(0xFFFBBF24) : Colors.white,
                        size: 22,
                      ),
                      onPressed: () => store.toggleTheme(),
                    ),
                    IconButton(
                      tooltip: context.l10n.homeFavorites,
                      icon: const Icon(
                        Icons.favorite_border_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                      onPressed: () =>
                          Navigator.pushNamed(context, AppRoutes.favorites),
                    ),
                    IconButton(
                      tooltip: context.l10n.coreCart,
                      icon: CartMotionTarget(
                        count: store.cartItemCount,
                        backgroundColor: gearix.accent,
                        textColor: isDark ? Colors.black : Colors.white,
                        child: const Icon(
                          Icons.shopping_bag_outlined,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                      onPressed: () =>
                          Navigator.pushNamed(context, AppRoutes.cart),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Semantics(
                  button: true,
                  label: context.l10n.homeSearchLabel,
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => Navigator.pushNamed(
                        context,
                        AppRoutes.products,
                        arguments: 'search',
                      ),
                      customBorder: const GearixCutBorder(radius: 10, cut: 12),
                      child: Ink(
                        height: 46,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: ShapeDecoration(
                          color: isDark ? gearix.card : Colors.white,
                          shape: GearixCutBorder(
                            radius: 10,
                            cut: 12,
                            side: BorderSide(
                              color: isDark
                                  ? gearix.border
                                  : Colors.transparent,
                              width: 1,
                            ),
                          ),
                          shadows: [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: isDark ? 0.25 : 0.08,
                              ),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.search_rounded,
                              color: gearix.primary,
                              size: 22,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                context.l10n.homeSearchHint,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: gearix.textSecondary,
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BannerCarousel extends StatefulWidget {
  const _BannerCarousel({required this.banners, required this.onBannerTap});

  final List<
    ({
      ProductCategory category,
      LinearGradient gradient,
      String subtitle,
      String tag,
      String title,
    })
  >
  banners;
  final ValueChanged<ProductCategory> onBannerTap;

  @override
  State<_BannerCarousel> createState() => _BannerCarouselState();
}

class _BannerCarouselState extends State<_BannerCarousel> {
  final _controller = PageController();
  final _focusNode = FocusNode(debugLabel: 'Home promotions');
  int _currentIndex = 0;

  void _goTo(int index) {
    final next = index.clamp(0, widget.banners.length - 1);
    if (!_controller.hasClients || next == _currentIndex) return;
    if (context.reduceMotion) {
      _controller.jumpToPage(next);
    } else {
      _controller.animateToPage(
        next,
        duration: GearixMotion.standard,
        curve: GearixMotion.entrance,
      );
    }
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final forward = event.logicalKey == LogicalKeyboardKey.arrowRight;
    if (!forward && event.logicalKey != LogicalKeyboardKey.arrowLeft) {
      return KeyEventResult.ignored;
    }
    final direction = Directionality.of(context) == TextDirection.rtl ? -1 : 1;
    _goTo(_currentIndex + (forward ? direction : -direction));
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Focus(
      key: const ValueKey('home-promo-carousel'),
      focusNode: _focusNode,
      onKeyEvent: _handleKey,
      child: Column(
        children: [
          SizedBox(
            height: MediaQuery.textScalerOf(context)
                .scale(154)
                .clamp(154, double.infinity),
            child: PageView.builder(
              controller: _controller,
              allowImplicitScrolling: true,
              itemCount: widget.banners.length,
              onPageChanged: (index) => setState(() => _currentIndex = index),
              itemBuilder: (context, index) {
                final banner = widget.banners[index];
                return InkWell(
                  customBorder: const GearixCutBorder(radius: 12, cut: 16),
                  onTap: () => widget.onBannerTap(banner.category),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      20,
                      18,
                      16,
                      18,
                    ),
                    decoration: ShapeDecoration(
                      gradient: banner.gradient,
                      shape: GearixCutBorder(
                        radius: 12,
                        cut: 16,
                        side: BorderSide(
                          color: gearix.border.withValues(alpha: 0.3),
                          width: 1,
                        ),
                      ),
                      shadows: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.22),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 3,
                                ),
                                decoration: ShapeDecoration(
                                  color: Colors.white.withValues(alpha: 0.18),
                                  shape: GearixCutBorder(
                                    radius: 5,
                                    cut: 7,
                                    side: BorderSide(
                                      color: Colors.white.withValues(
                                        alpha: 0.3,
                                      ),
                                      width: 0.8,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  banner.tag,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                banner.title,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.5,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                banner.subtitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        GearixIconTile(
                          icon: Icons.arrow_forward_rounded,
                          size: 42,
                          iconSize: 20,
                          color: Colors.white,
                          background: Colors.white.withValues(alpha: 0.2),
                          cut: 12,
                          radius: 8,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(widget.banners.length, (index) {
              final active = index == _currentIndex;
              return Semantics(
                button: true,
                selected: active,
                label: context.l10n.corePage(index + 1, widget.banners.length),
                child: Tooltip(
                  message: context.l10n.corePage(
                    index + 1,
                    widget.banners.length,
                  ),
                  child: InkResponse(
                    key: ValueKey('home-promo-page-$index'),
                    onTap: () => _goTo(index),
                    radius: 22,
                    child: SizedBox.square(
                      dimension: 44,
                      child: Center(
                        child: AnimatedContainer(
                          duration: GearixMotion.adaptive(
                            context,
                            GearixMotion.quick,
                          ),
                          curve: GearixMotion.entrance,
                          width: active ? 24 : 7,
                          height: 6,
                          decoration: BoxDecoration(
                            color: active ? gearix.primary : gearix.border,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

/// The list stays outside the scroll-position builder: paging feedback must not
/// rebuild every product preview on every scroll tick.
class _DealsRail extends StatefulWidget {
  const _DealsRail({
    required this.products,
    required this.sidePadding,
    required this.onProductPressed,
  });
  final List<Product> products;
  final double sidePadding;
  final ValueChanged<Product> onProductPressed;

  @override
  State<_DealsRail> createState() => _DealsRailState();
}

class _DealsRailState extends State<_DealsRail> {
  final _controller = ScrollController();
  final _focusNode = FocusNode(debugLabel: 'Home deals');
  final _offset = ValueNotifier<double>(0);

  @override
  void initState() {
    super.initState();
    _controller.addListener(_updateOffset);
  }

  void _updateOffset() => _offset.value = _controller.offset;

  void _move(int direction) {
    if (!_controller.hasClients || !_controller.position.hasContentDimensions) {
      return;
    }
    final position = _controller.position;
    final next =
        (_controller.offset + direction * position.viewportDimension * .8)
            .clamp(position.minScrollExtent, position.maxScrollExtent);
    if (context.reduceMotion) {
      _controller.jumpTo(next);
    } else {
      _controller.animateTo(
        next,
        duration: GearixMotion.standard,
        curve: GearixMotion.entrance,
      );
    }
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final forward = event.logicalKey == LogicalKeyboardKey.arrowRight;
    if (!forward && event.logicalKey != LogicalKeyboardKey.arrowLeft) {
      return KeyEventResult.ignored;
    }
    final direction = Directionality.of(context) == TextDirection.rtl ? -1 : 1;
    _move(forward ? direction : -direction);
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    _offset.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final contentWidth = widget.products.length * 152.0 - 12;
      final hasOverflow =
          contentWidth + widget.sidePadding * 2 > constraints.maxWidth;
      return Focus(
        key: const ValueKey('home-deals-rail'),
        focusNode: _focusNode,
        onKeyEvent: _handleKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 198,
              child: ListView.separated(
                key: const ValueKey('home-deals-list'),
                controller: _controller,
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: widget.sidePadding),
                itemCount: widget.products.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, index) => _DealPreviewCard(
                  product: widget.products[index],
                  onTap: () => widget.onProductPressed(widget.products[index]),
                ),
              ),
            ),
            if (hasOverflow)
              Padding(
                padding: EdgeInsetsDirectional.only(end: widget.sidePadding),
                child: ValueListenableBuilder<double>(
                  valueListenable: _offset,
                  builder: (context, offset, _) {
                    final maxOffset =
                        _controller.hasClients &&
                            _controller.position.hasContentDimensions
                        ? _controller.position.maxScrollExtent
                        : contentWidth +
                              widget.sidePadding * 2 -
                              constraints.maxWidth;
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        IconButton(
                          key: const ValueKey('home-deals-previous'),
                          tooltip: context.l10n.homePreviousItems,
                          onPressed: offset > .5 ? () => _move(-1) : null,
                          icon: const Icon(Icons.arrow_back_rounded, size: 20),
                        ),
                        IconButton(
                          key: const ValueKey('home-deals-next'),
                          tooltip: context.l10n.homeNextItems,
                          onPressed: offset < maxOffset - .5
                              ? () => _move(1)
                              : null,
                          icon: const Icon(
                            Icons.arrow_forward_rounded,
                            size: 20,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5),
      child: SizedBox(
        width: 84,
        child: GearixCard(
          onTap: onTap,
          accentEdge: false,
          gradient: false,
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          cut: 12,
          shadows: const [],
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              GearixIconTile(
                icon: icon,
                size: 44,
                iconSize: 22,
                cut: 12,
                radius: 8,
              ),
              const SizedBox(height: 8),
              Text(
                title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: gearix.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DealPreviewCard extends StatelessWidget {
  const _DealPreviewCard({required this.product, required this.onTap});

  final Product product;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    final isDark = context.isDark;

    return SizedBox(
      width: 140,
      child: GearixCard(
        onTap: onTap,
        accentEdge: false,
        gradient: false,
        cut: 12,
        padding: const EdgeInsets.all(8),
        shadows: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.06),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                SizedBox(
                  height: 82,
                  width: double.infinity,
                  child: ProductArtwork(product: product),
                ),
                PositionedDirectional(
                  top: 0,
                  start: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: ShapeDecoration(
                      color: gearix.error,
                      shape: const GearixCutBorder(radius: 4, cut: 7),
                    ),
                    child: Text(
                      context.l10n.catDiscountPercent(product.discountPercent),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              product.name,
              textDirection: TextDirection.ltr,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                height: 1.2,
                color: gearix.textPrimary,
              ),
            ),
            const Spacer(),
            Row(
              children: [
                Expanded(
                  child: Text(
                    formatEgp(product.price, context: context),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isDark ? gearix.accent : gearix.primary,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.actionLabel,
    required this.onAction,
  });

  final String title;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            title,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: gearix.textPrimary,
              letterSpacing: -0.2,
            ),
          ),
        ),
        TextButton(
          onPressed: onAction,
          style: TextButton.styleFrom(
            foregroundColor: gearix.primary,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            textStyle: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
          child: Text(actionLabel),
        ),
      ],
    );
  }
}
