"""Tests for ProductLoader with a fully mocked backend (httpx.MockTransport)."""

import httpx
import pytest
from app.services.product_loader import (
    BackendResponseError,
    BackendUnavailableError,
    _validate_product,
)

from tests.conftest import make_loader, mock_backend_transport

VALID_ITEM = {
    "id": 1,
    "name": "AMD Ryzen 5 5600",
    "price": 4500.00,
    "description": "6-core desktop CPU, AM4 socket.",
    "stockQuantity": 10,
    "categoryId": 1,
}


class TestLoadProducts:
    async def test_valid_response(self):
        loader = make_loader(mock_backend_transport([VALID_ITEM]))
        products = await loader.load_products()
        assert len(products) == 1
        product = products[0]
        assert product.id == 1
        assert product.name == "AMD Ryzen 5 5600"
        assert product.price == pytest.approx(4500.0)
        assert product.stock_quantity == 10
        assert product.category_id == 1
        assert product.description.startswith("6-core")

    async def test_empty_response_allowed(self):
        loader = make_loader(mock_backend_transport([]))
        products = await loader.load_products()
        assert products == []

    async def test_nullable_description_becomes_empty_string(self):
        item = {**VALID_ITEM, "description": None}
        loader = make_loader(mock_backend_transport([item]))
        products = await loader.load_products()
        assert products[0].description == ""

    async def test_string_numeric_fields_are_coerced(self):
        item = {
            **VALID_ITEM,
            "price": "4500.50",
            "stockQuantity": "10",
            "categoryId": 2,
        }
        loader = make_loader(mock_backend_transport([item]))
        products = await loader.load_products()
        assert products[0].price == pytest.approx(4500.5)
        assert products[0].stock_quantity == 10
        assert products[0].category_id == 2

    async def test_invalid_records_rejected_but_valid_kept(self):
        items = [
            VALID_ITEM,
            {**VALID_ITEM, "id": "not-an-int"},  # bad id
            {**VALID_ITEM, "name": ""},  # empty name
            {**VALID_ITEM, "price": None},  # missing price
            {**VALID_ITEM, "stockQuantity": 1.5},  # non-integral stock
            {key: value for key, value in VALID_ITEM.items() if key != "categoryId"},
            "not-a-dict",
        ]
        loader = make_loader(mock_backend_transport(items))
        products = await loader.load_products()
        assert [product.id for product in products] == [1]

    async def test_http_error_raises_response_error(self):
        loader = make_loader(mock_backend_transport(status_code=500, payload=[]))
        with pytest.raises(BackendResponseError, match="HTTP 500"):
            await loader.load_products()

    async def test_404_raises_response_error(self):
        loader = make_loader(mock_backend_transport(status_code=404, payload=[]))
        with pytest.raises(BackendResponseError, match="HTTP 404"):
            await loader.load_products()

    async def test_non_json_body_raises_response_error(self):
        loader = make_loader(mock_backend_transport(content="<html>gateway error</html>"))
        with pytest.raises(BackendResponseError, match="not valid JSON"):
            await loader.load_products()

    async def test_wrong_json_root_raises_response_error(self):
        loader = make_loader(mock_backend_transport({"unexpected": "object"}))
        with pytest.raises(BackendResponseError, match="expected a JSON array"):
            await loader.load_products()

    async def test_connection_error_raises_unavailable(self):
        def handler(request: httpx.Request) -> httpx.Response:
            raise httpx.ConnectError("connection refused")

        loader = make_loader(httpx.MockTransport(handler))
        with pytest.raises(BackendUnavailableError, match="Could not reach backend"):
            await loader.load_products()

    async def test_timeout_raises_unavailable(self):
        def handler(request: httpx.Request) -> httpx.Response:
            raise httpx.ConnectTimeout("timed out")

        loader = make_loader(httpx.MockTransport(handler))
        with pytest.raises(BackendUnavailableError, match="timed out"):
            await loader.load_products()


class TestValidationUnit:
    def test_requires_positive_id_and_category(self):
        item = {**VALID_ITEM, "id": 0}
        assert _validate_product(item) is None

    def test_rejects_negative_stock(self):
        item = {**VALID_ITEM, "stockQuantity": -3}
        assert _validate_product(item) is None

    def test_treats_none_description_as_empty(self):
        product = _validate_product({**VALID_ITEM, "description": None})
        assert product is not None
        assert product.description == ""

    def test_non_string_description_is_dropped(self):
        product = _validate_product({**VALID_ITEM, "description": 12345})
        assert product is not None
        assert product.description == ""
