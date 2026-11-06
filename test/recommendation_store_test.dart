import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/core/network/api_exception.dart';
import 'package:hardware_app/data/dto/recommendation_dto.dart';
import 'package:hardware_app/data/repositories/recommendation_repository.dart';
import 'package:hardware_app/models/product.dart';
import 'package:hardware_app/models/product_recommendation.dart';
import 'package:hardware_app/state/app_store.dart';

void main() {
  test(
    'keeps recommendation track state independent and deduplicates requests',
    () async {
      final repository = _Recommendations();
      final store = AppStore(
        products: const [],
        recommendationRepository: repository,
        enablePersistence: false,
      );
      final replacement = store.loadRecommendations(
        1,
        RecommendationTrack.directReplacements,
      );
      final duplicate = store.loadRecommendations(
        1,
        RecommendationTrack.directReplacements,
      );
      final alternative = store.loadRecommendations(
        1,
        RecommendationTrack.purchaseAlternatives,
      );

      expect(repository.calls, 2);
      expect(
        store
            .recommendationsFor(1, RecommendationTrack.directReplacements)
            .isLoading,
        isTrue,
      );
      expect(
        store
            .recommendationsFor(1, RecommendationTrack.purchaseAlternatives)
            .isLoading,
        isTrue,
      );
      repository.pending[RecommendationTrack.directReplacements]!.complete([
        _result(2),
      ]);
      repository.pending[RecommendationTrack.purchaseAlternatives]!.complete(
        [],
      );
      await Future.wait([replacement, duplicate, alternative]);

      expect(
        store
            .recommendationsFor(1, RecommendationTrack.directReplacements)
            .items
            .single
            .data
            .productId,
        2,
      );
      expect(
        store
            .recommendationsFor(1, RecommendationTrack.purchaseAlternatives)
            .hasLoaded,
        isTrue,
      );
      expect(
        store
            .recommendationsFor(1, RecommendationTrack.purchaseAlternatives)
            .items,
        isEmpty,
      );
      store.dispose();
    },
  );

  test('failure is isolated and a retry can succeed', () async {
    final repository = _Recommendations();
    final store = AppStore(
      products: const [],
      recommendationRepository: repository,
      enablePersistence: false,
    );
    final failed = store.loadRecommendations(
      4,
      RecommendationTrack.directReplacements,
    );
    repository.pending[RecommendationTrack.directReplacements]!.completeError(
      const ApiNetworkException('offline'),
    );
    await failed;
    expect(
      store.recommendationsFor(4, RecommendationTrack.directReplacements).error,
      'offline',
    );

    final retried = store.retryRecommendations(
      4,
      RecommendationTrack.directReplacements,
    );
    repository.pending[RecommendationTrack.directReplacements]!.complete([
      _result(5),
    ]);
    await retried;
    expect(
      store.recommendationsFor(4, RecommendationTrack.directReplacements).error,
      isNull,
    );
    expect(
      store
          .recommendationsFor(4, RecommendationTrack.directReplacements)
          .items
          .single
          .data
          .productId,
      5,
    );
    store.dispose();
  });

  test(
    'a late response for one product never replaces another product state',
    () async {
      final repository = _DelayedRecommendations();
      final store = AppStore(
        products: const [],
        recommendationRepository: repository,
        enablePersistence: false,
      );
      final productA = store.loadRecommendations(
        10,
        RecommendationTrack.directReplacements,
      );
      final productB = store.loadRecommendations(
        20,
        RecommendationTrack.directReplacements,
      );
      repository.pending[(20, RecommendationTrack.directReplacements)]!
          .complete([_result(21)]);
      await productB;
      repository.pending[(10, RecommendationTrack.directReplacements)]!
          .complete([_result(11)]);
      await productA;

      expect(
        store
            .recommendationsFor(10, RecommendationTrack.directReplacements)
            .items
            .single
            .data
            .productId,
        11,
      );
      expect(
        store
            .recommendationsFor(20, RecommendationTrack.directReplacements)
            .items
            .single
            .data
            .productId,
        21,
      );
      store.dispose();
    },
  );

  test(
    'replacement and alternative success/error states remain independent',
    () async {
      for (final failedTrack in RecommendationTrack.values) {
        final store = AppStore(
          products: const [],
          recommendationRepository: _TrackOutcomeRecommendations(failedTrack),
          enablePersistence: false,
        );
        await Future.wait([
          store.loadRecommendations(30, RecommendationTrack.directReplacements),
          store.loadRecommendations(
            30,
            RecommendationTrack.purchaseAlternatives,
          ),
        ]);

        final failed = store.recommendationsFor(30, failedTrack);
        final succeeded = store.recommendationsFor(
          30,
          failedTrack == RecommendationTrack.directReplacements
              ? RecommendationTrack.purchaseAlternatives
              : RecommendationTrack.directReplacements,
        );
        expect(failed.error, isNotNull);
        expect(succeeded.error, isNull);
        expect(succeeded.items, hasLength(1));
        store.dispose();
      }
    },
  );
}

ProductRecommendation _result(int id) => ProductRecommendation(
  data: RecommendationDto(
    productId: id,
    name: 'Product $id',
    price: 100,
    stockQuantity: 2,
    similarityScore: 0.5,
    reason: 'Suggested by backend.',
  ),
  product: Product(
    id: '$id',
    name: 'Product $id',
    brand: '',
    category: ProductCategory.components,
    price: 100,
    description: '',
    visual: ProductVisual.processor,
    stockCount: 2,
    backendCategoryId: 1,
  ),
);

class _Recommendations implements RecommendationRepository {
  int calls = 0;
  final Map<RecommendationTrack, Completer<List<ProductRecommendation>>>
  pending = {};

  @override
  Future<List<ProductRecommendation>> getRecommendations({
    required int productId,
    required RecommendationTrack track,
  }) {
    calls++;
    final completer = Completer<List<ProductRecommendation>>();
    pending[track] = completer;
    return completer.future;
  }
}

class _DelayedRecommendations implements RecommendationRepository {
  final pending =
      <(int, RecommendationTrack), Completer<List<ProductRecommendation>>>{};

  @override
  Future<List<ProductRecommendation>> getRecommendations({
    required int productId,
    required RecommendationTrack track,
  }) {
    final completer = Completer<List<ProductRecommendation>>();
    pending[(productId, track)] = completer;
    return completer.future;
  }
}

class _TrackOutcomeRecommendations implements RecommendationRepository {
  _TrackOutcomeRecommendations(this.failedTrack);

  final RecommendationTrack failedTrack;

  @override
  Future<List<ProductRecommendation>> getRecommendations({
    required int productId,
    required RecommendationTrack track,
  }) async {
    if (track == failedTrack) {
      throw const ApiNetworkException('track unavailable');
    }
    return [_result(productId + 1)];
  }
}
