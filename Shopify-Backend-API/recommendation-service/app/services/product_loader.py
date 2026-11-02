"""Asynchronous loader that fetches and validates products from the ASP.NET Core API.

The Shopify backend remains the single source of truth for products, prices and
stock. This service never connects to SQL Server directly.

TLS verification is always enabled. For local development against an untrusted
development certificate, point ``BACKEND_API_BASE_URL`` at the HTTP profile:
``http://localhost:5221``.
"""

import logging
from typing import Any

import httpx

from app.models.schemas import ProductRecord

logger = logging.getLogger(__name__)

REQUIRED_INT_FIELDS = ("id", "stockQuantity", "categoryId")  # documented for API contract reference


class ProductLoaderError(Exception):
    """Base class for product loading failures."""


class BackendUnavailableError(ProductLoaderError):
    """The backend could not be reached (connection/timeout failure)."""


class BackendResponseError(ProductLoaderError):
    """The backend responded, but with a non-success status or malformed payload."""


def _coerce_float(value: Any) -> float | None:
    """Convert price-like values to float, accepting numeric ints/floats/strings."""
    if isinstance(value, bool):
        return None
    if isinstance(value, (int, float)):
        return float(value)
    if isinstance(value, str):
        try:
            return float(value.strip())
        except ValueError:
            return None
    return None


def _coerce_int(value: Any) -> int | None:
    """Convert to int, accepting ints and integral floats like ``5.0``."""
    if isinstance(value, bool):
        return None
    if isinstance(value, int):
        return value
    if isinstance(value, float):
        return int(value) if value.is_integer() else None
    if isinstance(value, str):
        try:
            parsed = float(value.strip())
        except ValueError:
            return None
        return int(parsed) if parsed.is_integer() else None
    return None


def _validate_product(raw: Any) -> ProductRecord | None:
    """Validate a single raw product entry, returning None when it is invalid."""
    if not isinstance(raw, dict):
        logger.warning("Rejected product entry: expected object, got %s", type(raw).__name__)
        return None

    product_id = _coerce_int(raw.get("id"))
    name = raw.get("name")
    price = _coerce_float(raw.get("price"))
    stock_quantity = _coerce_int(raw.get("stockQuantity"))
    category_id = _coerce_int(raw.get("categoryId"))

    missing = [
        field
        for field, value in (
            ("id", product_id),
            ("name", name),
            ("price", price),
            ("stockQuantity", stock_quantity),
            ("categoryId", category_id),
        )
        if value is None
    ]
    if missing:
        logger.warning(
            "Rejected product entry (fields %s missing or of invalid type): %s",
            ", ".join(missing),
            raw.get("id", raw),
        )
        return None

    if not isinstance(name, str) or not name.strip():
        logger.warning("Rejected product id=%s: name is empty or not a string.", product_id)
        return None

    if product_id < 1 or category_id < 1 or stock_quantity < 0:  # type: ignore[operator]
        logger.warning("Rejected product id=%s: out-of-range id/category/stock.", product_id)
        return None

    description = raw.get("description")
    if description is not None and not isinstance(description, str):
        logger.warning(
            "Product id=%s: description is not a string; it will be ignored.", product_id
        )
        description = None

    return ProductRecord(
        id=product_id,
        name=name.strip(),
        price=price,
        description=(description or "").strip(),
        stock_quantity=stock_quantity,
        category_id=category_id,
    )


class ProductLoader:
    """Fetches products from the Shopify backend API and validates them."""

    def __init__(
        self,
        base_url: str,
        products_endpoint: str,
        timeout: float = 10.0,
        verify: bool | str = True,
        transport: Any | None = None,
    ) -> None:
        # `verify` stays True in every environment; in development it may be a
        # path to a trusted dev certificate (PEM). It is never set to False.
        # `transport` is an injectable httpx async transport (used by tests to
        # provide an httpx.MockTransport).
        self._base_url = base_url.rstrip("/")
        self._products_endpoint = products_endpoint
        self._timeout = timeout
        self._verify = verify
        self._transport = transport

    def _client(self) -> httpx.AsyncClient:
        return httpx.AsyncClient(
            base_url=self._base_url,
            timeout=self._timeout,
            follow_redirects=True,
            # TLS verification stays ON in every environment.
            verify=self._verify,
            transport=self._transport,
        )

    async def load_products(self) -> list[ProductRecord]:
        """Fetch and validate the product catalog.

        Raises:
            BackendUnavailableError: connection or timeout failure.
            BackendResponseError: non-2xx status, non-JSON body or invalid root payload.
        """
        url = f"{self._base_url}{self._products_endpoint}"
        logger.info("Loading products from %s", url)
        try:
            async with self._client() as client:
                response = await client.get(self._products_endpoint)
        except httpx.TimeoutException as exc:
            raise BackendUnavailableError(f"Request to backend timed out: {url}") from exc
        except httpx.HTTPError as exc:
            raise BackendUnavailableError(f"Could not reach backend at {url}: {exc}") from exc

        if response.status_code // 100 != 2:
            logger.error("Backend returned HTTP %s for %s", response.status_code, url)
            raise BackendResponseError(f"Backend returned HTTP {response.status_code} for {url}")

        try:
            payload: Any = response.json()
        except ValueError as exc:
            raise BackendResponseError(f"Backend response for {url} is not valid JSON.") from exc

        if not isinstance(payload, list):
            raise BackendResponseError(
                f"Unexpected payload from {url}: expected a JSON array of products, "
                f"got {type(payload).__name__}."
            )

        products: list[ProductRecord] = []
        rejected = 0
        for raw in payload:
            product = _validate_product(raw)
            if product is None:
                rejected += 1
            else:
                products.append(product)

        logger.info(
            "Loaded %d valid products (%d rejected) from %s",
            len(products),
            rejected,
            url,
        )
        return products
