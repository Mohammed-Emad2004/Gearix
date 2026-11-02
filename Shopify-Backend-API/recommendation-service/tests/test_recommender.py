"""Tests for the content-based recommender (TF-IDF + cosine similarity)."""

import pytest
from app.services.content_recommender import (
    ContentRecommender,
    ModelNotReadyError,
    ProductNotFoundError,
)

from tests.conftest import make_products


@pytest.fixture
def recommender_with_catalog() -> ContentRecommender:
    recommender = ContentRecommender()
    recommender.fit(make_products())
    return recommender


class TestRanking:
    def test_similar_products_ranked_appropriately(
        self, recommender_with_catalog: ContentRecommender
    ):
        # Product 1 is an AM4/Zen3 CPU (AMD Ryzen 5 5600). Expect another AM4
        # Zen3 CPU (product 2) to outrank the Intel LGA1700 CPU (product 3)
        # and any GPU/motherboard.
        result = recommender_with_catalog.recommend(product_id=1, top_k=5)
        ids = [item.product_id for item in result.items]
        assert ids.index(2) < ids.index(3)

    def test_scores_descending(self, recommender_with_catalog: ContentRecommender):
        result = recommender_with_catalog.recommend(product_id=1, top_k=7)
        scores = [item.similarity_score for item in result.items]
        assert scores == sorted(scores, reverse=True)


class TestExclusionAndBounds:
    def test_source_product_excluded(self, recommender_with_catalog: ContentRecommender):
        result = recommender_with_catalog.recommend(product_id=1, top_k=10)
        assert all(item.product_id != 1 for item in result.items)

    def test_top_k_respected(self, recommender_with_catalog: ContentRecommender):
        result = recommender_with_catalog.recommend(product_id=1, top_k=3)
        assert len(result.items) == 3

    def test_top_k_larger_than_catalog(self, recommender_with_catalog: ContentRecommender):
        result = recommender_with_catalog.recommend(product_id=1, top_k=100)
        assert len(result.items) <= 7  # 8 products minus the source one

    def test_scores_within_valid_range(self, recommender_with_catalog: ContentRecommender):
        result = recommender_with_catalog.recommend(product_id=1, top_k=7)
        for item in result.items:
            assert 0.0 <= item.similarity_score <= 1.0

    def test_threshold_filters_low_scores(self, recommender_with_catalog: ContentRecommender):
        # With threshold high enough to keep only the identical twin (product 8).
        result = recommender_with_catalog.recommend(
            product_id=7, top_k=10, min_similarity_threshold=0.5
        )
        ids = [item.product_id for item in result.items]
        assert ids == [8]
        without_threshold = recommender_with_catalog.recommend(product_id=7, top_k=10)
        assert len(without_threshold.items) > 1

    def test_invalid_threshold_raises(self, recommender_with_catalog: ContentRecommender):
        with pytest.raises(ValueError, match="min_similarity_threshold"):
            recommender_with_catalog.recommend(product_id=1, min_similarity_threshold=-0.5)

    def test_invalid_top_k_raises(self, recommender_with_catalog: ContentRecommender):
        with pytest.raises(ValueError, match="top_k"):
            recommender_with_catalog.recommend(product_id=1, top_k=0)


class TestEdgeCases:
    def test_unknown_product_raises_key_error(self, recommender_with_catalog: ContentRecommender):
        with pytest.raises(ProductNotFoundError):
            recommender_with_catalog.recommend(product_id=424242)

    def test_empty_catalog(self):
        recommender = ContentRecommender()
        with pytest.raises(Exception, match="empty product catalog"):
            recommender.fit([])
        assert not recommender.is_ready
        with pytest.raises(ModelNotReadyError):
            recommender.recommend(product_id=1)

    def test_not_ready_before_fit(self):
        recommender = ContentRecommender()
        assert not recommender.is_ready
        with pytest.raises(ModelNotReadyError):
            recommender.recommend(product_id=1)

    def test_duplicate_descriptions_do_not_crash(
        self, recommender_with_catalog: ContentRecommender
    ):
        # Products 7 and 8 have identical names and both lack descriptions.
        result = recommender_with_catalog.recommend(product_id=7, top_k=10)
        ids = [item.product_id for item in result.items]
        assert 7 not in ids  # source excluded
        assert len(ids) == len(set(ids))  # no duplicate entries
        # Identical twin must rank first with maximal score < 1.
        assert ids[0] == 8
        top_score = result.items[0].similarity_score
        assert 0.9 < top_score <= 1.0

    def test_products_with_no_description_still_rankable(
        self, recommender_with_catalog: ContentRecommender
    ):
        result = recommender_with_catalog.recommend(product_id=7, top_k=5)
        assert result.items  # category tokens keep name-only products rankable


class TestDeterminism:
    def test_identical_input_gives_identical_output(
        self, recommender_with_catalog: ContentRecommender
    ):
        first = recommender_with_catalog.recommend(product_id=1, top_k=5)
        second = recommender_with_catalog.recommend(product_id=1, top_k=5)
        assert first.items == second.items

    def test_refit_same_data_same_results(self):
        recommender_a = ContentRecommender()
        recommender_a.fit(make_products())
        recommender_b = ContentRecommender()
        recommender_b.fit(make_products())
        assert (
            recommender_a.recommend(product_id=4).items
            == recommender_b.recommend(product_id=4).items
        )


class TestFitAtomicity:
    def test_failed_fit_keeps_previous_model(self, recommender_with_catalog: ContentRecommender):
        from app.services.content_recommender import RecommenderError

        old_count = recommender_with_catalog.products_count
        with pytest.raises(RecommenderError):
            recommender_with_catalog.fit([])
        assert recommender_with_catalog.products_count == old_count
        assert recommender_with_catalog.is_ready
