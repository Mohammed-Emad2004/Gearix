"""Tests for the API (health, recommendations, refresh) with a mocked loader."""

from app.services.model_manager import ModelManager
from app.services.product_loader import BackendUnavailableError
from fastapi.testclient import TestClient

from tests.conftest import FakeLoader


class TestHealth:
    def test_health_when_ready(self, ready_app: TestClient, ready_manager: ModelManager):
        response = ready_app.get("/health")
        assert response.status_code == 200
        body = response.json()
        assert body == {
            "status": "healthy",
            "service": "Gearix Recommendation Service",
            "model_loaded": True,
            "products_count": ready_manager.recommender.products_count,
        }

    def test_health_when_not_ready(self, unready_app: TestClient):
        response = unready_app.get("/health")
        assert response.status_code == 200
        body = response.json()
        assert body["status"] == "healthy"  # liveness: process is up
        assert body["model_loaded"] is False  # readiness: model not loaded
        assert body["products_count"] == 0


class TestSimilarRecommendations:
    def test_returns_recommendations(self, ready_app: TestClient):
        response = ready_app.post(
            "/recommendations/similar",
            json={"product_id": 1, "top_k": 3},
        )
        assert response.status_code == 200
        body = response.json()
        assert body["product_id"] == 1
        recommended_ids = [item["product_id"] for item in body["recommendations"]]
        assert 1 not in recommended_ids  # source product excluded
        assert len(recommended_ids) <= 3
        first = body["recommendations"][0]
        assert set(first) == {
            "product_id",
            "name",
            "price",
            "stock_quantity",
            "similarity_score",
            "reason",
        }
        assert 0.0 <= first["similarity_score"] <= 1.0

    def test_default_top_k_applied(self, ready_app: TestClient):
        response = ready_app.post("/recommendations/similar", json={"product_id": 1})
        assert response.status_code == 200
        # default_top_k fixture value: 3 (and only 7 eligible others)
        assert len(response.json()["recommendations"]) == 3

    def test_invalid_payload_422(self, ready_app: TestClient):
        response = ready_app.post("/recommendations/similar", json={"product_id": -1})
        assert response.status_code == 422

    def test_invalid_payload_type_422(self, ready_app: TestClient):
        response = ready_app.post("/recommendations/similar", json={"product_id": "abc"})
        assert response.status_code == 422

    def test_unknown_product_404(self, ready_app: TestClient):
        response = ready_app.post(
            "/recommendations/similar", json={"product_id": 99999, "top_k": 2}
        )
        assert response.status_code == 404
        assert "not part of the loaded catalog" in response.json()["detail"]

    def test_model_not_ready_503(self, unready_app: TestClient):
        response = unready_app.post("/recommendations/similar", json={"product_id": 1, "top_k": 2})
        assert response.status_code == 503
        assert "not ready" in response.json()["detail"]

    def test_out_of_stock_filter(self, ready_app: TestClient):
        # Product 4 (GPU); product 5 is an out-of-stock GPU.
        response = ready_app.post(
            "/recommendations/similar",
            json={"product_id": 4, "top_k": 5, "exclude_out_of_stock": True},
        )
        ids = [item["product_id"] for item in response.json()["recommendations"]]
        assert 5 not in ids

    def test_out_of_stock_included_by_default(self, ready_app: TestClient):
        response = ready_app.post("/recommendations/similar", json={"product_id": 4, "top_k": 5})
        ids = [item["product_id"] for item in response.json()["recommendations"]]
        assert 5 in ids


class TestRefresh:
    def test_refresh_with_empty_catalog(self, unready_app: TestClient):
        manager = unready_app.app.state.model_manager
        manager._product_loader = FakeLoader([])

        response = unready_app.post("/recommendations/refresh")
        assert response.status_code == 200
        body = response.json()
        assert body["status"] == "refreshed"
        assert body["products_count"] == 0
        assert body["model_loaded"] is False

    def test_refresh_failure_keeps_old_model(self, ready_app: TestClient):
        ready_app.app.state.model_manager._product_loader = FakeLoader(
            BackendUnavailableError("backend down")
        )
        manager = ready_app.app.state.model_manager
        count_before = manager.recommender.products_count

        response = ready_app.post("/recommendations/refresh")
        assert response.status_code == 502
        # The failed refresh did not destroy the previously working model.
        assert manager.recommender.products_count == count_before
        assert manager.is_ready

    def test_refresh_success_replaces_manager_state(self, ready_app: TestClient):
        manager = ready_app.app.state.model_manager
        manager._product_loader = FakeLoader([])

        response = ready_app.post("/recommendations/refresh")
        assert response.status_code == 200
        assert response.json()["status"] == "refreshed"
        # Empty catalog -> refresh reports 0 products and the model is not ready.
        assert response.json()["products_count"] == 0
        assert response.json()["model_loaded"] is False
        assert not manager.is_ready
