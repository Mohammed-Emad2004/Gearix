import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';

import '../../theme/app_theme.dart';
import 'catalog_formatters.dart';

class RatingStars extends StatelessWidget {
  const RatingStars({
    required this.rating,
    super.key,
    this.size = 14,
    this.showValue = false,
    this.reviewCount,
  });

  final double rating;
  final double size;
  final bool showValue;
  final int? reviewCount;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;

    return Semantics(
      label: context.l10n.catRatingSemantics(formatRating(context, rating)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ...List.generate(5, (index) {
            final value = rating - index;
            return Icon(
              value >= .75
                  ? Icons.star_rounded
                  : value >= .25
                  ? Icons.star_half_rounded
                  : Icons.star_border_rounded,
              size: size,
              color: gearix.accent,
            );
          }),
          if (showValue) ...[
            const SizedBox(width: 5),
            Text(
              reviewCount == null
                  ? formatRating(context, rating)
                  : '${formatRating(context, rating)} (${localizedNumber(context, reviewCount!)})',
              style: TextStyle(
                color: gearix.textSecondary,
                fontSize: size - 2,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
