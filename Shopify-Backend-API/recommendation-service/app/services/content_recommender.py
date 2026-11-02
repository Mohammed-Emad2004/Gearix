"""Dual-intent recommendation engine (Policy V2.1): Direct Replacement & Purchase Alternative.

Scope:
- In-memory TF-IDF matrix over validated product feature texts
- Cosine similarity + structured hardware feature filtering & scoring
- Two independent recommendation tracks:
    1. Direct Replacement (Track A): In-place component substitution with hard
       compatibility filtering, uncertainty detection, and explicit warnings.
    2. Purchase Alternative (Track B): Role-based alternative matching considering
       hardware tier, capacity, and purchasing trade-offs (platform change allowed).
- Backward-compatible legacy mode when track is omitted.
"""

from __future__ import annotations

import logging
from dataclasses import dataclass
from typing import Any

from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.metrics.pairwise import linear_kernel

from app.models.schemas import ProductRecord, RecommendationItem
from app.services.feature_builder import build_feature_texts, extract_hardware_specs

logger = logging.getLogger(__name__)


class RecommenderError(Exception):
    """Base class for recommender failures."""


class ModelNotReadyError(RecommenderError):
    """The model has not been fitted with a product catalog yet."""


class ProductNotFoundError(KeyError):
    """The requested product id is not part of the loaded catalog."""


@dataclass(frozen=True)
class RecommendationResult:
    """Result wrapper preserving the base product and intent track."""

    product_id: int
    track: str | None
    items: list[RecommendationItem]


