import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';

import '../../models/cart_line.dart';
import '../../models/product.dart';
import '../../navigation/app_routes.dart';
import '../../navigation/main_navigation.dart';
import '../../state/app_store.dart';
import '../../theme/app_theme.dart';
import '../../theme/gearix_shapes.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/app_chrome.dart';
import '../../widgets/cart_motion.dart';
import '../../widgets/catalog/catalog_formatters.dart';
import '../../widgets/catalog/product_artwork.dart';

Duration _motionDuration(BuildContext context, int milliseconds) {
  final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
  return reduceMotion ? Duration.zero : Duration(milliseconds: milliseconds);
}

void _removeCartLine(BuildContext context, AppStore store, CartLine line) {
  final messenger = ScaffoldMessenger.of(context);
  final message = context.l10n.shopRemoved(line.product.name);
  final undo = context.l10n.shopUndo;
  store.removeFromCart(line.product);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        action: SnackBarAction(
          label: undo,
          onPressed: () {
            // Undo restores the removed units without overwriting a later addition.
            store.addToCart(line.product, quantity: line.quantity);
          },
        ),
      ),
    );
}

class CartScreen extends StatefulWidget {
  const CartScreen({super.key, required this.store});

  final AppStore store;

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  final _promoController = TextEditingController();
  bool _isApplyingPromo = false;

  @override
  void dispose() {
    _promoController.dispose();
    super.dispose();
  }

  void _applyPromo() {
    final gearix = context.gearix;
    final code = _promoController.text.trim();
    if (code.isEmpty) return;
    setState(() => _isApplyingPromo = true);

    final success = widget.store.applyPromoCode(code);
    setState(() => _isApplyingPromo = false);

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            success
                ? context.l10n.shopPromoApplied(code)
                : context.l10n.shopInvalidPromo,
          ),
          backgroundColor: success ? gearix.success : gearix.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    if (success) {
      _promoController.clear();
      FocusManager.instance.primaryFocus?.unfocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final isEmpty = widget.store.cartItems.isEmpty;
        return Scaffold(
          backgroundColor: gearix.background,
          body: Column(
            children: [
              GradientHeader(
                title: context.l10n.shopCartTitle(widget.store.cartItemCount),
                height: 74,
                actions: [
                  if (!isEmpty)
                    IconButton(
                      tooltip: context.l10n.shopClearCart,
                      icon: const Icon(
                        Icons.delete_sweep_outlined,
                        color: Colors.white,
                      ),
                      onPressed: () => _confirmClearCart(context),
                    ),
                ],
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: _motionDuration(context, 280),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(
                      scale: Tween<double>(begin: .985, end: 1).animate(
                        CurvedAnimation(
                          parent: animation,
                          curve: Curves.easeOut,
                        ),
                      ),
                      child: child,
                    ),
                  ),
                  child: isEmpty
                      ? KeyedSubtree(
                          key: const ValueKey('empty-cart'),
                          child: _EmptyCartView(store: widget.store),
                        )
                      : KeyedSubtree(
                          key: const ValueKey('filled-cart'),
                          child: _CartListView(
                            store: widget.store,
                            promoController: _promoController,
                            isApplyingPromo: _isApplyingPromo,
                            onApplyPromo: _applyPromo,
                          ),
                        ),
                ),
              ),
            ],
          ),
          bottomNavigationBar: GearixBottomBar(
            current: MainDestination.cart,
            cartCount: widget.store.cartItemCount,
            onSelected: (destination) =>
                openMainDestination(context, destination),
          ),
        );
      },
    );
  }

  void _confirmClearCart(BuildContext context) {
    final gearix = context.gearix;
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        icon: Icon(Icons.delete_sweep_outlined, color: gearix.error),
        title: Text(context.l10n.shopClearCartTitle),
        content: Text(
          context.l10n.shopClearCartBody,
          textAlign: TextAlign.center,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text(context.l10n.shopCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: gearix.error),
            onPressed: () {
              Navigator.pop(dialogCtx);
              widget.store.clearCart();
            },
            child: Text(context.l10n.shopClearAll),
          ),
        ],
      ),
    );
  }
}

