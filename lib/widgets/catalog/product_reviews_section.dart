import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';

import '../../models/product.dart';
import '../../models/review.dart';
import '../../state/app_store.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';
import '../../theme/gearix_shapes.dart';
import 'rating_stars.dart';
import 'catalog_formatters.dart';

class ProductReviewsSection extends StatefulWidget {
  const ProductReviewsSection({
    super.key,
    required this.product,
    required this.store,
    this.showRatingsWhenEmpty = true,
  });

  final Product product;
  final AppStore store;
  final bool showRatingsWhenEmpty;

  @override
  State<ProductReviewsSection> createState() => _ProductReviewsSectionState();
}

enum _ReviewSort { highest, newest, lowest }

class _ProductReviewsSectionState extends State<ProductReviewsSection> {
  int _selectedFilterStar = 0; // 0: All, 1..5 for specific stars
  _ReviewSort _sortOption = _ReviewSort.highest;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final allReviews = widget.store.getReviewsForProduct(widget.product.id);
        final avgRating = widget.store.getAverageRatingFor(widget.product);
        final reviewCount = widget.store.getReviewCountFor(widget.product);
        final showRatingSummary =
            widget.showRatingsWhenEmpty || reviewCount > 0;
        final distribution = widget.store.getRatingDistributionFor(
          widget.product,
        );

        // Filter
        var filtered = allReviews.where((r) {
          if (_selectedFilterStar == 0) return true;
          return r.rating.round() == _selectedFilterStar;
        }).toList();

        // Sort
        if (_sortOption == _ReviewSort.highest) {
          filtered.sort((a, b) => b.rating.compareTo(a.rating));
        } else if (_sortOption == _ReviewSort.lowest) {
          filtered.sort((a, b) => a.rating.compareTo(b.rating));
        } else {
          // Newest
          filtered.sort((a, b) => b.id.compareTo(a.id));
        }
        final reduceMotion =
            MediaQuery.maybeOf(context)?.disableAnimations ?? false;

