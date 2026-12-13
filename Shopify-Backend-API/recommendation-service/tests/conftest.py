"""Shared pytest fixtures and factories.

Tests are fully isolated: no SQL Server, no running ASP.NET Core API.
Backend HTTP interactions are mocked with ``httpx.MockTransport``.
"""

from datetime import UTC, datetime
from typing import Any

import httpx
import pytest
from app.core.config import Settings
from app.main import create_app
from app.models.schemas import ProductRecord
from app.services.model_manager import ModelManager
from app.services.product_loader import ProductLoader, ProductLoaderError

UTC_DATE = datetime(2024, 1, 1, tzinfo=UTC)

SAMPLE_CATALOG: list[dict[str, Any]] = [
    {
        "id": 1,
        "name": "AMD Ryzen 5 5600 processor",
        "price": 4500.00,
        "description": "6-core 12-thread desktop CPU, AM4 socket, Zen 3 architecture.",
        "stockQuantity": 10,
        "categoryId": 1,
    },
    {
        "id": 2,
        "name": "AMD Ryzen 7 5800X processor",
        "price": 7500.00,
        "description": "8-core 16-thread desktop CPU, AM4 socket, Zen 3 architecture.",
        "stockQuantity": 5,
        "categoryId": 1,
    },
    {
        "id": 3,
        "name": "Intel Core i5-12400F processor",
        "price": 3200.00,
        "description": "6-core 12-thread desktop CPU, LGA1700 socket, Alder Lake.",
        "stockQuantity": 8,
        "categoryId": 1,
    },
    {
        "id": 4,
        "name": "NVIDIA RTX 4060 graphics card",
        "price": 8200.00,
        "description": "8GB GDDR6 GPU for 1080p gaming with ray tracing support.",
        "stockQuantity": 3,
        "categoryId": 2,
    },
    {
        "id": 5,
        "name": "NVIDIA RTX 4070 graphics card",
        "price": 11500.00,
        "description": "12GB GDDR6X GPU for 1440p gaming with ray tracing and DLSS.",
        "stockQuantity": 0,  # out-of-stock: used to test the business filter
        "categoryId": 2,
    },
    {
        "id": 6,
        "name": "B450 ATX motherboard",
        "price": 2500.00,
        "description": "AM4 socket motherboard with PCIe 3.0 and dual M.2 slots.",
        "stockQuantity": 12,
        "categoryId": 3,
    },
    {
        "id": 7,
        "name": "Duplicate twin CPU",
        "price": 999.00,
        "description": None,  # nullable description honored
        "stockQuantity": 4,
        "categoryId": 1,
    },
    {
        "id": 8,
        "name": "Duplicate twin CPU",
        "price": 999.00,
        "description": None,
        "stockQuantity": 4,
        "categoryId": 1,
    },
]


def make_products() -> list[ProductRecord]:
    """Validated sample catalog as ProductRecord objects."""
    return [
        ProductRecord(
            id=item["id"],
            name=item["name"],
            price=item["price"],
            description=item["description"] or "",
            stock_quantity=item["stockQuantity"],
            category_id=item["categoryId"],
        )
        for item in SAMPLE_CATALOG
    ]


def mock_backend_transport(
    payload: Any = None,
    status_code: int = 200,
    content: str | None = None,
) -> httpx.MockTransport:
    """Build an httpx.MockTransport emulating the Shopify backend."""

    def handler(request: httpx.Request) -> httpx.Response:
        if content is not None:
            return httpx.Response(status_code, content=content)
        return httpx.Response(status_code, json=payload if payload is not None else [])

    return httpx.MockTransport(handler)


def make_loader(transport: Any | None = None) -> ProductLoader:
    return ProductLoader(
        base_url="http://localhost-test",
        products_endpoint="/api/Product",
        timeout=2.0,
        transport=transport,
    )


class FakeLoader(ProductLoader):
    """Test double: returns a canned result or raises, without any HTTP."""

    def __init__(self, result: list[ProductRecord] | Exception) -> None:
        self._result = result
        self.call_count = 0

    async def load_products(self) -> list[ProductRecord]:
        self.call_count += 1
        if isinstance(self._result, Exception):
            raise self._result
        return self._result


@pytest.fixture
def sample_products() -> list[ProductRecord]:
    return make_products()


@pytest.fixture
def settings() -> Settings:
    """Settings used by API tests (backend URL is never actually contacted)."""
    return Settings(
        backend_api_base_url="http://localhost-test",
        products_endpoint="/api/Product",
        recommendation_top_k=3,
        min_similarity_threshold=0.0,
        exclude_out_of_stock=False,
        app_env="test",
    )


@pytest.fixture
def ready_manager(sample_products: list[ProductRecord]) -> ModelManager:
    """ModelManager pre-loaded with the sample catalog."""
    loader = FakeLoader(sample_products)
    manager = ModelManager(
        product_loader=loader,
        min_similarity_threshold=0.0,
        default_top_k=3,
        default_exclude_out_of_stock=False,
    )
    manager._recommender = manager._build_recommender(sample_products)
    manager.status.loaded = True
    manager.status.products_count = len(sample_products)
    manager.status.last_refreshed_at = UTC_DATE
    return manager


@pytest.fixture
def ready_app(settings: Settings, ready_manager: ModelManager):
    """TestClient over an app whose model is loaded with a fake loader."""
    from fastapi.testclient import TestClient

    app = create_app(settings)
    app.state.model_manager = ready_manager
    with TestClient(app) as test_client:
        yield test_client


class BackendUnavailableErrorStub(ProductLoaderError):
    """Mock failure mirroring ProductLoaderError so startup handling matches production."""


@pytest.fixture
def unready_app(settings: Settings):
    """TestClient over an app whose initial model load failed."""
    from fastapi.testclient import TestClient

    app = create_app(settings)
    manager = ModelManager(
        product_loader=FakeLoader(BackendUnavailableErrorStub()),
        min_similarity_threshold=0.0,
        default_top_k=3,
        default_exclude_out_of_stock=False,
    )
    app.state.model_manager = manager
    with TestClient(app) as test_client:
        yield test_client


def make_test_app(manager: ModelManager | None, settings: Settings):
    """Build the FastAPI app with an optional pre-configured ModelManager."""
    app = create_app(settings)
    if manager is not None:
        app.state.model_manager = manager
    return app