class _EmptyCartView extends StatelessWidget {
  const _EmptyCartView({required this.store});

  final AppStore store;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    final suggested = store.products.take(4).toList();
    return LayoutBuilder(
      builder: (context, constraints) {
        final useGrid = constraints.maxWidth >= 720;
        final horizontalPadding = constraints.maxWidth < 380 ? 14.0 : 20.0;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            26,
            horizontalPadding,
            36,
          ),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1040),
              child: Column(
                children: [
                  TweenAnimationBuilder<double>(
                    duration: _motionDuration(context, 520),
                    curve: Curves.easeOutBack,
                    tween: Tween(begin: .82, end: 1),
                    builder: (context, value, child) =>
                        Transform.scale(scale: value, child: child),
                    child: Container(
                      width: 112,
                      height: 112,
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          colors: [
                            gearix.accent.withValues(alpha: .2),
                            gearix.accent.withValues(alpha: .05),
                          ],
                        ),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: gearix.accent.withValues(alpha: .3),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: gearix.glow.withValues(alpha: .16),
                            blurRadius: 28,
                          ),
                        ],
                      ),
                      child: Icon(
                        Icons.shopping_cart_outlined,
                        size: 50,
                        color: gearix.accent,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    context.l10n.shopEmptyCartTitle,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: gearix.textPrimary,
                      letterSpacing: -.3,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Text(
                      context.l10n.shopEmptyCartBody,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: gearix.textSecondary,
                        fontSize: 13.5,
                        height: 1.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  GradientButton(
                    label: context.l10n.shopExploreCatalog,
                    icon: Icons.grid_view_rounded,
                    expanded: false,
                    onPressed: () => Navigator.pushReplacementNamed(
                      context,
                      AppRoutes.products,
                    ),
                  ),
                  const SizedBox(height: 38),
                  Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: gearix.accent.withValues(alpha: .12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.bolt_rounded,
                          color: gearix.accent,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          context.l10n.shopPopularHardware,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: gearix.textPrimary,
                          ),
                        ),
                      ),
                      Text(
                        context.l10n.shopCuratedForYou,
                        style: TextStyle(
                          color: gearix.accent,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (useGrid)
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: suggested.length,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                            mainAxisExtent: 86,
                          ),
                      itemBuilder: (context, index) => _SuggestedProductTile(
                        product: suggested[index],
                        store: store,
                      ),
                    )
                  else
                    for (final product in suggested) ...[
                      _SuggestedProductTile(product: product, store: store),
                      const SizedBox(height: 10),
                    ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SuggestedProductTile extends StatefulWidget {
  const _SuggestedProductTile({required this.product, required this.store});

  final Product product;
  final AppStore store;

  @override
  State<_SuggestedProductTile> createState() => _SuggestedProductTileState();
}

class _SuggestedProductTileState extends State<_SuggestedProductTile> {
  final _artworkKey = GlobalKey();
  final _buttonKey = GlobalKey();
  Timer? _feedbackTimer;
  bool _added = false;

  @override
  void dispose() {
    _feedbackTimer?.cancel();
    super.dispose();
  }

  void _add() {
    final added = widget.store.addToCart(widget.product);
    if (added) {
      CartMotionScope.maybeOf(context)?.flyToCart(
        sourceContext: context,
        sourceKey: _artworkKey,
        fallbackKey: _buttonKey,
        product: widget.product,
      );
    }
    _feedbackTimer?.cancel();
    setState(() => _added = added);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            added
                ? context.l10n.shopAddedToCart(widget.product.brand)
                : context.l10n.catCartStockUpdated,
          ),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    if (added) {
      _feedbackTimer = Timer(const Duration(milliseconds: 900), () {
        if (mounted) setState(() => _added = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Card(
      elevation: 0,
      shape: GearixCutBorder(
        radius: 12,
        cut: 14,
        side: BorderSide(color: gearix.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            SizedBox(
              key: _artworkKey,
              width: 58,
              height: 48,
              child: RepaintBoundary(
                child: ProductArtwork(product: widget.product),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.product.name,
                    textDirection: TextDirection.ltr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    formatEgp(widget.product.price, context: context),
                    style: TextStyle(
                      color: gearix.accent,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              key: _buttonKey,
              tooltip: _added
                  ? context.l10n.shopAdded
                  : context.l10n.shopAddToCart,
              onPressed: widget.product.isInStock ? _add : null,
              icon: AnimatedSwitcher(
                duration: _motionDuration(context, 180),
                transitionBuilder: (child, animation) =>
                    ScaleTransition(scale: animation, child: child),
                child: Icon(
                  _added
                      ? Icons.check_rounded
                      : Icons.add_shopping_cart_rounded,
                  key: ValueKey(_added),
                  size: 18,
                  color: _added ? gearix.success : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CartListView extends StatelessWidget {
  const _CartListView({
    required this.store,
    required this.promoController,
    required this.isApplyingPromo,
    required this.onApplyPromo,
  });

  final AppStore store;
  final TextEditingController promoController;
  final bool isApplyingPromo;
  final VoidCallback onApplyPromo;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;
        final horizontalPadding = constraints.maxWidth < 380 ? 12.0 : 18.0;
        final items = store.cartItems;

        Widget itemAt(int index) => _DismissibleCartItem(
          key: ValueKey(items[index].product.id),
          line: items[index],
          store: store,
        );

        if (wide) {
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1240),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        children: [
                          const _ShippingBanner(),
                          const SizedBox(height: 14),
                          Expanded(
                            child: Scrollbar(
                              child: ListView.separated(
                                padding: const EdgeInsetsDirectional.only(
                                  end: 8,
                                  bottom: 20,
                                ),
                                itemCount: items.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 12),
                                itemBuilder: (context, index) => itemAt(index),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 24),
                    SizedBox(
                      width: 370,
                      child: SingleChildScrollView(
                        child: _CartSummaryPanel(
                          store: store,
                          promoController: promoController,
                          isApplyingPromo: isApplyingPromo,
                          onApplyPromo: onApplyPromo,
                          elevated: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return Scrollbar(
          child: ListView.separated(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              14,
              horizontalPadding,
              28,
            ),
            itemCount: items.length + 2,
            separatorBuilder: (_, index) =>
                SizedBox(height: index == 0 ? 14 : 12),
            itemBuilder: (context, index) {
              if (index == 0) return const _ShippingBanner();
              if (index <= items.length) return itemAt(index - 1);
              return Padding(
                padding: const EdgeInsets.only(top: 4),
                child: _CartSummaryPanel(
                  store: store,
                  promoController: promoController,
                  isApplyingPromo: isApplyingPromo,
                  onApplyPromo: onApplyPromo,
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _ShippingBanner extends StatelessWidget {
  const _ShippingBanner();

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: ShapeDecoration(
        gradient: LinearGradient(
          colors: [
            gearix.success.withValues(alpha: .15),
            gearix.accent.withValues(alpha: .07),
          ],
        ),
        shape: GearixCutBorder(
          radius: 12,
          cut: 14,
          side: BorderSide(color: gearix.success.withValues(alpha: .28)),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: gearix.success.withValues(alpha: .14),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.local_shipping_rounded,
              color: gearix.success,
              size: 19,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.shopFreeDeliveryUnlocked,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: gearix.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  context.l10n.shopFreeDeliveryBody,
                  style: TextStyle(fontSize: 11.5, color: gearix.textSecondary),
                ),
              ],
            ),
          ),
          Icon(Icons.check_circle_rounded, color: gearix.success, size: 20),
        ],
      ),
    );
  }
}

class _DismissibleCartItem extends StatelessWidget {
  const _DismissibleCartItem({
    super.key,
    required this.line,
    required this.store,
  });

  final CartLine line;
  final AppStore store;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Dismissible(
      key: ValueKey('cart-${line.product.id}'),
      direction: DismissDirection.endToStart,
      movementDuration: GearixMotion.adaptive(context, GearixMotion.feedback),
      resizeDuration: context.reduceMotion ? null : GearixMotion.quick,
      background: Container(
        alignment: AlignmentDirectional.centerEnd,
        padding: const EdgeInsetsDirectional.only(end: 22),
        decoration: ShapeDecoration(
          color: gearix.error.withValues(alpha: .12),
          shape: const GearixCutBorder(radius: 12, cut: 14),
        ),
        child: Icon(Icons.delete_outline_rounded, color: gearix.error),
      ),
      onDismissed: (_) => _removeCartLine(context, store, line),
      child: _CartItemCard(line: line, store: store),
    );
  }
}

class _CartItemCard extends StatelessWidget {
  const _CartItemCard({required this.line, required this.store});

  final CartLine line;
  final AppStore store;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    final product = line.product;
    final maxReached = line.quantity >= product.stockCount;

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: GearixCutBorder(
        radius: 12,
        cut: 14,
        side: BorderSide(color: gearix.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Artwork container
            Container(
              width: 85,
              height: 75,
              decoration: ShapeDecoration(
                color: gearix.subtleFill,
                shape: GearixCutBorder(
                  radius: 12,
                  cut: 14,
                  side: BorderSide(color: gearix.border, width: 1),
                ),
              ),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: ProductArtwork(product: product),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              product.brand.toUpperCase(),
                              textDirection: TextDirection.ltr,
                              style: TextStyle(
                                color: gearix.accent,
                                fontWeight: FontWeight.w800,
                                fontSize: 10,
                                letterSpacing: 1.0,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              product.name,
                              textDirection: TextDirection.ltr,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                                height: 1.25,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: context.l10n.shopRemove,
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        padding: EdgeInsets.zero,
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          color: gearix.textSecondary,
                          size: 20,
                        ),
                        onPressed: () => _removeCartLine(context, store, line),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        formatEgp(product.price, context: context),
                        style: TextStyle(
                          color: gearix.primary,
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                      if (product.originalPrice != null)
                        Text(
                          formatEgp(product.originalPrice!, context: context),
                          style: TextStyle(
                            color: gearix.textSecondary,
                            fontSize: 11,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final compact =
                          constraints.maxWidth <
                          320 * MediaQuery.textScalerOf(context).scale(1);
                      final stepper = Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _QtyButton(
                            icon: Icons.remove,
                            semanticLabel: context.l10n.shopDecreaseQuantity,
                            onTap: () => line.quantity == 1
                                ? _removeCartLine(context, store, line)
                                : store.decrementCartItem(product),
                          ),
                          SizedBox(
                            width: 38,
                            child: Semantics(
                              liveRegion: true,
                              label:
                                  '${context.l10n.catQuantity}: ${localizedNumber(context, line.quantity)}',
                              child: ExcludeSemantics(
                                child: AnimatedSwitcher(
                                  duration: _motionDuration(context, 160),
                                  transitionBuilder: (child, animation) =>
                                      ScaleTransition(
                                        scale: animation,
                                        child: FadeTransition(
                                          opacity: animation,
                                          child: child,
                                        ),
                                      ),
                                  child: Text(
                                    localizedNumber(context, line.quantity),
                                    key: ValueKey(line.quantity),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          _QtyButton(
                            icon: Icons.add,
                            semanticLabel: context.l10n.shopIncreaseQuantity,
                            onTap: maxReached
                                ? null
                                : () => store.incrementCartItem(product),
                          ),
                        ],
                      );
                      final subtotal = Column(
                        crossAxisAlignment: compact
                            ? CrossAxisAlignment.start
                            : CrossAxisAlignment.end,
                        children: [
                          Text(
                            context.l10n.shopSubtotal,
                            style: TextStyle(
                              fontSize: 10,
                              color: gearix.textSecondary,
                            ),
                          ),
                          AnimatedSwitcher(
                            duration: _motionDuration(context, 180),
                            child: Text(
                              formatEgp(line.subtotal, context: context),
                              key: ValueKey(line.subtotal),
                              style: TextStyle(
                                color: gearix.accent,
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                          ),
                        ],
                      );
                      if (compact) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            stepper,
                            const SizedBox(height: 8),
                            subtotal,
                          ],
                        );
                      }
                      return Row(children: [stepper, const Spacer(), subtotal]);
                    },
                  ),
                  if (maxReached)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        context.l10n.shopStockLimit(product.stockCount),
                        style: TextStyle(
                          color: gearix.error,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QtyButton extends StatelessWidget {
  const _QtyButton({
    required this.icon,
    required this.onTap,
    required this.semanticLabel,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: semanticLabel,
      child: Material(
        color: onTap == null
            ? gearix.subtleFill
            : gearix.accent.withValues(alpha: .12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(
              icon,
              size: 16,
              color: onTap == null ? gearix.textSecondary : gearix.accent,
            ),
          ),
        ),
      ),
    );
  }
}

class _CartSummaryPanel extends StatelessWidget {
  const _CartSummaryPanel({
    required this.store,
    required this.promoController,
    required this.isApplyingPromo,
    required this.onApplyPromo,
    this.elevated = false,
  });

  final AppStore store;
  final TextEditingController promoController;
  final bool isApplyingPromo;
  final VoidCallback onApplyPromo;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: ShapeDecoration(
        gradient: gearix.cardGradient,
        shape: GearixCutBorder(
          radius: 14,
          cut: 18,
          side: BorderSide(color: gearix.border),
        ),
        shadows: elevated
            ? [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: context.isDark ? .25 : .08,
                  ),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ]
            : null,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: gearix.accent.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.receipt_long_outlined,
                  color: gearix.accent,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.shopOrderSummary,
                      style: TextStyle(
                        color: gearix.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      context.l10n.shopReadyCheckout(store.cartItemCount),
                      style: TextStyle(
                        color: gearix.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Promo code input
          if (store.appliedPromoCode == null)
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 42,
                    child: TextField(
                      controller: promoController,
                      textDirection: TextDirection.ltr,
                      textCapitalization: TextCapitalization.characters,
                      decoration: InputDecoration(
                        hintText: context.l10n.shopPromoHint,
                        hintStyle: const TextStyle(fontSize: 12),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        prefixIcon: const Icon(
                          Icons.discount_outlined,
                          size: 18,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: gearix.border),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 42,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: gearix.primary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: isApplyingPromo ? null : onApplyPromo,
                    child: AnimatedSwitcher(
                      duration: _motionDuration(context, 160),
                      child: isApplyingPromo
                          ? const SizedBox(
                              key: ValueKey('loading-promo'),
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              context.l10n.shopApply,
                              key: ValueKey('apply-promo'),
                            ),
                    ),
                  ),
                ),
              ],
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: ShapeDecoration(
                color: gearix.success.withValues(alpha: .12),
                shape: const GearixCutBorder(radius: 10, cut: 10),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.check_circle_rounded,
                    color: gearix.success,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.l10n.shopPromoCode(store.appliedPromoCode ?? ''),
                      style: TextStyle(
                        color: gearix.success,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: store.removePromoCode,
                    child: Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: gearix.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          _PriceSummaryRow(
            label: context.l10n.shopSubtotalItems(store.cartItemCount),
            value: store.cartSubtotal,
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  context.l10n.shopDeliveryFee,
                  style: TextStyle(color: gearix.textSecondary, fontSize: 13),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  context.l10n.shopFree,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    color: gearix.success,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
          if (store.promoDiscountAmount > 0) ...[
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    context.l10n.shopPromoDiscount,
                    style: TextStyle(
                      color: gearix.success,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    '-${formatEgp(store.promoDiscountAmount, context: context)}',
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      color: gearix.success,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Divider(height: 1),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  context.l10n.shopTotalEgp,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: gearix.primary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: AnimatedSwitcher(
                  duration: _motionDuration(context, 180),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerEnd,
                    child: Text(
                      formatEgp(store.finalTotal, context: context),
                      key: ValueKey(store.finalTotal),
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: gearix.accent,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          GradientButton(
            label: context.l10n.shopProceedCheckout,
            icon: Icons.arrow_forward_rounded,
            onPressed: () => Navigator.pushNamed(context, AppRoutes.checkout),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.lock_outline_rounded, size: 14, color: gearix.success),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  context.l10n.shopSecureCheckout,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: gearix.textSecondary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PriceSummaryRow extends StatelessWidget {
  const _PriceSummaryRow({required this.label, required this.value});

  final String label;
  final double value;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: gearix.textSecondary, fontSize: 13),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            formatEgp(value, context: context),
            textAlign: TextAlign.end,
            style: TextStyle(
              color: gearix.primary,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ),
      ],
    );
  }
}