        final Widget reviewList = filtered.isEmpty
            ? Container(
                key: ValueKey('empty-$_selectedFilterStar'),
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 26),
                alignment: Alignment.center,
                decoration: ShapeDecoration(
                  color: gearix.subtleFill,
                  shape: GearixCutBorder(
                    radius: 12,
                    cut: 14,
                    side: BorderSide(color: gearix.border, width: 1),
                  ),
                ),
                child: Text(
                  (_selectedFilterStar == 0
                      ? context.l10n.catNoReviews
                      : context.l10n.catNoStarReviews(_selectedFilterStar)),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: gearix.textSecondary, fontSize: 13),
                ),
              )
            : Column(
                key: ValueKey('$_selectedFilterStar-$_sortOption'),
                children: [
                  for (final review in filtered) ...[
                    _ReviewCard(
                      review: review,
                      onToggleHelpful: () =>
                          widget.store.toggleHelpfulVote(review.id),
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
              );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              children: [
                Text(
                  context.l10n.catCustomerReviews,
                  style: TextStyle(
                    color: context.gearix.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _openWriteReviewSheet(context),
                  icon: const Icon(Icons.rate_review_outlined, size: 18),
                  label: Text(
                    context.l10n.catWriteReview,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            Text(
              context.l10n.detailsLocalReviewsNotice,
              style: TextStyle(
                color: gearix.textSecondary,
                fontSize: 12,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),

            if (showRatingSummary) ...[
              // Rating Summary Box
              Container(
                padding: const EdgeInsets.all(16),
                decoration: ShapeDecoration(
                  color: gearix.subtleFill,
                  shape: GearixCutBorder(
                    radius: 12,
                    cut: 14,
                    side: BorderSide(color: gearix.border, width: 1),
                  ),
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth < 330;
                    final score = Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Text(
                          formatRating(context, avgRating),
                          style: TextStyle(
                            fontSize: 38,
                            fontWeight: FontWeight.w900,
                            color: gearix.textPrimary,
                            height: 1,
                          ),
                        ),
                        const SizedBox(height: 6),
                        RatingStars(rating: avgRating, size: 14),
                        const SizedBox(height: 6),
                        Text(
                          context.l10n.catVerifiedReviews(reviewCount),
                          style: TextStyle(
                            fontSize: 11,
                            color: gearix.textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    );
                    final bars = Column(
                      children: [5, 4, 3, 2, 1].map((star) {
                        final count = distribution[star] ?? 0;
                        final total = reviewCount > 0 ? reviewCount : 1;
                        final ratio = (count / total).clamp(0.0, 1.0);
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            children: [
                              Text(
                                '${localizedNumber(context, star)}★',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: gearix.textPrimary,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: ratio,
                                    backgroundColor: gearix.border,
                                    valueColor: AlwaysStoppedAnimation(
                                      gearix.accent,
                                    ),
                                    minHeight: 6,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 22,
                                child: Text(
                                  localizedNumber(context, count),
                                  textAlign: TextAlign.end,
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: gearix.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    );
                    if (compact) {
                      return Column(
                        children: [
                          score,
                          const SizedBox(height: 14),
                          Divider(height: 1, color: gearix.border),
                          const SizedBox(height: 12),
                          bars,
                        ],
                      );
                    }
                    return Row(
                      children: [
                        score,
                        const SizedBox(width: 20),
                        Container(width: 1, height: 90, color: gearix.border),
                        const SizedBox(width: 16),
                        Expanded(child: bars),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),

              // Filter Chips & Sort Dropdown
              Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _FilterChip(
                            label: context.l10n.catAllReviews(reviewCount),
                            isSelected: _selectedFilterStar == 0,
                            onSelected: () =>
                                setState(() => _selectedFilterStar = 0),
                          ),
                          for (int star = 5; star >= 1; star--) ...[
                            const SizedBox(width: 6),
                            _FilterChip(
                              label:
                                  '${localizedNumber(context, star)} ★ (${localizedNumber(context, distribution[star] ?? 0)})',
                              isSelected: _selectedFilterStar == star,
                              onSelected: () =>
                                  setState(() => _selectedFilterStar = star),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  DropdownButton<_ReviewSort>(
                    value: _sortOption,
                    underline: const SizedBox.shrink(),
                    icon: Icon(
                      Icons.sort_rounded,
                      size: 18,
                      color: gearix.accent,
                    ),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: gearix.textPrimary,
                    ),
                    items: [
                      DropdownMenuItem(
                        value: _ReviewSort.highest,
                        child: Text(context.l10n.catTopRated),
                      ),
                      DropdownMenuItem(
                        value: _ReviewSort.newest,
                        child: Text(context.l10n.catNewest),
                      ),
                      DropdownMenuItem(
                        value: _ReviewSort.lowest,
                        child: Text(context.l10n.catLowest),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) setState(() => _sortOption = val);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 14),
            ],

            AnimatedSwitcher(
              duration: reduceMotion ? Duration.zero : GearixMotion.standard,
              switchInCurve: GearixMotion.entrance,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, .025),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: reviewList,
            ),
          ],
        );
      },
    );
  }

  void _openWriteReviewSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 720,
            maxHeight: MediaQuery.sizeOf(sheetCtx).height * .92,
          ),
          child: Material(
            color: sheetCtx.gearix.surface,
            shape: const GearixCutBorder(radius: 18, cut: 20),
            clipBehavior: Clip.antiAlias,
            child: _WriteReviewSheet(
              product: widget.product,
              onSubmit: (newReview) {
                widget.store.addReview(newReview);
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      content: Text(context.l10n.catReviewPublished),
                      backgroundColor: context.gearix.success,
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.isSelected,
    required this.onSelected,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      selectedColor: gearix.accent,
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: isSelected ? Colors.white : gearix.textPrimary,
      ),
      shape: GearixCutBorder(
        radius: 10,
        cut: 10,
        side: BorderSide(color: isSelected ? gearix.accent : gearix.border),
      ),
      onSelected: (_) => onSelected(),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.review, required this.onToggleHelpful});

  final Review review;
  final VoidCallback onToggleHelpful;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: ShapeDecoration(
        color: gearix.card,
        shape: GearixCutBorder(
          radius: 12,
          cut: 14,
          side: BorderSide(color: gearix.border, width: 1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: gearix.accent.withValues(alpha: 0.12),
                child: review.authorName.isEmpty
                    ? Icon(Icons.person_outline, size: 18, color: gearix.accent)
                    : Text(
                        review.authorName[0].toUpperCase(),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: gearix.accent,
                          fontSize: 13,
                        ),
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          review.authorName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            color: gearix.textPrimary,
                          ),
                        ),
                        if (review.isVerifiedPurchase) ...[
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: gearix.success.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Icon(
                                  Icons.verified_rounded,
                                  size: 11,
                                  color: gearix.success,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  context.l10n.catVerifiedBuyer,
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                    color: gearix.success,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                    Text(
                      formatReviewDate(context, review.date),
                      style: TextStyle(
                        fontSize: 11,
                        color: gearix.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              RatingStars(rating: review.rating, size: 14),
            ],
          ),
          if (review.hardwareSpec != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: gearix.subtleFill,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                context.l10n.catPurchasedSpec(review.hardwareSpec!),
                style: TextStyle(
                  fontSize: 10,
                  color: gearix.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            review.title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: gearix.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            review.comment,
            style: TextStyle(
              fontSize: 13,
              color: gearix.textSecondary,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Spacer(),
              InkWell(
                onTap: onToggleHelpful,
                customBorder: const GearixCutBorder(radius: 12, cut: 14),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 40),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  child: Row(
                    children: [
                      AnimatedSwitcher(
                        duration:
                            MediaQuery.maybeOf(context)?.disableAnimations ??
                                false
                            ? Duration.zero
                            : GearixMotion.quick,
                        transitionBuilder: (child, animation) =>
                            ScaleTransition(scale: animation, child: child),
                        child: Icon(
                          review.userVotedHelpful
                              ? Icons.thumb_up_rounded
                              : Icons.thumb_up_alt_outlined,
                          key: ValueKey(review.userVotedHelpful),
                          size: 15,
                          color: review.userVotedHelpful
                              ? gearix.accent
                              : gearix.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        context.l10n.catHelpful(review.helpfulCount),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: review.userVotedHelpful
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: review.userVotedHelpful
                              ? gearix.accent
                              : gearix.textSecondary,
                        ),
                      ),
                    ],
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

class _WriteReviewSheet extends StatefulWidget {
  const _WriteReviewSheet({required this.product, required this.onSubmit});

  final Product product;
  final ValueChanged<Review> onSubmit;

  @override
  State<_WriteReviewSheet> createState() => _WriteReviewSheetState();
}

class _WriteReviewSheetState extends State<_WriteReviewSheet> {
  final _formKey = GlobalKey<FormState>();
  double _rating = 5.0;
  final _nameController = TextEditingController();
  final _titleController = TextEditingController();
  final _commentController = TextEditingController();
  bool _initializedName = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initializedName) {
      _nameController.text = context.l10n.catDefaultCustomer;
      _initializedName = true;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _titleController.dispose();
    _commentController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final newReview = Review(
      id: 'rev-${DateTime.now().millisecondsSinceEpoch}',
      productId: widget.product.id,
      authorName: _nameController.text.trim(),
      rating: _rating,
      date: DateTime.now().toIso8601String(),
      title: _titleController.text.trim(),
      comment: _commentController.text.trim(),
      isVerifiedPurchase: false,
      helpfulCount: 0,
    );

    widget.onSubmit(newReview);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, bottomInset + 24),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: gearix.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                context.l10n.catWriteAReview,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: gearix.textPrimary,
                ),
              ),
              Text(
                widget.product.name,
                textDirection: TextDirection.ltr,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: gearix.textSecondary),
              ),
              const SizedBox(height: 16),

              // Interactive Star Rating Selector
              Text(
                context.l10n.catOverallRating,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                runSpacing: 8,
                children: [
                  for (int star = 1; star <= 5; star++)
                    GestureDetector(
                      onTap: () => setState(() => _rating = star.toDouble()),
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: Icon(
                          star <= _rating
                              ? Icons.star_rounded
                              : Icons.star_border_rounded,
                          color: const Color(0xFFF59E0B),
                          size: 32,
                        ),
                      ),
                    ),
                  const SizedBox(width: 8),
                  Text(
                    context.l10n.catStarsOfFive(_rating.toInt()),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: gearix.textPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              TextFormField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: context.l10n.catYourName,
                  prefixIcon: Icon(Icons.person_outline),
                ),
                validator: (val) => (val == null || val.trim().isEmpty)
                    ? context.l10n.catNameRequired
                    : null,
              ),
              const SizedBox(height: 12),

              TextFormField(
                controller: _titleController,
                decoration: InputDecoration(
                  labelText: context.l10n.catReviewHeadline,
                  hintText: context.l10n.catHeadlineHint,
                  prefixIcon: Icon(Icons.title_rounded),
                ),
                validator: (val) => (val == null || val.trim().isEmpty)
                    ? context.l10n.catHeadlineRequired
                    : null,
              ),
              const SizedBox(height: 12),

              TextFormField(
                controller: _commentController,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: context.l10n.catDetailedExperience,
                  hintText: context.l10n.catExperienceHint,
                  alignLabelWithHint: true,
                ),
                validator: (val) => (val == null || val.trim().isEmpty)
                    ? context.l10n.catCommentRequired
                    : null,
              ),
              const SizedBox(height: 20),

              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: gearix.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  onPressed: _submit,
                  child: Text(
                    context.l10n.catPublishReview,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
