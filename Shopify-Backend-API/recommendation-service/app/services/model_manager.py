"""Model lifecycle manager: loading, building and atomically refreshing the model.

Responsibilities:
- fetch products via ProductLoader
- (re)build the ContentRecommender only after a successful full load
- guard concurrent refreshes with an asyncio.Lock
- expose readiness (model loaded + catalog non-empty) distinct from liveness
"""

import asyncio
import logging
from dataclasses import dataclass, field
from datetime import UTC, datetime

from app.models.schemas import ProductRecord
from app.services.content_recommender import ContentRecommender, RecommenderError
from app.services.product_loader import ProductLoader, ProductLoaderError

logger = logging.getLogger(__name__)


@dataclass
class ModelStatus:
    loaded: bool = False
    products_count: int = 0
    last_error: str | None = None
    last_refreshed_at: datetime | None = None
    lock_held: bool = field(default=False)

    def as_dict(self) -> dict[str, object]:
        return {
            "loaded": self.loaded,
            "products_count": self.products_count,
            "last_error": self.last_error,
            "last_refreshed_at": self.last_refreshed_at.isoformat()
            if self.last_refreshed_at
            else None,
        }


class ModelManager:
    """Owns the content recommender and coordinates catalog refreshes."""

    def __init__(
        self,
        product_loader: ProductLoader,
        min_similarity_threshold: float = 0.0,
        default_top_k: int = 5,
        default_exclude_out_of_stock: bool = False,
    ) -> None:
        self._product_loader = product_loader
        self._recommender = ContentRecommender(min_similarity_threshold)
        self._refresh_lock = asyncio.Lock()
        self.default_top_k = default_top_k
        self.default_exclude_out_of_stock = default_exclude_out_of_stock
        self.status = ModelStatus()

    @property
    def recommender(self) -> ContentRecommender:
        return self._recommender

    @property
    def is_ready(self) -> bool:
        return self.status.loaded and self._recommender.is_ready

    @property
    def refresh_in_progress(self) -> bool:
        """True while a refresh holds the refresh lock."""
        return self.status.lock_held or self._refresh_lock.locked()

    def _replace_recommender(self, products: list[ProductRecord]) -> int:
        """Build a fresh recommender from products and swap it in atomically."""
        fresh = ContentRecommender(self._recommender.min_similarity_threshold)
        if products:
            count = fresh.fit(products)
        else:
            logger.warning(
                "Backend returned an empty product catalog; the model is unloaded "
                "and recommendations will report not-ready until a later refresh."
            )
            count = 0
        self._recommender = fresh
        return count

    async def refresh(self) -> int:
        """Fetch products, validate and rebuild the model.

        Returns the number of loaded products.
        Raises ProductLoaderError / RecommenderError on failure; the previous
        model is left untouched in that case.
        """
        async with self._refresh_lock:
            self.status.lock_held = True
            try:
                products = await self._product_loader.load_products()
                count = self._replace_recommender(products)
            except (ProductLoaderError, RecommenderError) as exc:
                logger.error("Model refresh failed: %s", exc)
                self.status.last_error = str(exc)
                raise
            finally:
                self.status.lock_held = False

            self.status.loaded = True
            self.status.products_count = count
            self.status.last_error = None
            self.status.last_refreshed_at = datetime.now(UTC)
            logger.info("Model refreshed successfully with %d products.", count)
            return count

    async def startup_load(self) -> None:
        """Best-effort initial load at startup; never crashes the process."""
        try:
            await self.refresh()
        except ProductLoaderError as exc:
            logger.warning(
                "Backend unavailable during startup; the service will report "
                "readiness=false until a successful /recommendations/refresh. (%s)",
                exc,
            )
        except RecommenderError as exc:
            logger.warning("Startup model build failed: %s", exc)
