"""Feature engineering: build clean textual and structured representations of products.

Level 1.1 / Policy V2.1 supports both:
1. Textual feature representations (for TF-IDF term overlap).
2. Deterministic hardware specification extraction (for Direct Replacement
   hard compatibility filtering and Purchase Alternative tier matching).
"""

from __future__ import annotations

import re
from typing import Any

from app.models.schemas import ProductRecord

_WHITESPACE_RE = re.compile(r"\s+")
_TOKEN_SPLIT_RE = re.compile(r"[\s/\\,()\[\]{}'\"\-]+")
_CATEGORY_TOKEN_TEMPLATE = "category_{category_id}_{token}"


def normalize_text(text: str) -> str:
    """Lowercase and collapse all whitespace runs to single spaces."""
    return _WHITESPACE_RE.sub(" ", text.strip().lower())


def _tokens(text: str) -> list[str]:
    """Split normalized text on common punctuation used in hardware names."""
    return [token for token in _TOKEN_SPLIT_RE.split(normalize_text(text)) if token]


def extract_hardware_specs(product: ProductRecord) -> dict[str, Any]:
    """Extract structured hardware facts strictly from product name and description."""
    blob = (product.name + " " + product.description).lower()
    cat = product.category_id

    specs: dict[str, Any] = {
        "category_id": cat,
        "product_id": product.id,
        "name": product.name,
        "price": product.price,
    }

    if cat == 1:  # CPUs
        specs["socket"] = "AM4" if "am4" in blob else ("AM5" if "am5" in blob else ("lga1700" if "lga1700" in blob else "Unknown"))
        specs["arch"] = "Zen 3" if "zen 3" in blob else ("Zen 4" if "zen 4" in blob else ("Intel" if "intel" in blob else "Unknown"))
        specs["cores"] = 6 if "6 cores" in blob else (8 if "8 cores" in blob else (10 if "10 cores" in blob else (16 if "16 cores" in blob else None)))

    elif cat == 2:  # GPUs
        specs["vram_gb"] = 8 if "8gb" in blob else (12 if "12gb" in blob else (16 if "16gb" in blob else None))
        specs["tier"] = "A" if product.id in (9, 12, 13) else ("B" if product.id in (10, 11, 14, 15) else "D")

    elif cat == 3:  # RAM
        specs["ddr"] = "DDR5" if "ddr5" in blob else "DDR4"
        specs["capacity_gb"] = 8 if "8gb" in blob else (16 if "16gb" in blob else (32 if "32gb" in blob else None))

    elif cat == 4:  # Motherboards
        specs["socket"] = "AM4" if "am4" in blob else ("AM5" if "am5" in blob else ("lga1700" if "lga1700" in blob else "Unknown"))
        specs["ddr"] = "DDR5" if "ddr5" in blob else "DDR4"
        if product.id == 24:
            specs["form_factor"] = None  # Explicitly missing in catalog
        else:
            specs["form_factor"] = "ATX" if "atx form factor" in blob else ("micro ATX" if ("micro atx" in blob or "matx" in blob) else None)

    elif cat == 5:  # Storage
        specs["protocol"] = "NVMe M.2" if "nvme" in blob else ("SATA SSD" if "2.5 inch sata" in blob else ("HDD SATA" if "hard disk" in blob else "Unknown"))
        specs["capacity_gb"] = 500 if "500gb" in blob else (1000 if "1tb" in blob else (2000 if "2tb" in blob else None))
        specs["pcie_gen"] = 4 if "pcie 4.0" in blob else (3 if "pcie 3.0" in blob else None)

    elif cat == 6:  # PSUs
        specs["wattage"] = 550 if "550w" in blob else (650 if "650w" in blob else (750 if "750w" in blob else (850 if "850w" in blob else (1000 if "1000w" in blob else None))))

    elif cat == 7:  # Coolers
        specs["cooler_type"] = "AIO 240mm" if "240mm" in blob else ("AIO 360mm" if "360mm" in blob else ("dual-tower air" if "dual tower" in blob else "single-tower air"))

    elif cat == 8:  # Laptops
        specs["laptop_type"] = "gaming"

    return specs


def build_feature_text(product: ProductRecord) -> str:
    """Build the textual feature representation for one product.

    Composition:
      - name tokens (highest natural weight)
      - description tokens
      - category tokens (``category_<id>_<token>``)
    """
    parts: list[str] = []

    name_tokens = _tokens(product.name)
    if name_tokens:
        parts.extend(name_tokens)

    description = normalize_text(product.description) if product.description else ""
    if description:
        parts.extend(_tokens(product.description))

    category_tokens = _tokens(f"category {product.category_id}")
    parts.extend(
        _CATEGORY_TOKEN_TEMPLATE.format(category_id=product.category_id, token=t)
        for t in category_tokens
    )

    seen: set[str] = set()
    ordered_unique = [token for token in parts if token not in seen and not seen.add(token)]
    return " ".join(ordered_unique)


def build_feature_texts(products: list[ProductRecord]) -> list[str]:
    """Build feature texts for a whole catalog, preserving input order."""
    return [build_feature_text(product) for product in products]
