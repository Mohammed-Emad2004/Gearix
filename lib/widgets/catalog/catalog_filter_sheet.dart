import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';

import '../../models/product.dart';
import '../../state/app_store.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';
import '../../theme/gearix_shapes.dart';
import 'catalog_formatters.dart';

Future<void> showCatalogFilterSheet(
  BuildContext context, {
  required AppStore store,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    sheetAnimationStyle: AnimationStyle(
      duration: GearixMotion.adaptive(context, GearixMotion.standard),
      reverseDuration: GearixMotion.adaptive(context, GearixMotion.quick),
    ),
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      final size = MediaQuery.sizeOf(sheetContext);
      return Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 720,
            maxHeight: size.height * .92,
          ),
          child: CatalogFilterSheet(store: store),
        ),
      );
    },
  );
}

class CatalogFilterSheet extends StatelessWidget {
  const CatalogFilterSheet({required this.store, super.key});

  final AppStore store;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    final isDark = context.isDark;

    return Material(
      color: gearix.surface,
      shape: const GearixCutBorder(radius: 16, cut: 16),
      clipBehavior: Clip.antiAlias,
      child: AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          final range = store.priceRange;
          final maxPrice = store.catalogMaxPrice;
          final minPrice = store.catalogMinPrice;
          final resultCount = store.filteredProducts.length;
          final reduceMotion =
              MediaQuery.maybeOf(context)?.disableAnimations ?? false;
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              20,
              12,
              20,
              18 + MediaQuery.viewPaddingOf(context).bottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(
                      color: gearix.border,
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: ShapeDecoration(
                        color: gearix.accent.withValues(alpha: .12),
                        shape: const GearixCutBorder(radius: 9, cut: 10),
                      ),
                      child: Icon(
                        Icons.tune_rounded,
                        color: gearix.accent,
                        size: 21,
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.l10n.catFilterHardware,
                            style: TextStyle(
                              color: gearix.textPrimary,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            context.l10n.catMatching(resultCount),
                            style: TextStyle(
                              color: gearix.textSecondary,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: store.hasActiveFilters
                          ? store.resetFilters
                          : null,
                      style: TextButton.styleFrom(
                        foregroundColor: gearix.primary,
                      ),
                      child: Text(context.l10n.catReset),
                    ),
                    const CloseButton(),
                  ],
                ),
                const SizedBox(height: 18),
                _FilterLabel(
                  context.l10n.catCategory,
                  color: gearix.textPrimary,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _CategoryChip(
                      label: context.l10n.catAll,
                      selected: store.selectedCategory == null,
                      onSelected: () => store.selectCategory(null),
                    ),
                    ...catalogCategories.map(
                      (category) => _CategoryChip(
                        label: productCategoryLabel(context, category),
                        selected: store.selectedCategory == category,
                        onSelected: () => store.selectCategory(category),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                _FilterLabel(context.l10n.catSortBy, color: gearix.textPrimary),
                const SizedBox(height: 8),
                DropdownButtonFormField<ProductSort>(
                  key: ValueKey(store.selectedSort),
                  initialValue: store.selectedSort,
                  dropdownColor: gearix.card,
                  style: TextStyle(
                    color: gearix.textPrimary,
                    fontWeight: FontWeight.w500,
                  ),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: gearix.card,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: gearix.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: gearix.border),
                    ),
                  ),
                  items: ProductSort.values
                      .where(
                        (sort) =>
                            !store.isRemoteCatalog ||
                            sort != ProductSort.rating,
                      )
                      .map(
                        (sort) => DropdownMenuItem(
                          value: sort,
                          child: Text(
                            store.isRemoteCatalog &&
                                    sort == ProductSort.featured
                                ? context.l10n.catCatalogOrder
                                : productSortLabel(context, sort),
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) store.setSort(value);
                  },
                ),
                const SizedBox(height: 22),
                Row(
                  children: [
                    Expanded(
                      child: _FilterLabel(
                        context.l10n.catPriceRange,
                        color: gearix.textPrimary,
                      ),
                    ),
                    Text(
                      context.l10n.catPriceRangeValue(
                        formatEgp(range.start, context: context),
                        formatEgp(range.end, context: context),
                      ),
                      style: TextStyle(
                        color: isDark ? gearix.accent : gearix.primary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                RangeSlider(
                  values: range,
                  min: minPrice,
                  max: maxPrice <= minPrice ? minPrice + 1 : maxPrice,
                  divisions: 20,
                  activeColor: gearix.primary,
                  inactiveColor: gearix.border,
                  labels: RangeLabels(
                    formatEgp(range.start, context: context),
                    formatEgp(range.end, context: context),
                  ),
                  onChanged: store.setPriceRange,
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    context.l10n.catInStockOnly,
                    style: TextStyle(
                      color: gearix.textPrimary,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  value: store.onlyInStock,
                  activeTrackColor: gearix.primary.withValues(alpha: 0.4),
                  activeThumbColor: gearix.accent,
                  onChanged: store.setOnlyInStock,
                ),
                const SizedBox(height: 16),
                Container(
                  height: 48,
                  decoration: ShapeDecoration(
                    gradient: gearix.buttonGradient,
                    shape: const GearixCutBorder(radius: 12, cut: 14),
                    shadows: [
                      BoxShadow(
                        color: gearix.primary.withValues(alpha: 0.35),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      customBorder: const GearixCutBorder(radius: 12, cut: 14),
                      onTap: () => Navigator.pop(context),
                      child: Center(
                        child: AnimatedSwitcher(
                          duration: reduceMotion
                              ? Duration.zero
                              : GearixMotion.quick,
                          transitionBuilder: (child, animation) =>
                              FadeTransition(
                                opacity: animation,
                                child: ScaleTransition(
                                  scale: animation,
                                  child: child,
                                ),
                              ),
                          child: Row(
                            key: ValueKey(resultCount),
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                context.l10n.catShowProducts(resultCount),
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.7,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Icon(
                                Icons.arrow_forward_rounded,
                                color: Colors.white,
                                size: 18,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _FilterLabel extends StatelessWidget {
  const _FilterLabel(this.label, {required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: TextStyle(
        color: color,
        fontSize: 14.5,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
      showCheckmark: false,
      labelStyle: TextStyle(
        color: selected ? Colors.white : gearix.textPrimary,
        fontSize: 12.5,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
      selectedColor: gearix.primary,
      backgroundColor: gearix.subtleFill,
      side: BorderSide(color: selected ? gearix.primary : gearix.border),
      shape: const GearixCutBorder(radius: 10, cut: 10),
    );
  }
}
