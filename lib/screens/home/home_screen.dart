import 'package:flutter/material.dart';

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
import '../../widgets/catalog/product_artwork.dart';
import '../../widgets/catalog/product_card.dart';
import '../../widgets/gearix_surface.dart';
import '../catalog/product_details_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.store});

  final AppStore store;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  int _bannerIndex = 0;
  late final AnimationController _entranceCtrl;
  bool _entranceStarted = false;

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
      title: context.l10n.homeSuperDeals,
      subtitle: context.l10n.homeSuperDealsSubtitle,
      tag: context.l10n.homeLimited,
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
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        pageBuilder: (_, anim, secondaryAnim) => ProductDetailsScreen(
          product: product,
          store: widget.store,
          onCartRequested: () => Navigator.pushNamed(context, AppRoutes.cart),
        ),
        transitionDuration: GearixMotion.standard,
        reverseTransitionDuration: GearixMotion.quick,
        transitionsBuilder: (ctx, anim, _, child) {
          if (ctx.reduceMotion) return child;
          final curved = CurvedAnimation(
            parent: anim,
            curve: GearixMotion.entrance,
          );
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0.03, 0.01),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          );
        },
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _entranceCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_entranceStarted) {
      _entranceStarted = true;
      if (!context.reduceMotion) {
        _entranceCtrl.forward();
      } else {
        _entranceCtrl.value = 1;
      }
    }
  }

  @override
  void dispose() {
    _entranceCtrl.dispose();
    super.dispose();
  }

  void _onCategorySelected(ProductCategory category) {
    widget.store.selectCategory(category);
    Navigator.pushNamed(context, AppRoutes.products);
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

            final featuredProducts = widget.store.products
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
                    child: _BannerCarousel(
                      banners: _banners,
                      currentIndex: _bannerIndex,
                      onPageChanged: (index) =>
                          setState(() => _bannerIndex = index),
                      onBannerTap: (category) => _onCategorySelected(category),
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
                    child: SizedBox(
                      height: 198,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: EdgeInsets.symmetric(horizontal: contentSide),
                        itemCount: discountedProducts.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (context, index) {
                          final product = discountedProducts[index];
                          return _DealPreviewCard(
                            product: product,
                            onTap: () => _openProduct(product),
                          );
                        },
                      ),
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
                      title: context.l10n.homeFeatured,
                      actionLabel: context.l10n.homeExplore,
                      onAction: () {
                        widget.store.resetFilters();
                        Navigator.pushNamed(context, AppRoutes.products);
                      },
                    ),
                  ),
                ),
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
                                      ? context.l10n.homeAdded(product.brand)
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
          backgroundColor: Colors.deepPurple,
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
                      onTap: () =>
                          Navigator.pushNamed(context, AppRoutes.products),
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

class _BannerCarousel extends StatelessWidget {
  const _BannerCarousel({
    required this.banners,
    required this.currentIndex,
    required this.onPageChanged,
    required this.onBannerTap,
  });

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
  final int currentIndex;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<ProductCategory> onBannerTap;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Column(
      children: [
        SizedBox(
          height: MediaQuery.textScalerOf(context)
              .scale(154)
              .clamp(154, double.infinity),
          child: PageView.builder(
            itemCount: banners.length,
            onPageChanged: onPageChanged,
            itemBuilder: (context, index) {
              final banner = banners[index];
              return InkWell(
                customBorder: const GearixCutBorder(radius: 12, cut: 16),
                onTap: () => onBannerTap(banner.category),
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  padding: const EdgeInsetsDirectional.fromSTEB(20, 18, 16, 18),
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
                                    color: Colors.white.withValues(alpha: 0.3),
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
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(banners.length, (index) {
            final active = index == currentIndex;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: active ? 20 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: active ? gearix.primary : gearix.border,
                borderRadius: BorderRadius.circular(3),
              ),
            );
          }),
        ),
      ],
    );
  }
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
      child: InkWell(
        customBorder: const GearixCutBorder(radius: 12, cut: 12),
        onTap: onTap,
        child: Container(
          width: 84,
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: ShapeDecoration(
            color: gearix.card,
            shape: GearixCutBorder(
              radius: 12,
              cut: 12,
              side: BorderSide(color: gearix.border, width: 1),
            ),
            shadows: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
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

    return Container(
      width: 140,
      decoration: ShapeDecoration(
        color: gearix.card,
        shape: GearixCutBorder(
          radius: 12,
          cut: 12,
          side: BorderSide(color: gearix.border, width: 1),
        ),
        shadows: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.06),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: InkWell(
        customBorder: const GearixCutBorder(radius: 12, cut: 12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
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
                        '-${product.discountPercent}%',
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
