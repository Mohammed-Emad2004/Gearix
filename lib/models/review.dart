class Review {
  Review({
    required this.id,
    required this.productId,
    required this.authorName,
    required this.rating,
    required this.date,
    required this.title,
    required this.comment,
    this.isVerifiedPurchase = true,
    this.helpfulCount = 0,
    this.hardwareSpec,
    this.userVotedHelpful = false,
  });

  final String id;
  final String productId;
  final String authorName;
  final double rating;
  final String date;
  final String title;
  final String comment;
  final bool isVerifiedPurchase;
  int helpfulCount;
  final String? hardwareSpec;
  bool userVotedHelpful;

  Review copyWith({
    String? id,
    String? productId,
    String? authorName,
    double? rating,
    String? date,
    String? title,
    String? comment,
    bool? isVerifiedPurchase,
    int? helpfulCount,
    String? hardwareSpec,
    bool? userVotedHelpful,
  }) {
    return Review(
      id: id ?? this.id,
      productId: productId ?? this.productId,
      authorName: authorName ?? this.authorName,
      rating: rating ?? this.rating,
      date: date ?? this.date,
      title: title ?? this.title,
      comment: comment ?? this.comment,
      isVerifiedPurchase: isVerifiedPurchase ?? this.isVerifiedPurchase,
      helpfulCount: helpfulCount ?? this.helpfulCount,
      hardwareSpec: hardwareSpec ?? this.hardwareSpec,
      userVotedHelpful: userVotedHelpful ?? this.userVotedHelpful,
    );
  }
}
