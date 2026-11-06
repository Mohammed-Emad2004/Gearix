import '../../core/network/api_exception.dart';

class RecommendationDto {
  const RecommendationDto({
    required this.productId,
    required this.name,
    required this.price,
    required this.stockQuantity,
    required this.similarityScore,
    required this.reason,
    this.compatibilityStatus,
    this.warnings,
    this.evidenceFeatures,
  });

  final int productId;
  final String name;
  final double price;
  final int stockQuantity;
  final double similarityScore;
  final String reason;
  final String? compatibilityStatus;
  final List<String>? warnings;
  final Map<String, Object?>? evidenceFeatures;

  factory RecommendationDto.fromJson(Object? value) {
    if (value is! Map<String, Object?>) {
      throw const ApiContractException(
        'A recommendation item must be an object.',
      );
    }
    final id = value['productId'];
    final name = value['name'];
    final price = value['price'];
    final stock = value['stockQuantity'];
    final score = value['similarityScore'];
    final reason = value['reason'];
    if (id is! int ||
        id <= 0 ||
        name is! String ||
        name.trim().isEmpty ||
        price is! num ||
        !price.isFinite ||
        price < 0 ||
        stock is! int ||
        stock < 0 ||
        score is! num ||
        !score.isFinite ||
        score < 0 ||
        score > 1 ||
        reason is! String ||
        reason.trim().isEmpty) {
      throw const ApiContractException(
        'A recommendation item has invalid required fields.',
      );
    }
    final compatibility = value['compatibilityStatus'];
    final rawWarnings = value['warnings'];
    final rawEvidence = value['evidenceFeatures'];
    if (compatibility != null && compatibility is! String) {
      throw const ApiContractException(
        'Recommendation compatibilityStatus must be a string or null.',
      );
    }
    if (rawWarnings != null &&
        (rawWarnings is! List<Object?> ||
            rawWarnings.any((item) => item is! String))) {
      throw const ApiContractException(
        'Recommendation warnings must be a string array or null.',
      );
    }
    if (rawEvidence != null && rawEvidence is! Map<String, Object?>) {
      throw const ApiContractException(
        'Recommendation evidenceFeatures must be an object or null.',
      );
    }
    return RecommendationDto(
      productId: id,
      name: name.trim(),
      price: price.toDouble(),
      stockQuantity: stock,
      similarityScore: score.toDouble(),
      reason: reason.trim(),
      compatibilityStatus: compatibility as String?,
      warnings: rawWarnings == null
          ? null
          : List<String>.unmodifiable(
              (rawWarnings as List<Object?>).cast<String>(),
            ),
      evidenceFeatures: rawEvidence == null
          ? null
          : Map<String, Object?>.unmodifiable(
              rawEvidence as Map<String, Object?>,
            ),
    );
  }
}

class RecommendationResponseDto {
  const RecommendationResponseDto({
    required this.productId,
    this.track,
    required this.recommendations,
  });

  final int productId;
  final String? track;
  final List<RecommendationDto> recommendations;

  factory RecommendationResponseDto.fromJson(Object? value) {
    if (value is! Map<String, Object?>) {
      throw const ApiContractException(
        'The recommendations endpoint must return an object.',
      );
    }
    final id = value['productId'];
    final track = value['track'];
    final items = value['recommendations'];
    if (id is! int ||
        id <= 0 ||
        (track != null && track is! String) ||
        items is! List<Object?>) {
      throw const ApiContractException(
        'The recommendations response has invalid required fields.',
      );
    }
    return RecommendationResponseDto(
      productId: id,
      track: track as String?,
      recommendations: List<RecommendationDto>.unmodifiable(
        items.map(RecommendationDto.fromJson),
      ),
    );
  }
}
