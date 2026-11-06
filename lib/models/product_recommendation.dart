import '../data/dto/recommendation_dto.dart';
import 'product.dart';

enum RecommendationTrack { directReplacements, purchaseAlternatives }

extension RecommendationTrackContract on RecommendationTrack {
  String get endpointSegment => switch (this) {
    RecommendationTrack.directReplacements => 'replacements',
    RecommendationTrack.purchaseAlternatives => 'alternatives',
  };

  String get responseTrack => switch (this) {
    RecommendationTrack.directReplacements => 'direct_replacement',
    RecommendationTrack.purchaseAlternatives => 'purchase_alternative',
  };
}

class ProductRecommendation {
  const ProductRecommendation({required this.data, required this.product});

  final RecommendationDto data;
  final Product product;
}

class RecommendationState {
  const RecommendationState({
    this.isLoading = false,
    this.hasLoaded = false,
    this.items = const [],
    this.error,
  });

  final bool isLoading;
  final bool hasLoaded;
  final List<ProductRecommendation> items;
  final String? error;
}
