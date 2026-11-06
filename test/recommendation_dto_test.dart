import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/core/network/api_exception.dart';
import 'package:hardware_app/data/dto/recommendation_dto.dart';

void main() {
  test('parses all actual recommendation response fields', () {
    final result = RecommendationResponseDto.fromJson({
      'productId': 1,
      'track': 'direct_replacement',
      'recommendations': [
        {
          'productId': 2,
          'name': 'Processor 2',
          'price': 12.5,
          'stockQuantity': 3,
          'similarityScore': 0.68,
          'reason': 'Matching socket.',
          'compatibilityStatus': 'CONFIRMED_COMPATIBLE',
          'warnings': [],
          'evidenceFeatures': {'socket': 'AM4'},
        },
      ],
    });
    expect(result.productId, 1);
    expect(result.recommendations.single.productId, 2);
    expect(result.recommendations.single.similarityScore, 0.68);
    expect(result.recommendations.single.evidenceFeatures?['socket'], 'AM4');
  });

  test('accepts nullable optional fields and empty result arrays', () {
    final result = RecommendationResponseDto.fromJson({
      'productId': 1,
      'track': 'purchase_alternative',
      'recommendations': [
        {
          'productId': 2,
          'name': 'Processor 2',
          'price': 12,
          'stockQuantity': 0,
          'similarityScore': 0,
          'reason': 'Another option.',
          'compatibilityStatus': null,
          'warnings': null,
          'evidenceFeatures': null,
        },
      ],
    });
    expect(result.recommendations.single.compatibilityStatus, isNull);
    expect(
      RecommendationResponseDto.fromJson({
        'productId': 1,
        'recommendations': <Object?>[],
      }).recommendations,
      isEmpty,
    );
  });

  test('rejects invalid IDs, scores and malformed response structures', () {
    final validItem = <String, Object?>{
      'productId': 2,
      'name': 'Item',
      'price': 1,
      'stockQuantity': 1,
      'similarityScore': 0.5,
      'reason': 'Reason',
    };
    expect(
      () => RecommendationDto.fromJson({...validItem, 'productId': 0}),
      throwsA(isA<ApiContractException>()),
    );
    expect(
      () => RecommendationDto.fromJson({...validItem, 'similarityScore': 1.1}),
      throwsA(isA<ApiContractException>()),
    );
    expect(
      () => RecommendationResponseDto.fromJson('invalid'),
      throwsA(isA<ApiContractException>()),
    );
  });
}
