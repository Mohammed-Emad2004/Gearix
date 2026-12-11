import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';
import '../../models/product_recommendation.dart';
import '../../state/app_store.dart';
import '../../theme/app_theme.dart';
import '../../theme/gearix_shapes.dart';
import 'catalog_formatters.dart';
import 'product_artwork.dart';

class RecommendationSection extends StatelessWidget {
  const RecommendationSection({
    required this.store,
    required this.productId,
    required this.track,
    required this.onOpen,
    super.key,
  });

  final AppStore store;
  final int productId;
  final RecommendationTrack track;
  final ValueChanged<ProductRecommendation> onOpen;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final state = store.recommendationsFor(productId, track);
        final isReplacement = track == RecommendationTrack.directReplacements;
        final title = isReplacement
            ? context.l10n.recommendationsDirectTitle
            : context.l10n.recommendationsPurchaseTitle;
        final description = isReplacement
            ? context.l10n.recommendationsDirectDescription
            : context.l10n.recommendationsPurchaseDescription;
        if (!state.isLoading && !state.hasLoaded && state.error == null) {
          return const SizedBox.shrink();
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                color: context.gearix.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              description,
              style: TextStyle(
                color: context.gearix.textSecondary,
                fontSize: 12,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 12),
            if (state.isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 22),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (state.error != null)
              _RecommendationMessage(
                message: context.l10n.recommendationsError,
                actionLabel: context.l10n.recommendationsRetry,
                onPressed: () => store.retryRecommendations(productId, track),
              )
            else if (state.items.isEmpty)
              _RecommendationMessage(message: context.l10n.recommendationsEmpty)
            else
              SizedBox(
                height: 270,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: state.items.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (context, index) => _RecommendationCard(
                    recommendation: state.items[index],
                    track: track,
                    onTap: () => onOpen(state.items[index]),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _RecommendationMessage extends StatelessWidget {
  const _RecommendationMessage({
    required this.message,
    this.actionLabel,
    this.onPressed,
  });

  final String message;
  final String? actionLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Row(
      children: [
        Expanded(
          child: Text(
            message,
            style: TextStyle(color: context.gearix.textSecondary),
          ),
        ),
        if (actionLabel != null)
          TextButton(onPressed: onPressed, child: Text(actionLabel!)),
      ],
    ),
  );
}

class _RecommendationCard extends StatelessWidget {
  const _RecommendationCard({
    required this.recommendation,
    required this.track,
    required this.onTap,
  });

  final ProductRecommendation recommendation;
  final RecommendationTrack track;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final item = recommendation.data;
    final gearix = context.gearix;
    final directReplacement = track == RecommendationTrack.directReplacements;
    return SizedBox(
      width: 205,
      child: Material(
        color: gearix.card,
        shape: GearixCutBorder(
          radius: 12,
          cut: 14,
          side: BorderSide(color: gearix.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 68,
                  child: Stack(
                    children: [
                      Center(
                        child: ProductArtwork(product: recommendation.product),
                      ),
                      PositionedDirectional(
                        top: -8,
                        end: -8,
                        child: IconButton(
                          tooltip: context.l10n.recommendationsMoreDetails,
                          visualDensity: VisualDensity.compact,
                          iconSize: 18,
                          onPressed: () => _showRecommendationDetails(
                            context,
                            recommendation,
                            track,
                          ),
                          icon: Icon(
                            Icons.info_outline_rounded,
                            color: gearix.accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  item.name,
                  textDirection: TextDirection.ltr,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: gearix.textPrimary,
                    fontSize: 13,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  formatEgp(item.price, context: context),
                  style: TextStyle(
                    color: gearix.accent,
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  item.stockQuantity > 0
                      ? context.l10n.catInStock(item.stockQuantity)
                      : context.l10n.catOutOfStock,
                  style: TextStyle(
                    color: item.stockQuantity > 0
                        ? gearix.success
                        : gearix.error,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 4),
                Expanded(
                  child: Text(
                    item.reason,
                    textDirection: TextDirection.ltr,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: gearix.textSecondary,
                      fontSize: 11,
                      height: 1.25,
                    ),
                  ),
                ),
                if (directReplacement && item.compatibilityStatus != null)
                  _CompatibilityBadge(status: item.compatibilityStatus!),
                if (directReplacement && (item.warnings?.isNotEmpty ?? false))
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Row(
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          size: 13,
                          color: gearix.warning,
                        ),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text(
                            context.l10n.recommendationsWarningsAvailable,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: gearix.warning,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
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

class _CompatibilityBadge extends StatelessWidget {
  const _CompatibilityBadge({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    final config = switch (status) {
      'CONFIRMED_COMPATIBLE' => (
        context.l10n.recommendationsCompatibilityConfirmed,
        gearix.success,
        Icons.verified_outlined,
      ),
      'CONDITIONAL_COMPATIBLE' => (
        context.l10n.recommendationsCompatibilityConditional,
        gearix.warning,
        Icons.warning_amber_rounded,
      ),
      'INCOMPATIBLE' => (
        context.l10n.recommendationsCompatibilityIncompatible,
        gearix.error,
        Icons.block_outlined,
      ),
      _ => (
        context.l10n.recommendationsCompatibilityUnknown,
        gearix.textSecondary,
        Icons.help_outline_rounded,
      ),
    };
    return Container(
      constraints: const BoxConstraints(minHeight: 22),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: config.$2.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(config.$3, size: 12, color: config.$2),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              config.$1,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: config.$2,
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

void _showRecommendationDetails(
  BuildContext context,
  ProductRecommendation recommendation,
  RecommendationTrack track,
) {
  final item = recommendation.data;
  showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) {
      final gearix = sheetContext.gearix;
      final showCompatibility =
          track == RecommendationTrack.directReplacements &&
          item.compatibilityStatus != null;
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          8,
          20,
          20 + MediaQuery.viewInsetsOf(sheetContext).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              sheetContext.l10n.recommendationsMoreDetails,
              style: TextStyle(
                color: gearix.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              item.name,
              textDirection: TextDirection.ltr,
              style: TextStyle(
                color: gearix.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            _DetailLabel(label: sheetContext.l10n.recommendationsReason),
            const SizedBox(height: 5),
            Text(
              item.reason,
              textDirection: TextDirection.ltr,
              style: TextStyle(color: gearix.textSecondary, height: 1.45),
            ),
            if (showCompatibility) ...[
              const SizedBox(height: 16),
              _DetailLabel(
                label: sheetContext.l10n.recommendationsCompatibility,
              ),
              const SizedBox(height: 6),
              _CompatibilityBadge(status: item.compatibilityStatus!),
            ],
            if (item.warnings?.isNotEmpty ?? false) ...[
              const SizedBox(height: 16),
              _DetailLabel(label: sheetContext.l10n.recommendationsWarnings),
              const SizedBox(height: 5),
              for (final warning in item.warnings!)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        size: 16,
                        color: gearix.warning,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          warning,
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            color: gearix.textSecondary,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      );
    },
  );
}

class _DetailLabel extends StatelessWidget {
  const _DetailLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: TextStyle(
      color: context.gearix.textPrimary,
      fontSize: 14,
      fontWeight: FontWeight.w700,
    ),
  );
}
