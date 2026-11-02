"""Verify the actual Python HTTP response consumed by the ASP.NET client."""

import pytest
from app.models.schemas import ProductRecord, RecommendationItem, RecommendationResponse
from app.services.model_manager import ModelManager
from fastapi.testclient import TestClient
from pydantic import ValidationError


def make_response_catalog() -> list[ProductRecord]:
    """Small synthetic catalog for transport tests, independent of evaluation data."""
    return [
        ProductRecord(
            id=43,
            name="AMD Ryzen 5 5600 processor",
            price=4500.0,
            description="6 cores 12 threads desktop CPU, AM4 socket, Zen 3 architecture.",
            stock_quantity=12,
            category_id=1,
        ),
        ProductRecord(
            id=44,
            name="AMD Ryzen 7 5800X processor",
            price=7500.25,
            description="8 cores 16 threads desktop CPU, AM4 socket, Zen 3 architecture.",
            stock_quantity=9,
            category_id=1,
        ),
        ProductRecord(
            id=45,
            name="AMD Ryzen AM4 processor",
            price=5200.5,
            description="Desktop CPU, AM4 socket, Zen 3 architecture; core count unspecified.",
            stock_quantity=0,
            category_id=1,
        ),
    ]


@pytest.fixture
def sample_products() -> list[ProductRecord]:
    # Override the shared catalog for this module's ready_app/ready_manager fixtures.
    return make_response_catalog()


@pytest.mark.parametrize(
    ("requested_track", "expected_track"),
    [
        ("direct_replacement", "direct_replacement"),
        ("DR", "direct_replacement"),
        ("purchase_alternative", "purchase_alternative"),
        ("PA", "purchase_alternative"),
    ],
)
def test_http_response_preserves_recommendation_fields(
    ready_app: TestClient,
    ready_manager: ModelManager,
    sample_products: list[ProductRecord],
    requested_track: str,
    expected_track: str,
):
    expected = ready_manager.recommender.recommend(product_id=43, top_k=5, track=requested_track)
    response = ready_app.post(
        "/recommendations/similar",
        json={"product_id": 43, "top_k": 5, "track": requested_track},
    )

    assert response.status_code == 200
    body = response.json()
    assert body["product_id"] == 43
    assert body["track"] == expected_track
    assert set(body) == {"product_id", "track", "recommendations"}
    assert body["recommendations"]  # Exercise populated results for both tracks.
    assert body["recommendations"] == [
        item.model_dump(mode="json", exclude_none=True) for item in expected.items
    ]

    catalog = {product.id: product for product in sample_products}
    for item in body["recommendations"]:
        assert set(item) == {
            "product_id",
            "name",
            "price",
            "stock_quantity",
            "similarity_score",
            "reason",
            "compatibility_status",
            "warnings",
            "evidence_features",
        }
        product = catalog[item["product_id"]]
        assert item["product_id"] > 0
        assert item["name"] == product.name
        assert item["price"] == product.price
        assert item["stock_quantity"] == product.stock_quantity
        assert 0 < item["similarity_score"] <= 1
        assert item["reason"]
        assert item["compatibility_status"]
        assert isinstance(item["warnings"], list)
        assert item["evidence_features"]["category_id"] == product.category_id

    assert {item["product_id"] for item in body["recommendations"]} == {44, 45}
    unspecified_cpu = next(item for item in body["recommendations"] if item["product_id"] == 45)
    assert unspecified_cpu["stock_quantity"] == 0  # Preserve an actual zero too.
    assert unspecified_cpu["evidence_features"]["cores"] is None

    if expected_track == "direct_replacement":
        # The fixture's 8-core AM4 CPU requires a BIOS/cooling warning.
        assert any(item["warnings"] for item in body["recommendations"])
    else:
        assert all(
            item["compatibility_status"] == "ALTERNATIVE" for item in body["recommendations"]
        )


def test_legacy_response_intentionally_omits_optional_metadata(ready_app: TestClient):
    response = ready_app.post("/recommendations/similar", json={"product_id": 43, "top_k": 1})

    assert response.status_code == 200
    body = response.json()
    assert body["product_id"] == 43
    assert "track" not in body
    assert len(body["recommendations"]) == 1
    item = body["recommendations"][0]
    assert item["product_id"] > 0
    assert "compatibility_status" not in item
    assert "warnings" not in item
    assert "evidence_features" not in item


def test_response_requires_outer_product_identifier():
    with pytest.raises(ValidationError, match="product_id"):
        RecommendationResponse.model_validate({"recommendations": []})


@pytest.mark.parametrize("required_field", ["product_id", "stock_quantity", "similarity_score"])
def test_item_requires_identifier_stock_and_score(required_field: str):
    payload = {
        "product_id": 44,
        "name": "Test recommendation",
        "price": 1250.5,
        "stock_quantity": 9,
        "similarity_score": 0.8342,
        "reason": "Fixture reason",
    }
    del payload[required_field]

    with pytest.raises(ValidationError, match=required_field):
        RecommendationItem.model_validate(payload)
