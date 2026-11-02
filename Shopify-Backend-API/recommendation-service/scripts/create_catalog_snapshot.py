"""Fetch and freeze product catalog from ASP.NET Core API into an immutable snapshot.

This script fetches the live product catalog from the configured ASP.NET API,
validates the payload, computes summary metadata, and saves the snapshot to
`evaluation/datasets/catalog_snapshot_v1.json`.

Safety properties:
- Never overwrites an existing snapshot unless ``--overwrite`` is passed explicitly.
- Validates every product before saving (same validation rules as the runtime
  product loader); the raw API values are preserved verbatim, only ordering
  (by product id) is normalized.
- Rejects duplicate product IDs outright.
- Verifies internal consistency (product_count / category_counts) after building.

Note on the private validator: we intentionally reuse
``app.services.product_loader._validate_product`` so that the snapshot uses the
exact same field/typing rules as the live recommendation service. This is a
documented dependency on a private implementation detail (the simplest safe
option); if the runtime validator changes, snapshot rules change with it.
"""

import argparse
import asyncio
import json
import logging
import sys
from collections import Counter
from datetime import UTC, datetime
from pathlib import Path
from typing import Any

# Ensure recommendation-service root is on sys.path
BASE_DIR = Path(__file__).resolve().parent.parent
if str(BASE_DIR) not in sys.path:
    sys.path.insert(0, str(BASE_DIR))

import httpx  # noqa: E402
from app.core.config import Settings  # noqa: E402
from app.services.product_loader import _validate_product  # noqa: E402

logging.basicConfig(level=logging.INFO, format="%(asctime)s | %(levelname)s | %(message)s")
logger = logging.getLogger(__name__)

DEFAULT_OUTPUT_PATH = (
    Path(__file__).resolve().parent.parent / "evaluation" / "datasets" / "catalog_snapshot_v1.json"
)


class SnapshotIntegrityError(ValueError):
    """Raised when the snapshot payload or its metadata is internally inconsistent."""


async def fetch_raw_catalog(settings: Settings) -> list[dict[str, Any]]:
    """Fetch raw product catalog directly from the ASP.NET Core API."""
    url = f"{settings.backend_api_base_url}{settings.products_endpoint}"
    logger.info("Fetching products from %s", url)

    verify = settings.backend_tls_ca_file or True
    async with httpx.AsyncClient(
        base_url=settings.backend_api_base_url,
        timeout=settings.backend_api_timeout,
        verify=verify,
    ) as client:
        response = await client.get(settings.products_endpoint)
        response.raise_for_status()
        data = response.json()

    if not isinstance(data, list):
        raise ValueError(f"Expected JSON array of products from {url}, got {type(data).__name__}")

    return data


def build_catalog_snapshot(
    raw_products: list[dict[str, Any]],
    source_endpoint: str,
    version: str = "1.0.0",
) -> dict[str, Any]:
    """Validate raw products and assemble snapshot payload with metadata.

    Validation rules (applied before anything is saved):
    1. Every product must pass the runtime validator (`_validate_product`);
       missing or invalid required fields abort the snapshot build.
    2. Duplicate product IDs abort the build with a clear error.
    3. The original API dictionaries are preserved verbatim - no silent data
       mutation; products are only re-sorted by id ascending for determinism.
    """
    validated_records: list[dict[str, Any]] = []
    category_counts: Counter[str] = Counter()
    seen_ids: set[int] = set()

    for item in raw_products:
        record = _validate_product(item)
        if record is None:
            raise ValueError(
                "Product validation failed (missing or invalid required field): "
                f"{item!r}. Snapshot aborted; no file was written."
            )
        if record.id in seen_ids:
            raise ValueError(
                f"Duplicate product ID {record.id} in source catalog. "
                "Snapshot aborted; no file was written."
            )
        seen_ids.add(record.id)
        validated_records.append(item)  # original API values, untouched
        category_counts[str(record.category_id)] += 1

    # Deterministic sorting by product ID ascending
    validated_records.sort(key=lambda p: int(p["id"]))

    snapshot = {
        "snapshot_version": version,
        "creation_timestamp": datetime.now(UTC).isoformat(),
        "product_count": len(validated_records),
        "category_counts": dict(sorted(category_counts.items(), key=lambda x: int(x[0]))),
        "source_api_endpoint": source_endpoint,
        "products": validated_records,
    }
    verify_snapshot_integrity(snapshot)
    return snapshot