class ContentRecommender:
    """Reusable, in-memory, dual-intent recommendation engine."""

    def __init__(self, min_similarity_threshold: float = 0.0) -> None:
        if not 0.0 <= min_similarity_threshold <= 1.0:
            raise ValueError("min_similarity_threshold must be within [0, 1].")
        self._min_similarity_threshold = min_similarity_threshold
        self._products: list[ProductRecord] = []
        self._specs: dict[int, dict[str, Any]] = {}
        self._index: dict[int, int] = {}
        self._matrix = None
        self._vectorizer: TfidfVectorizer | None = None

    @property
    def is_ready(self) -> bool:
        """True when a non-empty catalog has been fitted and is queryable."""
        return self._matrix is not None and bool(self._products)

    @property
    def products_count(self) -> int:
        return len(self._products)

    @property
    def min_similarity_threshold(self) -> float:
        return self._min_similarity_threshold

    def fit(self, products: list[ProductRecord]) -> int:
        """(Re)build the recommendation model and feature cache from a validated catalog."""
        if not products:
            raise RecommenderError("Cannot fit a recommender on an empty product catalog.")

        # Deduplicate by id (keep last occurrence), keeping order.
        deduped: dict[int, ProductRecord] = {}
        for product in products:
            deduped[product.id] = product
        products = list(deduped.values())

        texts = build_feature_texts(products)
        if all(not text.strip() for text in texts):
            raise RecommenderError("All product feature texts are empty; nothing to model.")

        vectorizer = TfidfVectorizer(
            lowercase=False,
            token_pattern=r"(?u)\b\w\w+\b",
            sublinear_tf=True,
        )
        try:
            matrix = vectorizer.fit_transform(texts)
        except ValueError as exc:
            raise RecommenderError(f"TF-IDF fitting failed: {exc}") from exc

        index = {product.id: position for position, product in enumerate(products)}
        specs = {product.id: extract_hardware_specs(product) for product in products}

        # Commit atomically
        self._vectorizer = vectorizer
        self._matrix = matrix
        self._products = products
        self._index = index
        self._specs = specs

        logger.info(
            "Dual-intent recommender fitted on %d products (vocab size %d).",
            len(products),
            len(vectorizer.vocabulary_),
        )
        return len(products)

    def recommend(
        self,
        product_id: int,
        top_k: int = 5,
        *,
        track: str | None = None,
        exclude_out_of_stock: bool = False,
        min_similarity_threshold: float | None = None,
    ) -> RecommendationResult:
        """Return the top-K recommendations for the product and intent track."""
        if not self.is_ready:
            raise ModelNotReadyError(
                "The recommendation model is not loaded. Call /recommendations/refresh "
                "once the backend catalog is available."
            )
        if top_k < 1:
            raise ValueError("top_k must be >= 1.")

        effective_min_score = (
            self._min_similarity_threshold
            if min_similarity_threshold is None
            else min_similarity_threshold
        )
        if not 0.0 <= effective_min_score <= 1.0:
            raise ValueError("min_similarity_threshold must be within [0, 1].")

        position = self._index.get(product_id)
        if position is None:
            raise ProductNotFoundError(
                f"Product id {product_id} is not part of the loaded catalog."
            )

        source = self._products[position]
        source_specs = self._specs[product_id]

        assert self._matrix is not None
        source_vector = self._matrix[position]
        similarities = linear_kernel(source_vector, self._matrix).ravel()

        norm_track = track.lower().strip() if track else None
        if norm_track in ("direct_replacement", "dr"):
            items = self._recommend_direct_replacement(
                source, source_specs, similarities, position, top_k, exclude_out_of_stock, effective_min_score
            )
            return RecommendationResult(product_id=product_id, track="direct_replacement", items=items)

        elif norm_track in ("purchase_alternative", "pa"):
            items = self._recommend_purchase_alternative(
                source, source_specs, similarities, position, top_k, exclude_out_of_stock, effective_min_score
            )
            return RecommendationResult(product_id=product_id, track="purchase_alternative", items=items)

        else:
            # Legacy mode (no track specified): preserve exact legacy contract for backward compatibility
            items = self._recommend_legacy(
                source, similarities, position, top_k, exclude_out_of_stock, effective_min_score
            )
            return RecommendationResult(product_id=product_id, track=None, items=items)

    def _recommend_direct_replacement(
        self,
        source: ProductRecord,
        src_specs: dict[str, Any],
        similarities: Any,
        source_pos: int,
        top_k: int,
        exclude_out_of_stock: bool,
        min_score: float,
    ) -> list[RecommendationItem]:
        """Track A: Direct Replacement with strict compatibility filtering and warnings."""
        candidates = []
        cat = source.category_id

        for pos, sim_score in enumerate(similarities):
            if pos == source_pos:
                continue
            cand = self._products[pos]
            if cand.category_id != cat:
                continue  # Direct replacement must be same category
            if exclude_out_of_stock and cand.stock_quantity <= 0:
                continue

            cand_specs = self._specs[cand.id]
            is_compat, status, warnings, reason_notes = self._evaluate_dr_compatibility(src_specs, cand_specs)

            if not is_compat:
                continue  # Hard compatibility gate failure

            # Composite ranking score: text similarity + compatibility confidence bonus
            compat_bonus = 0.2 if status == "CONFIRMED_COMPATIBLE" else (0.1 if status == "CONDITIONAL_COMPATIBLE" else 0.0)
            adjusted_score = min(1.0, float(sim_score) * 0.7 + compat_bonus)

            if adjusted_score < min_score:
                continue

            candidates.append((
                adjusted_score,
                cand.id,
                status,
                warnings,
                reason_notes,
                cand_specs,
            ))

        # Deterministic sorting: score descending, product id ascending
        candidates.sort(key=lambda item: (-item[0], item[1]))
        selected = candidates[:top_k]

        items = []
        for score, cand_id, status, warnings, reason, cand_specs in selected:
            cand = self._products[self._index[cand_id]]
            items.append(
                RecommendationItem(
                    product_id=cand.id,
                    name=cand.name,
                    price=cand.price,
                    stock_quantity=cand.stock_quantity,
                    similarity_score=round(score, 4),
                    reason=reason,
                    compatibility_status=status,
                    warnings=warnings,
                    evidence_features=cand_specs,
                )
            )
        return items

    def _evaluate_dr_compatibility(
        self, src: dict[str, Any], cand: dict[str, Any]
    ) -> tuple[bool, str, list[str], str]:
        """Evaluate in-place replacement compatibility under Policy V2.1 rules."""
        cat = src["category_id"]
        warnings: list[str] = []

        if cat == 1:  # CPUs
            if src.get("socket") != cand.get("socket"):
                return False, "INCOMPATIBLE", ["Socket mismatch: requires platform change."], ""
            if src.get("arch") == cand.get("arch") and src.get("cores") == cand.get("cores"):
                return True, "CONFIRMED_COMPATIBLE", [], "Drop-in replacement: matching socket and architecture."
            warnings.append(f"Core/TDP delta ({src.get('cores')}C -> {cand.get('cores')}C); verify BIOS and cooling.")
            return True, "CONDITIONAL_COMPATIBLE", warnings, "Conditional replacement: same socket, check BIOS and thermal headroom."

        elif cat == 2:  # GPUs
            # PCIe x16 is universal, but host PSU wattage, power cables, and physical case clearance
            # are critical unstated host constraints.
            if src.get("tier") is None or cand.get("tier") is None:
                return True, "UNKNOWN_COMPATIBILITY", ["GPU tier or power specification unstated."], "GPU alternative: specifications unconfirmed."
            warnings.append("Standard PCIe x16 interface; host PSU wattage, PCIe/12VHPWR cables, and chassis clearance must be verified.")
            if src.get("tier") != cand.get("tier"):
                warnings.append(f"GPU tier delta (Tier {src.get('tier')} -> Tier {cand.get('tier')}); check thermal and power headroom.")
            return True, "CONDITIONAL_COMPATIBLE", warnings, f"Standard PCIe x16 interface. Tier {cand.get('tier')} graphics replacement."

        elif cat == 3:  # RAM
            if src.get("ddr") != cand.get("ddr"):
                return False, "INCOMPATIBLE", [f"Memory generation mismatch: {src.get('ddr')} vs {cand.get('ddr')}."], ""
            if src.get("capacity_gb") == cand.get("capacity_gb"):
                return True, "CONFIRMED_COMPATIBLE", [], f"Drop-in replacement: matching {src.get('ddr')} generation and capacity."
            warnings.append(f"Capacity delta ({src.get('capacity_gb')}GB vs {cand.get('capacity_gb')}GB).")
            return True, "CONDITIONAL_COMPATIBLE", warnings, f"Conditional replacement: same {src.get('ddr')} generation, capacity step."

        elif cat == 4:  # Motherboards
            if src.get("socket") != cand.get("socket") or src.get("ddr") != cand.get("ddr"):
                return False, "INCOMPATIBLE", ["Platform mismatch: socket and memory generation must match."], ""
            if src.get("form_factor") is None or cand.get("form_factor") is None:
                warnings.append("Motherboard form factor unstated in catalog; verify case dimensions.")
                return True, "UNKNOWN_COMPATIBILITY", warnings, "Same platform, but form factor unstated in catalog snapshot."
            if src.get("form_factor") != cand.get("form_factor"):
                warnings.append(f"Form factor difference ({src.get('form_factor')} vs {cand.get('form_factor')}); verify chassis mounts.")
                return True, "CONDITIONAL_COMPATIBLE", warnings, "Matching platform with form factor delta."
            return True, "CONFIRMED_COMPATIBLE", [], f"Drop-in platform replacement: matching {src.get('socket')}, {src.get('ddr')}, and form factor."

        elif cat == 5:  # Storage
            src_is_nvme = "nvme" in src.get("protocol", "").lower()
            cand_is_nvme = "nvme" in cand.get("protocol", "").lower()
            if src_is_nvme != cand_is_nvme:
                return False, "INCOMPATIBLE", [f"Interface protocol mismatch: {src.get('protocol')} vs {cand.get('protocol')}."], ""
            if src_is_nvme:
                if src.get("capacity_gb") != cand.get("capacity_gb"):
                    warnings.append(f"Storage capacity delta ({src.get('capacity_gb')}GB vs {cand.get('capacity_gb')}GB).")
                    status = "CONDITIONAL_COMPATIBLE"
                else:
                    status = "CONFIRMED_COMPATIBLE"
                return True, status, warnings, "Direct replacement: M.2 NVMe storage protocol."
            warnings.append("Verify 2.5\" vs 3.5\" drive bay mounting clearance.")
            return True, "CONDITIONAL_COMPATIBLE", warnings, "Direct replacement: SATA interface protocol."

        elif cat == 6:  # PSUs
            src_watts = src.get("wattage") or 0
            cand_watts = cand.get("wattage") or 0
            if cand_watts < src_watts:
                return False, "INCOMPATIBLE", [f"Insufficient wattage: {cand_watts}W < required {src_watts}W host build."], ""
            warnings.append("Verify host system load, 12V rail delivery, modular cable pinouts, and chassis depth; wattage rating alone does not confirm host compatibility.")
            if cand_watts > src_watts:
                warnings.append(f"Wattage upgrade ({src_watts}W -> {cand_watts}W); verify efficiency curve and cable set.")
            return True, "CONDITIONAL_COMPATIBLE", warnings, f"Power supply replacement: {cand_watts}W meets system power rating."

        elif cat == 7:  # Coolers
            warnings.append("Socket mounting bracket support, RAM clearance, and radiator fit are unstated in catalog.")
            return True, "UNKNOWN_COMPATIBILITY", warnings, "CPU cooling replacement: socket and clearance verification required."

        elif cat == 8:  # Laptops
            warnings.append("Internal CPU, GPU, and display specifications are unstated in catalog snapshot.")
            return True, "UNKNOWN_COMPATIBILITY", warnings, "Gaming laptop category alternative: hardware specifications unconfirmed."

        return True, "CONDITIONAL_COMPATIBLE", warnings, "Category component replacement."

    def _recommend_purchase_alternative(
        self,
        source: ProductRecord,
        src_specs: dict[str, Any],
        similarities: Any,
        source_pos: int,
        top_k: int,
        exclude_out_of_stock: bool,
        min_score: float,
    ) -> list[RecommendationItem]:
        """Track B: Purchase Alternative (platform change allowed, role/tier matching)."""
        candidates = []
        cat = source.category_id

        for pos, sim_score in enumerate(similarities):
            if pos == source_pos:
                continue
            cand = self._products[pos]
            if cand.category_id != cat:
                continue
            if exclude_out_of_stock and cand.stock_quantity <= 0:
                continue

            cand_specs = self._specs[cand.id]

            # Price proximity scoring: reward comparable price tiers
            price_hi = max(source.price, cand.price)
            price_lo = max(1.0, min(source.price, cand.price))
            price_ratio = price_hi / price_lo
            price_factor = max(0.5, 1.0 - (price_ratio - 1.0) * 0.15)

            score = min(1.0, float(sim_score) * 0.6 + price_factor * 0.4)
            if score < min_score:
                continue

            reason = self._reason_purchase_alternative(src_specs, cand_specs, source, cand)
            candidates.append((score, cand.id, reason, cand_specs))

        candidates.sort(key=lambda item: (-item[0], item[1]))
        selected = candidates[:top_k]

        items = []
        for score, cand_id, reason, cand_specs in selected:
            cand = self._products[self._index[cand_id]]
            items.append(
                RecommendationItem(
                    product_id=cand.id,
                    name=cand.name,
                    price=cand.price,
                    stock_quantity=cand.stock_quantity,
                    similarity_score=round(score, 4),
                    reason=reason,
                    compatibility_status="ALTERNATIVE",
                    warnings=[],
                    evidence_features=cand_specs,
                )
            )
        return items

    def _reason_purchase_alternative(
        self, src: dict[str, Any], cand: dict[str, Any], src_p: ProductRecord, cand_p: ProductRecord
    ) -> str:
        """Generate an explainable purchase alternative trade-off rationale."""
        cat = src["category_id"]
        if cat == 1:
            if src.get("socket") != cand.get("socket"):
                return f"Platform alternative: {cand.get('socket')} build option ({cand.get('arch')}) for alternative system architectures."
            return f"Alternative {src.get('socket')} processor with {cand.get('cores')} cores."

        if cat == 2:
            if src.get("tier") == cand.get("tier"):
                return f"Direct market alternative in the same performance tier (Tier {cand.get('tier')})."
            return f"Adjacent tier option: Tier {cand.get('tier')} with {cand.get('vram_gb')}GB VRAM."

        if cat == 3:
            if src.get("ddr") != cand.get("ddr"):
                return f"Platform generation alternative: {cand.get('ddr')} memory kit for modern builds."
            return f"Same-generation alternative: {cand.get('capacity_gb')}GB {cand.get('ddr')} kit."

        if cat == 4:
            if src.get("socket") != cand.get("socket"):
                return f"Platform alternative: {cand.get('socket')} chipset motherboard option."
            return f"Alternative {src.get('socket')} board with {cand.get('form_factor') or 'ATX'} form factor."

        if cat == 5:
            if src.get("protocol") != cand.get("protocol"):
                return f"Storage tier alternative: {cand.get('protocol')} offering different capacity-speed trade-offs."
            return f"Alternative {cand.get('capacity_gb')}GB storage drive with matching protocol."

        if cat == 6:
            return f"Power supply alternative: {cand.get('wattage')}W capacity build option."

        if cat == 7:
            return f"Thermal cooling alternative: {cand.get('cooler_type')} form factor."

        if cat == 8:
            return "Alternative gaming laptop in comparable price and use category."

        return "Purchase alternative for the same hardware role."

    def _recommend_legacy(
        self,
        source: ProductRecord,
        similarities: Any,
        source_pos: int,
        top_k: int,
        exclude_out_of_stock: bool,
        min_score: float,
    ) -> list[RecommendationItem]:
        """Legacy mode (no track specified): exact Level 1 behavior."""
        candidates = []
        for pos, score in enumerate(similarities):
            if pos == source_pos:
                continue
            cand = self._products[pos]
            if exclude_out_of_stock and cand.stock_quantity <= 0:
                continue
            if score < min_score:
                continue
            candidates.append((float(score), cand.id))

        candidates.sort(key=lambda item: (-item[0], item[1]))
        selected = candidates[:top_k]

        items = []
        for score, cand_id in selected:
            cand = self._products[self._index[cand_id]]
            items.append(
                RecommendationItem(
                    product_id=cand.id,
                    name=cand.name,
                    price=cand.price,
                    stock_quantity=cand.stock_quantity,
                    similarity_score=round(score, 4),
                    reason=self._reason_legacy(source, cand, score),
                    compatibility_status=None,
                    warnings=None,
                    evidence_features=None,
                )
            )
        return items

    @staticmethod
    def _reason_legacy(source: ProductRecord, candidate: ProductRecord, score: float) -> str:
        same_category = source.category_id == candidate.category_id
        if same_category and score >= 0.5:
            return "Similar product description and same category"
        if same_category:
            return "Same product category with overlapping description terms"
        return "Similar product description terms"