def expected_category_counts(products: list[dict[str, Any]]) -> dict[str, int]:
    """Recompute category counts solely from the actual products array."""
    counts: Counter[str] = Counter()
    for product in products:
        category = product.get("categoryId", product.get("category_id"))
        counts[str(int(category))] += 1
    return dict(sorted(counts.items(), key=lambda x: int(x[0])))


def verify_snapshot_integrity(snapshot: dict[str, Any]) -> None:
    """Verify snapshot metadata matches the actual products array.

    Raises SnapshotIntegrityError on any inconsistency:
    - product_count must equal len(products)
    - category_counts must equal counts recomputed from products
    - structural sanity: products is a non-empty list, metadata keys present
    """
    products = snapshot.get("products")
    if not isinstance(products, list) or not products:
        raise SnapshotIntegrityError("Snapshot must contain a non-empty 'products' array.")

    for key in ("snapshot_version", "creation_timestamp", "source_api_endpoint"):
        if not snapshot.get(key):
            raise SnapshotIntegrityError(f"Snapshot metadata missing required key: '{key}'")

    if snapshot["product_count"] != len(products):
        raise SnapshotIntegrityError(
            f"product_count ({snapshot['product_count']}) does not match the actual "
            f"products array length ({len(products)})."
        )

    actual_counts = expected_category_counts(products)
    if snapshot.get("category_counts") != actual_counts:
        raise SnapshotIntegrityError(
            f"category_counts {snapshot.get('category_counts')} does not match the "
            f"actual catalog {actual_counts}."
        )

    ids = [int(product["id"]) for product in products]
    if len(ids) != len(set(ids)):
        duplicates = sorted({product_id for product_id in ids if ids.count(product_id) > 1})
        raise SnapshotIntegrityError(f"Duplicate product IDs in products array: {duplicates}.")


def save_snapshot(snapshot: dict[str, Any], output_path: Path, *, overwrite: bool = False) -> None:
    """Save snapshot to target JSON path with directory creation.

    Direct function callers receive the same integrity guarantees as the CLI:
    the snapshot is re-verified (product_count / category_counts / structure)
    BEFORE anything is written. Existing files are never replaced unless
    ``overwrite=True``.
    """
    verify_snapshot_integrity(snapshot)  # fail fast, before any I/O
    if output_path.exists() and not overwrite:
        raise FileExistsError(
            f"Refusing to overwrite existing snapshot: {output_path}. "
            "Pass --overwrite explicitly if replacement is intended."
        )
    output_path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = output_path.with_suffix(output_path.suffix + ".tmp")
    try:
        with open(tmp_path, "w", encoding="utf-8") as f:
            json.dump(snapshot, f, indent=2, ensure_ascii=False)
        tmp_path.replace(output_path)
    finally:
        if tmp_path.exists():
            tmp_path.unlink()
    logger.info(
        "Saved catalog snapshot with %d products to %s", snapshot["product_count"], output_path
    )
    logger.info("Verified integrity: product_count and category_counts match the products array.")


async def main() -> None:
    parser = argparse.ArgumentParser(description="Create frozen catalog snapshot for evaluation.")
    parser.add_argument(
        "--output",
        type=Path,
        default=DEFAULT_OUTPUT_PATH,
        help="Path where catalog_snapshot_v1.json should be saved.",
    )
    parser.add_argument(
        "--overwrite",
        action="store_true",
        help="Explicitly allow replacing an existing snapshot file.",
    )
    args = parser.parse_args()

    settings = Settings()
    source_url = f"{settings.backend_api_base_url}{settings.products_endpoint}"
    raw_products = await fetch_raw_catalog(settings)

    snapshot = build_catalog_snapshot(raw_products, source_url)
    save_snapshot(snapshot, args.output, overwrite=args.overwrite)

    print(f"Successfully generated catalog snapshot with {snapshot['product_count']} products.")
    print(f"Categories: {snapshot['category_counts']}")


if __name__ == "__main__":
    asyncio.run(main())
